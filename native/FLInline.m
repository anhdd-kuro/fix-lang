#import "FLInline.h"
#import "FLInlineTarget.h"
#import "FLInlineContext.h"
#import "FLInlineInference.h"
#import <Carbon/Carbon.h>

extern void FLQueueEdit(NSString *identifier, NSString *value);

// Suppress repeated events from the same field or repeated provider failures.
void FLInlineLog(NSString *code) {
    static NSMutableDictionary<NSString *, NSNumber *> *last;
    if (!last) last = [NSMutableDictionary dictionary];
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    if (last[code] && now - last[code].doubleValue < 60) return;
    last[code] = @(now);
    FLQueueEdit(@"inline-log", code);
}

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
@property NSDictionary *options;
@property BOOL chromium;
@property id baselineField;
@property NSRange baselineTail;
@property NSString *context;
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
@property NSUInteger activation;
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
    self.context = nil;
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

- (BOOL)attachObserver {
    [self reset];
    self.baselineField = nil;
    self.focusTime = NSProcessInfo.processInfo.systemUptime;
    if (_observer) {
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(_observer), kCFRunLoopCommonModes);
        CFRelease(_observer);
        _observer = NULL;
    }
    self.app = nil;
    self.chromium = NO;
    NSRunningApplication *front = NSWorkspace.sharedWorkspace.frontmostApplication;
    if (!front.bundleIdentifier.length || !front.localizedName.length || front.terminated ||
        ![self.apps containsObject:front.bundleIdentifier] ||
        [self.blockedNames containsObject:front.localizedName.lowercaseString]) return YES;
    if (!AXIsProcessTrusted()) { FLInlineLog(@"access-required"); return YES; }
    pid_t pid = front.processIdentifier;
    if (pid <= 0 || AXObserverCreate(pid, notified, &_observer) != kAXErrorSuccess) {
        return NO;
    }
    self.app = front;
    AXUIElementRef app = AXUIElementCreateApplication(pid);
    if (!app || AXUIElementSetMessagingTimeout(app, 0.06) != kAXErrorSuccess) {
        if (app) CFRelease(app);
        CFRelease(_observer);
        _observer = NULL;
        self.app = nil;
        return NO;
    }
    NSURL *frameworks = [front.bundleURL URLByAppendingPathComponent:@"Contents/Frameworks"];
    BOOL electron = [[frameworks URLByAppendingPathComponent:@"Electron Framework.framework"]
        checkResourceIsReachableAndReturnError:nil];
    self.chromium = electron || [@[@"com.google.Chrome", @"com.google.Chrome.canary", @"org.chromium.Chromium",
        @"com.microsoft.edgemac", @"com.brave.Browser", @"company.thebrowser.Browser"] containsObject:front.bundleIdentifier];
    if (electron && !IsSecureEventInputEnabled() && [front isEqual:NSWorkspace.sharedWorkspace.frontmostApplication])
        AXUIElementSetAttributeValue(app, CFSTR("AXManualAccessibility"), kCFBooleanTrue);
    BOOL observing = NO;
    for (NSString *name in @[NSAccessibilityFocusedUIElementChangedNotification,
             NSAccessibilityFocusedWindowChangedNotification, NSAccessibilityValueChangedNotification,
             NSAccessibilitySelectedTextChangedNotification, NSAccessibilityWindowMovedNotification,
             NSAccessibilityWindowResizedNotification]) {
        AXError result = AXObserverAddNotification(_observer, app, (__bridge CFStringRef)name, (__bridge void *)self);
        if (result == kAXErrorSuccess && ([name isEqual:NSAccessibilityValueChangedNotification] ||
            (self.chromium && [name isEqual:NSAccessibilitySelectedTextChangedNotification]))) observing = YES;
    }
    if (observing) FLInlineLog(@"observer-ready");
    CFRelease(app);
    CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(_observer), kCFRunLoopCommonModes);
    return observing;
}

