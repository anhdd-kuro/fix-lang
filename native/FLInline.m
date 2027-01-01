#import "FLInline.h"
#import "FLInlineTarget.h"
#import "FLInlineInference.h"
#import <Carbon/Carbon.h>

extern void FLQueueEdit(NSString *identifier, NSString *value);

// Include the leading space with its word. Foundation also segments scripts
// without spaces and keeps composed characters together.
static NSString *nextWord(NSString *text) {
    NSUInteger start = [text rangeOfCharacterFromSet:NSCharacterSet.whitespaceCharacterSet.invertedSet].location;
    if (start != NSNotFound) {
        NSRange first = [text rangeOfComposedCharacterSequenceAtIndex:start];
        if ((NSMaxRange(first) == text.length ||
            [NSCharacterSet.whitespaceCharacterSet characterIsMember:[text characterAtIndex:NSMaxRange(first)]]) &&
            [text rangeOfCharacterFromSet:NSCharacterSet.symbolCharacterSet options:0 range:first].location != NSNotFound)
            return [text substringToIndex:NSMaxRange(first)];
    }
    __block NSUInteger end = text.length;
    [text enumerateSubstringsInRange:NSMakeRange(0, text.length)
        options:NSStringEnumerationByWords | NSStringEnumerationSubstringNotRequired
        usingBlock:^(__unused NSString *substring, NSRange range, __unused NSRange enclosing, BOOL *stop) {
            end = NSMaxRange(range);
            *stop = YES;
        }];
    while (end < text.length && [NSCharacterSet.punctuationCharacterSet characterIsMember:[text characterAtIndex:end]])
        end = NSMaxRange([text rangeOfComposedCharacterSequenceAtIndex:end]);
    return [text substringToIndex:end];
}

typedef NS_ENUM(NSInteger, FLInlineKey) { Pass, Dismiss, Word, Whole };

static FLInlineKey actionForKey(CGKeyCode code, CGEventFlags flags) {
    flags &= kCGEventFlagMaskShift | kCGEventFlagMaskControl | kCGEventFlagMaskAlternate |
             kCGEventFlagMaskCommand | kCGEventFlagMaskSecondaryFn;
    if (code == kVK_Escape && !flags) return Dismiss;
    if (code == kVK_Tab && !flags) return Word;
    if (code == kVK_Tab && flags == kCGEventFlagMaskControl) return Whole;
    return Pass;
}

// A document load, sync or our own insertion can also send AXValueChanged.
// Query only the age of the last hardware key, never what the user typed.
static BOOL recentEdit(NSTimeInterval age, NSTimeInterval sinceFocus) {
    return age >= 0 && age <= 0.25 && age < sinceFocus;
}

@interface FLInline : NSObject
@property NSTimeInterval focusTime;
@property NSArray *apps;
@property NSSet<NSString *> *blockedNames;
@property NSRunningApplication *app;
@property FLInlineInference *inference;
@property FLInlineTarget *target;
@property NSString *token;
@property NSString *body;
@property NSString *suggestion;
@property NSPanel *panel;
@property NSTimer *debounce;
@property NSTimer *expiry;
@property AXObserverRef observer;
@property CFMachPortRef tap;
- (void)reset;
- (void)changed:(AXUIElementRef)field notification:(CFStringRef)name;
- (BOOL)handleKey:(FLInlineKey)key;
@end

static void notified(AXObserverRef observer, AXUIElementRef field, CFStringRef name, void *context) {
    FLInline *owner = (__bridge FLInline *)context;
    if (observer == owner.observer) [owner changed:field notification:name];
}

static CGEventRef keyEvent(CGEventTapProxy proxy, CGEventType type, CGEventRef event, void *context) {
    (void)proxy;
    FLInline *owner = (__bridge FLInline *)context;
    if (type != kCGEventKeyDown || !owner.panel.isVisible || !owner.panel.isOnActiveSpace ||
        CGEventGetIntegerValueField(event, kCGKeyboardEventAutorepeat)) {
        [owner reset];
        return event;
    }
    CGKeyCode code = (CGKeyCode)CGEventGetIntegerValueField(event, kCGKeyboardEventKeycode);
    return [owner handleKey:actionForKey(code, CGEventGetFlags(event))] ? NULL : event;
}

@implementation FLInline

- (void)reset {
    [self.debounce invalidate];
    [self.expiry invalidate];
    self.debounce = nil;
    self.expiry = nil;
    self.token = nil;
    self.body = nil;
    self.target = nil;
    self.suggestion = nil;
    [self.inference cancel];
    if (_tap) {
        CFMachPortInvalidate(_tap);
        CFRelease(_tap);
        _tap = NULL;
    }
    [self.panel orderOut:nil];
    self.panel.contentView = nil;
}

- (void)expireAfter:(NSTimeInterval)seconds {
    [self.expiry invalidate];
    self.expiry = [NSTimer scheduledTimerWithTimeInterval:seconds repeats:NO block:^(__unused NSTimer *t) {
        [self reset];
    }];
}