- (void)activate {
    NSUInteger generation = ++_activation;
    if ([self attachObserver]) return;
    // A newly launched editor may not serve AX notifications immediately.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 500 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        if (self.activation == generation && ![self attachObserver]) FLInlineLog(@"observer-failed");
    });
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
    if (!selection && !edit) {
        self.focusTime = now;
        [self reset];
        self.baselineField = nil;
        if (self.chromium && CFEqual(name, kAXFocusedUIElementChangedNotification) &&
            [FLInlineTarget readTailRange:&_baselineTail field:field forApp:self.app])
            self.baselineField = (__bridge id)field;
        return;
    }
    if (![FLInlineTarget isFocusedField:field forApp:self.app]) return;
    NSRange tail = NSMakeRange(0, 0);
    if (self.chromium) {
        // Arrow/End also fire AXSelectedTextChanged. Compare only metadata
        // before allowing any document read or scheduling a request.
        if (![FLInlineTarget readTailRange:&tail field:field forApp:self.app]) {
            FLInlineLog(@"field-unavailable");
            self.baselineField = nil;
            [self reset];
            return;
        }
        BOOL sameField = self.baselineField && CFEqual((__bridge CFTypeRef)self.baselineField, field);
        BOOL lengthChanged = sameField && NSMaxRange(tail) != NSMaxRange(self.baselineTail);
        BOOL duplicate = sameField && NSEqualRanges(tail, self.baselineTail);
        self.baselineField = (__bridge id)field;
        self.baselineTail = tail;
        if (selection && !lengthChanged) {
            if (!duplicate && !(self.token && !self.target)) [self reset];
            return;
        }
    }
    if (selection && self.debounce && !self.chromium) return;
    if (self.token && !self.target) return;
    if (self.target && [self.target isField:field] && [self.target matchesCurrentFocus]) return;
    if (selection && !self.chromium) { [self reset]; return; }
    NSTimeInterval age = CGEventSourceSecondsSinceLastEventType(kCGEventSourceStateHIDSystemState, kCGEventKeyDown);
    if (!recentEdit(age, now - self.focusTime)) {
        if (!self.debounce) { FLInlineLog(@"edit-unconfirmed"); [self reset]; }
        return;
    }
    [self reset];
    self.focusTime = now;
    id source = (__bridge id)field;
    self.debounce = [NSTimer scheduledTimerWithTimeInterval:0.35 repeats:NO block:^(__unused NSTimer *timer) {
        self.debounce = nil;
        AXUIElementRef focused = (__bridge AXUIElementRef)source;
        NSRange current;
        if (self.chromium && (![FLInlineTarget readTailRange:&current field:focused forApp:self.app] ||
            !NSEqualRanges(current, tail))) return;
        FLInlineTarget *target = [FLInlineTarget captureForApp:self.app field:focused midline:[self.options[@"midline"] boolValue]];
        if (!target) { FLInlineLog(@"field-unavailable"); return; }
        if (target.prefix.length < 3) return;
        self.target = target;
        self.token = NSUUID.UUID.UUIDString;
        [self expireAfter:21];
        [self collectContext:focused];
    }];
}

- (void)collectContext:(AXUIElementRef)field {
    NSString *token = self.token;
    void (^finish)(NSDictionary *) = ^(NSDictionary *values) {
        if (![self.token isEqual:token]) return;
        if (![self.target matchesCurrentFocus]) { [self reset]; return; }
        NSMutableDictionary *context = [@{@"bundle": self.app.bundleIdentifier ?: @"",
                                          @"suffix": self.target.suffix ?: @""} mutableCopy];
        for (NSString *key in @[@"app", @"title", @"nearby", @"ocr", @"clipboard", @"style"])
            context[key] = [values[key] isKindOfClass:NSString.class] ? values[key] : @"";
        NSData *data = [NSJSONSerialization dataWithJSONObject:context options:0 error:nil];
        self.context = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        FLQueueEdit(@"inline-type", token);
    };
    if ([self.options[@"window"] boolValue] || [self.options[@"ocr"] boolValue] ||
        [self.options[@"clipboard"] boolValue] || [self.options[@"personalize"] boolValue])
        [FLInlineContext collectForApp:self.app field:field options:self.options completion:finish];
    else finish(@{});
}