- (void)activate {
    [self reset];
    self.focusTime = NSProcessInfo.processInfo.systemUptime;
    if (_observer) {
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(_observer), kCFRunLoopCommonModes);
        CFRelease(_observer);
        _observer = NULL;
    }
    self.app = nil;
    NSRunningApplication *front = NSWorkspace.sharedWorkspace.frontmostApplication;
    if (!front.bundleIdentifier || ![self.apps containsObject:front.bundleIdentifier] ||
        [self.blockedNames containsObject:front.localizedName.lowercaseString] || !AXIsProcessTrusted()) return;
    pid_t pid = front.processIdentifier;
    if (pid <= 0 || AXObserverCreate(pid, notified, &_observer) != kAXErrorSuccess) return;
    self.app = front;
    AXUIElementRef app = AXUIElementCreateApplication(pid);
    AXUIElementSetMessagingTimeout(app, 0.06);
    for (NSString *name in @[NSAccessibilityFocusedUIElementChangedNotification,
             NSAccessibilityFocusedWindowChangedNotification, NSAccessibilityValueChangedNotification,
             NSAccessibilitySelectedTextChangedNotification, NSAccessibilityWindowMovedNotification,
             NSAccessibilityWindowResizedNotification]) {
        AXObserverAddNotification(_observer, app, (__bridge CFStringRef)name, (__bridge void *)self);
    }
    CFRelease(app);
    CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(_observer), kCFRunLoopCommonModes);
}

- (void)configure:(NSArray *)apps {
    NSNotificationCenter *center = NSWorkspace.sharedWorkspace.notificationCenter;
    [center removeObserver:self];
    self.apps = apps;
    if (apps.count) {
        [center addObserver:self selector:@selector(activate:) name:NSWorkspaceDidActivateApplicationNotification object:nil];
        [center addObserver:self selector:@selector(activate:) name:NSWorkspaceActiveSpaceDidChangeNotification object:nil];
    }
    [self activate];
}

- (void)activate:(NSNotification *)note { [self activate]; }

- (void)changed:(AXUIElementRef)field notification:(CFStringRef)name {
    BOOL edit = CFEqual(name, kAXValueChangedNotification);
    BOOL selection = CFEqual(name, kAXSelectedTextChangedNotification);
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    if (!selection && !edit) self.focusTime = now;
    if (edit || selection) {
        if (![FLInlineTarget isFocusedField:field forApp:self.app]) return;
        // Selection notifications also follow typing. Preserve the debounce
        // and any remaining words from our own verified insertion.
        if (selection && self.debounce) return;
        if (self.token && !self.target) return;
        if (self.target && [self.target isField:field] && [self.target matchesCurrentFocus]) return;
    }
    if (!edit) { [self reset]; return; }
    NSTimeInterval age = CGEventSourceSecondsSinceLastEventType(kCGEventSourceStateHIDSystemState, kCGEventKeyDown);
    if (!recentEdit(age, now - self.focusTime)) {
        if (!self.debounce) [self reset];
        return;
    }
    [self reset];
    self.focusTime = now;
    id source = (__bridge id)field;
    self.debounce = [NSTimer scheduledTimerWithTimeInterval:0.35 repeats:NO block:^(__unused NSTimer *timer) {
        self.debounce = nil;
        FLInlineTarget *target = [FLInlineTarget captureForApp:self.app field:(__bridge AXUIElementRef)source];
        if (target.prefix.length < 3) return;
        self.target = target;
        self.token = NSUUID.UUID.UUIDString;
        [self expireAfter:21];
        FLQueueEdit(@"inline-type", self.token);
    }];
}

- (BOOL)watchKeys {
    if (_tap) return YES;
    CGEventMask mask = CGEventMaskBit(kCGEventKeyDown) | CGEventMaskBit(kCGEventLeftMouseDown) |
        CGEventMaskBit(kCGEventRightMouseDown) | CGEventMaskBit(kCGEventScrollWheel);
    _tap = CGEventTapCreate(kCGSessionEventTap, kCGHeadInsertEventTap, kCGEventTapOptionDefault,
                             mask, keyEvent, (__bridge void *)self);
    if (!_tap) return NO;
    CFRunLoopSourceRef source = CFMachPortCreateRunLoopSource(NULL, _tap, 0);
    CFRunLoopAddSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
    CFRelease(source);
    return YES;
}

- (void)show:(NSString *)text {
    if (!self.target || !text.length ||
        [text rangeOfCharacterFromSet:NSCharacterSet.newlineCharacterSet].location != NSNotFound) {
        [self reset]; return;
    }
    NSRange remaining = NSMakeRange(0, text.length);
    while (remaining.length) {
        NSRange control = [text rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet options:0 range:remaining];
        if (control.location == NSNotFound) break;
        NSRange cluster = [text rangeOfComposedCharacterSequenceAtIndex:control.location];
        if ([text characterAtIndex:control.location] != 0x200D || control.location == cluster.location ||
            NSMaxRange(control) >= NSMaxRange(cluster) ||
            [text rangeOfCharacterFromSet:NSCharacterSet.symbolCharacterSet options:0 range:cluster].location == NSNotFound) {
            [self reset]; return;
        }
        remaining = NSMakeRange(NSMaxRange(control), text.length - NSMaxRange(control));
    }
    NSRect caret = self.target.caret;
    CGFloat x = NSMaxX(caret) + 1;
    CGFloat available = NSMaxX(self.target.bounds) - x - 3;
    NSTextField *label = [NSTextField labelWithString:text];
    label.font = [NSFont systemFontOfSize:MIN(24, MAX(11, NSHeight(caret) * 0.76))];
    label.textColor = [NSColor colorWithWhite:0.53 alpha:0.95];
    label.lineBreakMode = NSLineBreakByClipping;
    label.maximumNumberOfLines = 1;
    if (ceil(label.intrinsicContentSize.width) > available) {
        NSUInteger end = 0;
        while (end < text.length) {
            NSString *word = nextWord([text substringFromIndex:end]);
            label.stringValue = [text substringToIndex:end + word.length];
            if (ceil(label.intrinsicContentSize.width) > available) break;
            end += word.length;
        }
        text = [text substringToIndex:end];
        label.stringValue = text;
    }
    if (![text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].length || ![self watchKeys]) {
        [self reset]; return;
    }
    if (!self.panel) {
        self.panel = [[NSPanel alloc] initWithContentRect:NSZeroRect
            styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
            backing:NSBackingStoreBuffered defer:NO];
        self.panel.opaque = NO;
        self.panel.hasShadow = NO;
        self.panel.hidesOnDeactivate = NO;
        self.panel.ignoresMouseEvents = YES;
        self.panel.backgroundColor = NSColor.clearColor;
        self.panel.level = NSFloatingWindowLevel;
        self.panel.collectionBehavior = NSWindowCollectionBehaviorTransient | NSWindowCollectionBehaviorFullScreenAuxiliary;
    }
    [self expireAfter:8];
    self.suggestion = text;
    NSSize size = label.intrinsicContentSize;
    [self.panel setFrame:NSMakeRect(x, round(NSMidY(caret) - size.height / 2), ceil(size.width), ceil(size.height))
                 display:NO];
    self.panel.contentView = label;
    [self.panel orderFrontRegardless];
}

- (BOOL)handleKey:(FLInlineKey)key {
    if (key == Pass || !self.suggestion.length) { [self reset]; return NO; }
    if (key == Dismiss) {
        BOOL active = [self.target matchesCurrentFocus];
        [self reset];
        return active;
    }
    NSString *part = key == Whole ? self.suggestion : nextWord(self.suggestion);
    FLInsertResult result = [self.target insertText:part];
    if (result == FLInsertRejected) { [self reset]; return NO; }
    self.focusTime = NSProcessInfo.processInfo.systemUptime;
    NSString *rest = [self.suggestion substringFromIndex:part.length];
    FLInlineTarget *previous = self.target;
    [self reset];
    if (result == FLInsertSuccess && rest.length) {
        // Leave the event tap before waiting for the editor to expose its new range.
        NSString *token = NSUUID.UUID.UUIDString;
        self.token = token;
        for (int attempt = 0; attempt < 2; attempt++) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, attempt * 50 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
                if (![self.token isEqual:token] || self.target) return;
                self.target = [previous afterInserting:part];
                if (self.target) [self show:rest];
                else if (attempt) [self reset];
            });
        }
    }
    return YES;
}

- (NSString *)command:(NSString *)op token:(NSString *)token value:(NSString *)value {
    if ([op isEqual:@"inline-config"]) {
        NSMutableSet *denied = [NSMutableSet set];
        for (NSString *name in [token componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet])
            [denied addObject:[name.lowercaseString stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet]];
        self.blockedNames = denied;
        NSArray *apps = [NSJSONSerialization JSONObjectWithData:[value dataUsingEncoding:NSUTF8StringEncoding]
                                                        options:0 error:nil];
        [self configure:apps];
        return @"";
    }
    if (![self.token isEqual:token]) return @"";
    if ([op isEqual:@"inline-prefix"]) return self.target.prefix;
    if ([op isEqual:@"inline-body"]) return self.body ?: @"";
    if (![self.target matchesCurrentFocus]) { [self reset]; return @""; }
    if ([op isEqual:@"inline-show"]) {
        self.body = nil;
        [self show:value];
        return @"";
    }
    if (!self.inference) self.inference = [FLInlineInference new];
    BOOL started = [self.inference start:op payload:value reply:^(NSString *result) {
        if (![self.token isEqual:token]) return;
        if (!result.length) { [self reset]; return; }
        self.body = result;
        FLQueueEdit(@"inline-result", token);
    }];
    return started ? @"1" : @"";
}
@end

NSString *FLInlineCommand(NSString *op, NSString *token, NSString *value) {
    if ([op isEqual:@"inline-available"]) return [FLInlineInference onDeviceAvailable] ? @"1" : @"";
    static FLInline *owner;
    if (!owner) owner = [FLInline new];
    return [owner command:op token:token value:value];
}