- (BOOL)watchKeys {
    if (_tap) return YES;
    CGEventMask mask = CGEventMaskBit(kCGEventKeyDown) | CGEventMaskBit(kCGEventLeftMouseDown) |
        CGEventMaskBit(kCGEventRightMouseDown) | CGEventMaskBit(kCGEventScrollWheel);
    _tap = CGEventTapCreate(kCGSessionEventTap, kCGHeadInsertEventTap, kCGEventTapOptionDefault,
                             mask, keyEvent, (__bridge void *)self);
    if (!_tap) { FLInlineLog(@"keyboard-unavailable"); return NO; }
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
    CGFloat y = self.target.suffix.length ? floor(NSMinY(caret) - size.height - 2) : round(NSMidY(caret) - size.height / 2);
    [self.panel setFrame:NSMakeRect(x, y, ceil(size.width), ceil(size.height))
                 display:NO];
    self.panel.contentView = label;
    [self.panel orderFrontRegardless];
    FLInlineLog(@"suggestion-shown");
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
    // AX may omit the insertion notification. Never attribute our own
    // length change to the next navigation key.
    id insertedField = self.baselineField;
    self.baselineField = nil;
    FLInlineTarget *previous = self.target;
    [self reset];
    if (result == FLInsertSuccess) {
        // Leave the event tap before waiting for the editor to expose its new range.
        NSString *token = NSUUID.UUID.UUIDString;
        self.token = token;
        for (int attempt = 0; attempt < 2; attempt++) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, attempt * 50 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
                if (![self.token isEqual:token] || self.target) return;
                self.target = [previous afterInserting:part];
                if (!self.target) {
                    if (attempt) [self reset];
                    return;
                }
                if (insertedField && [self.target isField:(__bridge AXUIElementRef)insertedField] &&
                    [FLInlineTarget readTailRange:&self->_baselineTail field:(__bridge AXUIElementRef)insertedField forApp:self.app])
                    self.baselineField = insertedField;
                if ([self.options[@"personalize"] boolValue])
                    [FLInlineContext recordAccepted:part bundle:self.app.bundleIdentifier];
                if (rest.length) [self show:rest];
                else [self reset];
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
        id config = [NSJSONSerialization JSONObjectWithData:[value dataUsingEncoding:NSUTF8StringEncoding]
                                                        options:0 error:nil];
        NSDictionary *options = [config isKindOfClass:NSDictionary.class] ? config : @{};
        id apps = [config isKindOfClass:NSArray.class] ? config : options[@"apps"];
        NSMutableDictionary *flags = [NSMutableDictionary dictionary];
        for (NSString *key in @[@"midline", @"window", @"ocr", @"clipboard", @"personalize"])
            flags[key] = @(options[key] == (__bridge id)kCFBooleanTrue);
        flags[@"apps"] = [apps isKindOfClass:NSArray.class] ? apps : @[];
        flags[@"profile"] = [options[@"profile"] isKindOfClass:NSString.class] ? options[@"profile"] : @"";
        // Blood supplies an empty effective app list when disabled.
        if (![self.options[@"profile"] isEqual:flags[@"profile"]] ||
            ![self.options[@"personalize"] isEqual:flags[@"personalize"]] ||
            ![[NSSet setWithArray:self.apps ?: @[]] isEqualToSet:[NSSet setWithArray:flags[@"apps"]]])
            [FLInlineContext clear];
        self.baselineField = nil;
        self.options = flags;
        [self configure:flags[@"apps"]];
        return @"";
    }
    if (![self.token isEqual:token]) return @"";
    if ([op isEqual:@"inline-diagnostic"]) { FLInlineLog(value); return @""; }
    if ([op isEqual:@"inline-prefix"]) return self.target.prefix ?: @"";
    if ([op isEqual:@"inline-context"]) return self.context ?: @"";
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
    FLInlineLog(started ? @"request-started" : @"request-rejected");
    return started ? @"1" : @"";
}
@end

NSString *FLInlineCommand(NSString *op, NSString *token, NSString *value) {
    if ([op isEqual:@"inline-available"]) return [FLInlineInference onDeviceAvailable] ? @"1" : @"";
    if ([op isEqual:@"inline-apple-status"]) return [FLInlineInference onDeviceStatus];
    static FLInline *owner;
    if (!owner) owner = [FLInline new];
    return [owner command:op token:token value:value];
}
