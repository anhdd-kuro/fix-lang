#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>
#import <Security/Security.h>
#import <LocalAuthentication/LocalAuthentication.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include <fcntl.h>
#import "migration.h"
#import "segments.h"
#import "BloodPalette.h"
#import "FLSelect.h"
#import "FLInline.h"
#import "FLInlineContext.h"

extern BOOL FLAllowUpdateLaunch(void);
extern void FLCheckForUpdates(BOOL japanese);

extern NSDictionary *FLBind(NSDictionary *);
extern NSDictionary *FLSelection(void);
extern BOOL FLPaste(NSString *);
extern BOOL FLTrusted(void);
extern NSView *FLWidget(NSDictionary *, CGFloat, NSColor *, NSColor *, NSColor *, NSColor *, NSColor *, BOOL);
extern void FLFlushSettings(NSView *document);
extern void FLTray(NSDictionary *);
extern void FLPopup(NSDictionary *);
extern NSView *FLPreview(NSDictionary *, NSString *);

static NSWindow *window;
static NSScrollView *scroll;
static NSDictionary *screen;
BOOL FLJapanese(void) { return [screen[@"language"] isEqual:@"ja"]; }
static NSMutableArray *events;
static NSString *directory;
static BOOL testing;
static BOOL lastTrusted;
static BOOL requestedAccess;
static NSData *reply;
static NSString *fontFamily;
static CGFloat bodySize;

static void useTypography(NSDictionary *view) {
    fontFamily = view[@"fontName"];
    bodySize = [view[@"fontSize"] doubleValue];
}

NSFont *FLFont(CGFloat baseSize, NSFontWeight weight) {
    CGFloat scale = bodySize > 0 ? MAX(11.5, MIN(bodySize, 16)) / 13 : 1;
    // Keep compact navigation and picker labels inside their fixed hit targets.
    CGFloat size = baseSize * ((baseSize <= 12 || baseSize >= 19) ? MIN(1.04, scale) : scale);
    NSFont *fallback = [NSFont systemFontOfSize:size weight:weight];
    if (!fontFamily.length || [fontFamily isEqual:@"System"]) return fallback;
    NSFontDescriptor *descriptor = [NSFontDescriptor fontDescriptorWithFontAttributes:@{
        NSFontFamilyAttribute:fontFamily, NSFontTraitsAttribute:@{NSFontWeightTrait:@(weight)}
    }];
    return [NSFont fontWithDescriptor:descriptor size:size] ?: [NSFont fontWithName:fontFamily size:size] ?: fallback;
}

static NSData *bytes(NSString *s) { return [s dataUsingEncoding:NSUTF8StringEncoding]; }
static NSString *string(NSData *d) { return d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : nil; }
static NSString *json(id obj) { return string([NSJSONSerialization dataWithJSONObject:obj options:0 error:nil]); }
static id decode(NSString *s) { return [NSJSONSerialization JSONObjectWithData:bytes(s) options:0 error:nil]; }

static void enqueue(NSString *identifier, NSString *value) {
    if (!identifier.length) return;
    [events addObject:@{@"id":identifier, @"value":value ?: @""}];
    [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint
        modifierFlags:0 timestamp:0 windowNumber:0 context:nil subtype:0 data1:0 data2:0] atStart:NO];
}
void FLQueueEdit(NSString *identifier, NSString *value) {
    enqueue(identifier, value);
}
void FLAction(NSString *identifier, NSString *value) {
    FLFlushSettings(scroll.documentView);
    enqueue(identifier, value);
}
void FLPasteFailed(NSString *text) {
    if(testing) return;
    BOOL ja=[screen[@"language"] isEqual:@"ja"];
    FLPopup(@{@"kind":@"result", @"title":ja ? @"ペーストできませんでした" : @"Couldn’t paste",
              @"answer":text, @"language":screen[@"language"], @"background":screen[@"background"],
              @"primary":screen[@"primary"], @"accent":screen[@"accent"], @"dark":screen[@"dark"]});
}
void FLShortcut(NSString *identifier, NSString *appName, NSString *bundleID) {
    FLAction([@"key/" stringByAppendingString:identifier],
             json(@{@"app":appName ?: @"", @"bundle":bundleID ?: @""}));
}

static NSColor *color(NSString *hex) {
    unsigned n=0;
    NSScanner *scanner=[NSScanner scannerWithString:hex];
    [scanner scanString:@"#" intoString:nil];
    [scanner scanHexInt:&n];
    return [NSColor colorWithSRGBRed:((n>>16)&255)/255. green:((n>>8)&255)/255. blue:(n&255)/255. alpha:1];
}

@interface FLCanvas : NSView
@end
@implementation FLCanvas
- (BOOL)isFlipped { return YES; }
- (BOOL)mouseDownCanMoveWindow { return YES; }
@end

@interface FLRailItem : NSButton
@property NSColor *hover;
@property NSColor *ink;
@property NSColor *muted;
@property NSImageView *icon;
@property NSTextField *caption;
@property BOOL chosen;
@property NSString *targetPage;
@end
@implementation FLRailItem
- (BOOL)isFlipped { return YES; }
- (void)mouseEntered:(NSEvent *)event {
    if (!self.chosen) {
        self.icon.layer.backgroundColor = self.hover.CGColor;
        self.icon.contentTintColor = self.ink;
        self.caption.textColor = self.ink;
    }
}
- (void)mouseExited:(NSEvent *)event {
    if (!self.chosen) {
        self.icon.layer.backgroundColor = nil;
        self.icon.contentTintColor = self.muted;
        self.caption.textColor = self.muted;
    }
}
- (void)resetCursorRects { [self addCursorRect:self.bounds cursor:NSCursor.pointingHandCursor]; }
- (NSView *)hitTest:(NSPoint)point { return [super hitTest:point] ? self : nil; }
- (void)pick:(id)sender { [self.window makeFirstResponder:nil]; FLAction(@"page",self.targetPage); }
@end

static void paint(NSView *v, NSColor *c) {
    v.wantsLayer=YES;
    v.layer.backgroundColor=c.CGColor;
}

@interface FLRail : FLCanvas
@property(copy) NSArray<FLRailItem *> *buttons;
@property NSView *divider;
@end
@implementation FLRail
- (void)layout {
    [super layout];
    CGFloat height = NSHeight(self.bounds), width = NSWidth(self.bounds);
    NSUInteger count = self.buttons.count;
    if (!count) return;
    CGFloat pitch = MIN(65, floor((height - 44) / count));
    CGFloat settingsTop = height - pitch - 6;
    for (NSUInteger i = 0; i < count; i++) {
        CGFloat top = i + 1 == count ? settingsTop : 38 + i * pitch;
        self.buttons[i].frame = NSMakeRect(0, top, width, pitch);
    }
    self.divider.hidden = settingsTop - (38 + (count - 1) * pitch) < 20;
    self.divider.frame = NSMakeRect((width - 32) / 2, settingsTop - 10, 32, 1);
}
@end

static void addRail(FLRail *sidebar, NSDictionary *d, NSColor *foreground, NSColor *background) {
    NSArray *items = d[@"rail"];
    CGFloat width = NSWidth(sidebar.bounds);
    BOOL dark = [d[@"dark"] boolValue];
    BOOL blood = FLIsBlood(color(d[@"primary"]));
    NSColor *ink = [background blendedColorWithFraction:dark ? 0.86 : 0.95 ofColor:foreground];
    NSColor *muted = [background blendedColorWithFraction:dark ? 0.74 : 0.78 ofColor:foreground];
    NSColor *selected = [background blendedColorWithFraction:dark ? 0.04 : 0.09 ofColor:foreground];
    NSColor *hover = [background blendedColorWithFraction:dark ? 0.02 : 0.045 ofColor:foreground];
    if (blood) {
        ink = NSColor.whiteColor;
        muted = FLBloodOnSurface();
        selected = FLBloodOutline();
        hover = FLBloodSurface();
    }
    paint(sidebar, background);
    for (NSDictionary *item in items) {
        FLRailItem *button = [[FLRailItem alloc] initWithFrame:NSMakeRect(0, 0, width, 65)];
        button.title = @"";
        button.targetPage = item[@"id"];
        button.identifier = [@"rail/" stringByAppendingString:button.targetPage];
        button.chosen = [button.targetPage isEqual:d[@"page"]];
        button.bordered = NO;
        button.target = button;
        button.action = @selector(pick:);
        button.hover = hover;
        button.ink = ink;
        button.muted = muted;
        button.accessibilityLabel = item[@"text"];
        button.accessibilitySelected = button.chosen;
        [button addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
            options:NSTrackingInVisibleRect|NSTrackingMouseEnteredAndExited|NSTrackingActiveInActiveApp
            owner:button userInfo:nil]];

        NSImage *icon = [NSImage imageWithSystemSymbolName:item[@"value"] accessibilityDescription:nil];
        NSImageView *image = [NSImageView imageViewWithImage:[icon imageWithSymbolConfiguration:
            [NSImageSymbolConfiguration configurationWithPointSize:15 weight:NSFontWeightMedium]]];
        image.frame = NSMakeRect((width - 32) / 2, 5, 32, 32);
        image.imageScaling = NSImageScaleNone;
        image.contentTintColor = button.chosen ? ink : muted;
        paint(image, button.chosen ? selected : NSColor.clearColor);
        image.layer.cornerRadius = 12;
        button.icon = image;
        [button addSubview:image];
        NSTextField *label = [NSTextField labelWithString:item[@"text"]];
        label.alignment = NSTextAlignmentCenter;
        label.textColor = image.contentTintColor;
        label.font = FLFont(12, button.chosen ? NSFontWeightMedium : NSFontWeightRegular);
        label.frame = NSMakeRect(0, 41, width, 18);
        button.caption = label;
        [button addSubview:label];
        [sidebar addSubview:button];
    }
    sidebar.buttons = sidebar.subviews;
    sidebar.divider = [NSView new];
    paint(sidebar.divider, blood ? FLBloodOutline() : [background blendedColorWithFraction:0.12 ofColor:ink]);
    [sidebar addSubview:sidebar.divider];
    sidebar.needsLayout = YES;
}

extern CGFloat FLLayoutWidgets(NSView *, NSArray *, NSColor *, NSColor *, NSColor *, NSColor *, NSColor *, BOOL);

static NSString *openFold(NSDictionary *d) {
    for (NSDictionary *widget in d[@"widgets"])
        if ([widget[@"kind"] isEqual:@"fold"] && [widget[@"value"] isEqual:@"1"]) return widget[@"id"];
    return nil;
}

static void render(NSDictionary *d) {
    NSString *opened = openFold(d);
    BOOL reveal = opened && ![opened isEqual:openFold(screen)];
    BOOL sameRoute = [screen[@"route"] isEqual:d[@"route"]];
    CGFloat offset = sameRoute ? scroll.contentView.bounds.origin.y : 0;
    NSView *previous = [screen[@"page"] isEqual:d[@"page"]] ? window.contentView : nil;
    NSResponder *focus = window.firstResponder;
    // AppKit detaches its shared field editor when we replace the content view.
    NSRange selection = NSMakeRange(NSNotFound, 0);
    if ([focus isKindOfClass:NSTextView.class]) {
        NSTextView *editor = (NSTextView *)focus;
        if (editor.isFieldEditor) focus = (NSResponder *)editor.delegate;
        if (![focus isKindOfClass:NSSecureTextField.class]) selection = editor.selectedRange;
    }
    // A tab change replaces the route but keeps the segmented tab control.
    if (!sameRoute && !([focus isKindOfClass:NSView.class] && [((NSView *)focus).superview isKindOfClass:FLChoice.class]))
        focus = nil;
    screen = d;
    useTypography(d);
    BOOL dark = [d[@"dark"] boolValue];
    window.appearance = [NSAppearance appearanceNamed:dark ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua];
    NSColor *bg = color(d[@"background"]), *primary = color(d[@"primary"]), *selected = color(d[@"accent"]);
    BOOL blood = FLIsBlood(primary);
    NSColor *ink = blood ? NSColor.whiteColor : dark ? color(@"#F5F4F3") : color(@"#181819");
    NSColor *muted = blood ? FLBloodOnSurface() : [bg blendedColorWithFraction:0.70 ofColor:ink];
    NSColor *card = blood ? FLBloodSurface() : [bg blendedColorWithFraction:0.045 ofColor:ink];
    window.backgroundColor = bg;
    NSSize size = window.contentView.bounds.size;
    CGFloat w = size.width, h = size.height, rail = 80, header = 54;
    FLCanvas *root = [[FLCanvas alloc] initWithFrame:NSMakeRect(0, 0, w, h)];
    window.contentView = root;
    paint(root, bg);
    FLRail *sidebar = [[FLRail alloc] initWithFrame:NSMakeRect(0, 0, rail, h)];
    sidebar.autoresizingMask = NSViewHeightSizable;
    [root addSubview:sidebar];
    addRail(sidebar, d, ink, blood ? FLBloodContainer() : [bg blendedColorWithFraction:0.06 ofColor:ink]);

    CGFloat left = rail + 16, inner = w - left - 16;
    NSTextField *heading = [NSTextField labelWithString:d[@"title"]];
    heading.font = FLFont(24, NSFontWeightBold);
    heading.textColor = ink;
    heading.frame = NSMakeRect(left - 2, 12, inner, 31);
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 260000
    if (@available(macOS 26.0, *)) heading.accessibilityRole = NSAccessibilityHeadingRole;
#endif
    [root addSubview:heading];
    CGFloat right = w - 16;
    if (![d[@"page"] isEqual:@"settings"]) {
        NSDictionary *language = @{@"kind":@"segment", @"id":@"language", @"options":@[@"English",@"日本語"],
            @"value":[d[@"language"] isEqual:@"ja"] ? @"日本語" : @"English"};
        NSView *picker = FLWidget(language, 144, ink, muted, primary, card, selected, [d[@"locked"] boolValue]);
        picker.autoresizingMask = NSViewMinXMargin;
        right -= NSWidth(picker.frame);
        [picker setFrameOrigin:NSMakePoint(right, floor((header - NSHeight(picker.frame)) / 2))];
        [root addSubview:picker];
        right -= 12;
    }
    NSMutableArray *body = [NSMutableArray array];
    for (NSDictionary *spec in d[@"widgets"]) {
        if ([spec[@"id"] isEqual:@"dash/range"]) {
            NSView *range = FLWidget(spec, 190, ink, muted, primary, card, selected, NO);
            range.autoresizingMask = NSViewMinXMargin;
            [range setFrameOrigin:NSMakePoint(right - NSWidth(range.frame), floor((header - NSHeight(range.frame)) / 2))];
            [root addSubview:range];
        } else {
            [body addObject:spec];
        }
    }
    scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(rail, header, w - rail, h - header)];
    scroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    scroll.hasVerticalScroller = YES;
    scroll.drawsBackground = NO;
    scroll.scrollerStyle = NSScrollerStyleOverlay;
    FLCanvas *doc = [[FLCanvas alloc] initWithFrame:NSMakeRect(0, 0, w - rail, h - header)];
    doc.autoresizingMask = NSViewNotSizable;
    CGFloat bottom = FLLayoutWidgets(doc, body, ink, muted, primary, card, selected, [d[@"locked"] boolValue]);
    [doc setFrameSize:NSMakeSize(w - rail, MAX(h - header, bottom + 16))];
    scroll.documentView = doc;
    [root addSubview:scroll];
    [doc scrollPoint:NSMakePoint(0, offset)];
    // Closing the previous fold or creating a preset can leave the open header off screen.
    for (NSView *row in doc.subviews)
        if (reveal && [row.identifier isEqual:opened] && !NSContainsRect(doc.visibleRect, row.frame))
            [doc scrollPoint:NSMakePoint(0, MAX(0, NSMinY(row.frame) - 12))];
    BOOL restored = [FLChoice restoreFrom:previous to:root focus:focus];
    if (restored && selection.location != NSNotFound && [window.firstResponder isKindOfClass:NSTextView.class]) {
        NSTextView *editor = (NSTextView *)window.firstResponder;
        NSUInteger length = editor.string.length;
        selection.location = MIN(selection.location, length);
        selection.length = MIN(selection.length, length - selection.location);
        editor.selectedRange = selection;
    }
    [window displayIfNeeded];
}

static void showDashboard(void) {
    if (testing) return;
    if (NSApp.activationPolicy != NSApplicationActivationPolicyRegular)
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
    [window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
}

@interface FLApp : NSObject <NSApplicationDelegate, NSWindowDelegate>
@end
@implementation FLApp
- (void)applicationDidBecomeActive:(NSNotification *)notification {
    if (testing || !screen || !requestedAccess) return;
    BOOL trusted = FLTrusted();
    if (trusted == lastTrusted) return;
    lastTrusted = trusted;
    FLAction(@"access-changed", @"");
}
- (void)applicationDidResignActive:(NSNotification *)notification { FLFlushSettings(scroll.documentView); }
- (void)windowDidResignKey:(NSNotification *)notification {
    for (NSWindow *child in window.childWindows)
        if ([FLSelect isPickerPanel:child]) return;
    FLFlushSettings(scroll.documentView);
}
- (void)windowWillClose:(NSNotification *)notification {
    if (notification.object != window) return;
    FLFlushSettings(scroll.documentView);
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
}
- (void)quit:(id)sender {
    FLAction(@"quit",@"");
}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)shown {
    showDashboard();
    return YES;
}
- (void)windowDidEndLiveResize:(NSNotification *)note {
    [window makeFirstResponder:nil];
    FLAction(@"layout",@"");
}
@end
static FLApp *delegate;
static NSString *start(NSString *testPath) {
    testing=testPath.length>0;
    events=[NSMutableArray array];
    [NSApplication sharedApplication];
    delegate=[FLApp new];
    NSApp.delegate=delegate;
    NSString *base=[NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory,NSUserDomainMask,YES) firstObject];
    if(!testing && NSBundle.mainBundle.bundleIdentifier && [NSRunningApplication runningApplicationsWithBundleIdentifier:NSBundle.mainBundle.bundleIdentifier].count>1) {
        for(NSRunningApplication *app in [NSRunningApplication runningApplicationsWithBundleIdentifier:NSBundle.mainBundle.bundleIdentifier])
            if(app.processIdentifier!=NSProcessInfo.processInfo.processIdentifier) [app activateWithOptions:0];
        return @"";
    }
    [NSApp setActivationPolicy:testing ? NSApplicationActivationPolicyAccessory : NSApplicationActivationPolicyRegular];
    NSMenu *menu=[NSMenu new];
    NSMenu *appMenu=[NSMenu new];
    [menu addItemWithTitle:@"FixLang" action:nil keyEquivalent:@""].submenu=appMenu;
    [appMenu addItemWithTitle:@"Hide FixLang" action:@selector(hide:) keyEquivalent:@"h"];
    [appMenu addItemWithTitle:@"Close Window" action:@selector(performClose:) keyEquivalent:@"w"];
    [appMenu addItemWithTitle:@"Quit FixLang" action:@selector(quit:) keyEquivalent:@"q"].target=delegate;
    NSMenu *edit=[[NSMenu alloc] initWithTitle:@"Edit"];
    [menu addItemWithTitle:@"Edit" action:nil keyEquivalent:@""].submenu=edit;
    [edit addItemWithTitle:@"Undo" action:@selector(undo:) keyEquivalent:@"z"];
    [edit addItemWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"];
    [edit addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
    [edit addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];
    [edit addItemWithTitle:@"Select All" action:@selector(selectAll:) keyEquivalent:@"a"];
    NSApp.mainMenu=menu;
    [NSApp finishLaunching];
    if(!testing && !FLAllowUpdateLaunch()) return @"";
    directory=testing ? testPath : FLPrepareData([base stringByAppendingPathComponent:@"fix-lang"]);
    if(!directory.length) return @"";
    if(testing && ![NSFileManager.defaultManager createDirectoryAtPath:directory withIntermediateDirectories:YES
        attributes:@{NSFilePosixPermissions:@0700} error:nil]) return @"";
    // macOS temporary paths use /var, a symlink. Keep SQLite NOFOLLOW on the file.
    char resolved[PATH_MAX];
    if(!realpath(directory.fileSystemRepresentation,resolved)) return @"";
    directory=[NSFileManager.defaultManager stringWithFileSystemRepresentation:resolved length:strlen(resolved)];
    if(testing) {
        NSArray *items=[NSFileManager.defaultManager contentsOfDirectoryAtPath:directory error:nil];
        if(!items || items.count) return @"";
    }

    window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,1020,720)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable|NSWindowStyleMaskFullSizeContentView
        backing:NSBackingStoreBuffered defer:NO];
    window.title=@"FixLang";
    window.titlebarAppearsTransparent=YES;
    window.titleVisibility=NSWindowTitleHidden;
    window.movableByWindowBackground=YES;
    window.releasedWhenClosed=NO;
    window.delegate=delegate;
    window.minSize=NSMakeSize(760,540);
    [window center];
    showDashboard();
    return directory;
}

// Legacy file-based Keychains can prompt despite LAContext. All provider
// lookups run serially on the main thread. Limit the process-wide change
// to the synchronous automatic read.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
static OSStatus automaticRead(CFDictionaryRef query, CFTypeRef *data) {
    Boolean allowed;
    OSStatus result = SecKeychainGetUserInteractionAllowed(&allowed);
    if (result != errSecSuccess) return result;
    if (!allowed) return SecItemCopyMatching(query, data);
    @try {
        result = SecKeychainSetUserInteractionAllowed(false);
        if (result == errSecSuccess) result = SecItemCopyMatching(query, data);
    } @finally {
        OSStatus restored = SecKeychainSetUserInteractionAllowed(allowed);
        if (restored != errSecSuccess) result = restored;
    }
    return result;
}
#pragma clang diagnostic pop

static NSString *keychain(NSString *op, NSString *account, NSString *value) {
    if (testing || !account.length) return @"";
    // Ad-hoc updates can prompt again per item. Reuse successful reads for
    // this process only and remove them on any attempted account change.
    static NSMutableDictionary<NSString *,NSString *> *sessionKeys;
    static NSMutableDictionary<NSString *,NSDate *> *denied;
    static NSMutableDictionary<NSString *,NSDate *> *automaticDenied;
    static BOOL warned;
    if (!sessionKeys) {
        sessionKeys=[NSMutableDictionary dictionary];
        denied=[NSMutableDictionary dictionary];
        automaticDenied=[NSMutableDictionary dictionary];
    }
    NSDictionary *q=@{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService:FLProviderService,(__bridge id)kSecAttrAccount:account};
    BOOL automatic = [op isEqual:@"automatic-secret"];
    if (automatic || [op isEqual:@"secret"]) {
        if (sessionKeys[account]) return sessionKeys[account];
        if (automatic && automaticDenied[account].timeIntervalSinceNow>0) return @"";
        if (denied[account].timeIntervalSinceNow>0) return @"";
        NSMutableDictionary *read=[q mutableCopy];
        read[(__bridge id)kSecReturnData]=@YES;
        if (automatic) {
            LAContext *context = [LAContext new];
            context.interactionNotAllowed = YES;
            read[(__bridge id)kSecUseAuthenticationContext] = context;
        }
        CFTypeRef data=NULL;
        CFDictionaryRef query = (__bridge CFDictionaryRef)read;
        OSStatus result = automatic ? automaticRead(query, &data) : SecItemCopyMatching(query, &data);
        NSString *key = string(CFBridgingRelease(data));
        if (automatic && (result != errSecSuccess || !key.length)) {
            automaticDenied[account] = [NSDate dateWithTimeIntervalSinceNow:60];
            return @"";
        }
        if(result!=errSecSuccess) {
            if (result!=errSecItemNotFound) denied[account]=[NSDate dateWithTimeIntervalSinceNow:60];
            if (result!=errSecItemNotFound && !warned) {
                warned=YES;
                NSAlert *alert=[NSAlert new];
                BOOL ja=[screen[@"language"] isEqual:@"ja"];
                alert.messageText=ja ? @"キーチェーンにアクセスできません" : @"Couldn’t access Keychain";
                alert.informativeText=ja ? @"キーチェーンのロックを解除して再試行してください。" : @"Unlock your Keychain and allow FixLang access, then try again.";
                [alert runModal];
            }
            return @"";
        }
        if (key.length) sessionKeys[account]=key;
        return key ?: @"";
    }
    [sessionKeys removeObjectForKey:account];
    [denied removeObjectForKey:account];
    [automaticDenied removeObjectForKey:account];
    OSStatus result;
    if(!value.length) {
        result=SecItemDelete((__bridge CFDictionaryRef)q);
        return result==errSecSuccess||result==errSecItemNotFound?@"1":@"";
    }
    NSDictionary *update=@{(__bridge id)kSecValueData:bytes(value)};
    result=SecItemUpdate((__bridge CFDictionaryRef)q,(__bridge CFDictionaryRef)update);
    if(result==errSecItemNotFound){
        NSMutableDictionary *insert=[q mutableCopy];
        [insert addEntriesFromDictionary:update];
        result=SecItemAdd((__bridge CFDictionaryRef)insert,NULL);
    }
    return result==errSecSuccess?@"1":@"";
}

static NSTask *activeWorker;
static void worker(NSString *identifier, NSString *payload) {
    NSTask *task=[NSTask new];
    task.executableURL=NSBundle.mainBundle.executableURL;
    task.arguments=@[@"--worker"];
    NSPipe *inPipe=[NSPipe pipe], *outPipe=[NSPipe pipe];
    // Cancellation can close the reader while the request is still being written.
    if (fcntl(inPipe.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) == -1) {
        FLAction(identifier, @"");
        return;
    }
    task.standardInput=inPipe;
    task.standardOutput=outPipe;
    task.standardError=[NSFileHandle fileHandleWithNullDevice];
    // Drain stdout concurrently. EOF can precede exit, and waitUntilExit can
    // keep the reply waiting for another run-loop iteration.
    dispatch_group_t exited = dispatch_group_create();
    dispatch_group_enter(exited);
    task.terminationHandler = ^(NSTask *finished) {
        (void)finished;
        dispatch_group_leave(exited);
    };
    if (![task launchAndReturnError:nil]) {
        dispatch_group_leave(exited);
        FLAction(identifier,@"");
        return;
    }
    activeWorker=task;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        @autoreleasepool {
            [inPipe.fileHandleForWriting writeData:bytes(payload) error:nil];
            [inPipe.fileHandleForWriting closeFile];
            NSData *result=[outPipe.fileHandleForReading readDataToEndOfFileAndReturnError:nil];
            dispatch_group_notify(exited, dispatch_get_main_queue(), ^{
                if (task != activeWorker) return;
                activeWorker=nil;
                FLAction(identifier,task.terminationStatus==0 ? string(result) : @"");
            });
        }
    });
}

static NSString *command(NSString *op, NSString *key, NSString *v) {
    if ([op isEqual:@"inline-clipboard"]) return testing ? @"" : [FLInlineContext clipboardPermission:[key isEqual:@"request"]];
    if ([op isEqual:@"inline-screen"]) return testing ? @"" : [FLInlineContext screenPermission:[key isEqual:@"request"]];
    if ([op hasPrefix:@"inline-"]) return testing ? @"" : FLInlineCommand(op, key, v);
    if([op isEqual:@"init"]) return start(v);
    if([op isEqual:@"next"]){
        while(!events.count) @autoreleasepool {
            NSEvent *e=[NSApp nextEventMatchingMask:NSEventMaskAny untilDate:NSDate.distantFuture inMode:NSDefaultRunLoopMode dequeue:YES];
            if(e) [NSApp sendEvent:e];
            [NSApp updateWindows];
        }
        NSString *event=json(events.firstObject);
        [events removeObjectAtIndex:0];
        return event;
    }
    if([op isEqual:@"render"]){ render(decode(v)); return @""; }
    if([op isEqual:@"show"]){ showDashboard(); return @""; }
    if([op isEqual:@"popup"]){ if(!testing) FLPopup(decode(v)); return @""; }
    if([op isEqual:@"tray"]){ if(!testing) { NSDictionary *view=decode(v); useTypography(view); FLTray(view); } return @""; }
    if([op isEqual:@"bind"]) return testing?@"{}":json(FLBind(decode(v)));
    if([op isEqual:@"selection"]) return testing?@"{}":json(FLSelection());
    if([op isEqual:@"paste"]) return !testing && FLPaste(v)?@"1":@"";
    if([op isEqual:@"trusted"]) {
        lastTrusted = !testing && FLTrusted();
        return lastTrusted ? @"1" : @"";
    }
    if([op isEqual:@"cancel"]){
        if(activeWorker.running) [activeWorker terminate];
        activeWorker=nil;
        return @"";
    }
    if([op isEqual:@"worker"]){ worker(key,v); return @""; }
    if([op isEqual:@"automatic-secret"] || [op isEqual:@"secret"] || [op isEqual:@"store"]) return keychain(op,key,v);
    if([op isEqual:@"uuid"]) return NSUUID.UUID.UUIDString;
    if([op isEqual:@"now"]) return [NSString stringWithFormat:@"%lld",(long long)NSDate.date.timeIntervalSince1970];
    if([op isEqual:@"version"]) return [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"dev";
    if([op isEqual:@"locale"]) return NSLocale.preferredLanguages.firstObject;
    if([op isEqual:@"environment"]){
        TISInputSourceRef source=TISCopyCurrentKeyboardInputSource();
        NSString *keyboard=source?(__bridge NSString *)TISGetInputSourceProperty(source,kTISPropertyLocalizedName):@"";
        NSString *result=[NSString stringWithFormat:@"System language: %@\nKeyboard: %@\nLocal time: %@",NSLocale.preferredLanguages.firstObject,keyboard?:@"",[NSDate.date descriptionWithLocale:NSLocale.currentLocale]];
        if(source) CFRelease(source);
        return result;
    }
    if([op isEqual:@"load"]||[op isEqual:@"save"]){
        NSString *file=[directory stringByAppendingPathComponent:@"profiles.json"];
        if ([op isEqual:@"load"]) return [NSFileManager.defaultManager fileExistsAtPath:file] ? (string([NSData dataWithContentsOfFile:file]) ?: @"!") : @"";
        return [bytes(v) writeToFile:file options:NSDataWritingAtomic error:nil]?@"1":@"";
    }
    if([op isEqual:@"test-field"] && testing){
        for(NSView *row in scroll.documentView.subviews) {
            if(![row.identifier isEqual:key]) continue;
            NSControl *field=(NSControl *)row.subviews.lastObject;
            if([field isKindOfClass:NSTextField.class]) return field.enabled ? @"enabled" : @"locked";
        }
        return @"";
    }
    if([op isEqual:@"preview"] && testing){
        NSDictionary *data=decode(v);
        useTypography(data);
        for(NSString *kind in @[@"tray",@"result"]){
            NSView *view=FLPreview(data,kind);
            if(!view) return @"";
            NSWindow *host=[[NSWindow alloc] initWithContentRect:view.bounds styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
            host.contentView=view;
            [host displayIfNeeded];
            NSRect area=[kind isEqual:@"tray"] ? NSMakeRect(6,425,324,110) : NSMakeRect(8,7,544,252);
            NSBitmapImageRep *rep=[view bitmapImageRepForCachingDisplayInRect:area];
            [view cacheDisplayInRect:area toBitmapImageRep:rep];
            NSString *name=[NSString stringWithFormat:@"%@-%@.png",kind,key];
            if(![[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:[directory stringByAppendingPathComponent:name] atomically:YES]) return @"";
        }
        return @"1";
    }
    if ([op isEqual:@"test-suggestions"] && testing) {
        NSView *document = scroll.documentView;
        for (NSView *row in document.subviews) {
            NSControl *control = (NSControl *)row.subviews.lastObject;
            if (!key.length) {
                if (![control isKindOfClass:NSTextField.class] || ![control.stringValue hasPrefix:v]) continue;
            } else {
                if (![row.identifier isEqual:key]) continue;
                if (v.length && (!control.enabled || ![control.stringValue isEqual:v])) return @"";
            }
            CGFloat inset = [control isKindOfClass:NSButton.class] && v.length ? 140 : 54;
            [document scrollPoint:NSMakePoint(0, MAX(0, NSMinY(row.frame) - inset))];
            [window displayIfNeeded];
            return @"1";
        }
        return @"";
    }
    if([op isEqual:@"snapshot"] && testing){
        NSView *view=window.contentView;
        NSRect area=key.length?NSRectFromString(key):NSInsetRect(view.bounds,1,1);
        NSBitmapImageRep *rep=[view bitmapImageRepForCachingDisplayInRect:area];
        [view cacheDisplayInRect:area toBitmapImageRep:rep];
        return [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:[directory stringByAppendingPathComponent:v] atomically:YES]?@"1":@"";
    }
    if(testing) return @"";
    if([op isEqual:@"request-access"]) {
        // macOS prompts asynchronously. Recheck on return from System Settings.
        if (!requestedAccess && !FLTrusted()) {
            requestedAccess = YES;
            FLInlineLog(@"access-required");
            NSDictionary *options = @{(__bridge NSString *)kAXTrustedCheckOptionPrompt: @YES};
            lastTrusted = AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
        }
        return @"";
    }
    if([op isEqual:@"updates"]) {
        FLCheckForUpdates([screen[@"language"] isEqual:@"ja"]);
        return @"";
    }
    if([op isEqual:@"copy"]){
        [NSPasteboard.generalPasteboard clearContents];
        return [NSPasteboard.generalPasteboard setString:v forType:NSPasteboardTypeString]?@"1":@"";
    }
    if([op isEqual:@"releases"]){
        NSString *version=[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
        NSString *base=@"https://github.com/anhdd-kuro/fix-lang/releases";
        NSString *url=version ? [base stringByAppendingFormat:@"/tag/v%@",version] : base;
        [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:url]];
    }
    if([op isEqual:@"settings"]) [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"]];
    if([op isEqual:@"savefile"]){
        NSSavePanel *p=[NSSavePanel savePanel];
        p.nameFieldStringValue=key;
        if([p runModal]==NSModalResponseOK && [bytes(v) writeToURL:p.URL atomically:YES]) return @"1";
    }
    if ([op isEqual:@"choose-apps"]) {
        NSOpenPanel *panel = [NSOpenPanel openPanel];
        panel.allowedContentTypes = @[UTTypeApplicationBundle];
        panel.allowsMultipleSelection = YES;
        panel.directoryURL = [NSURL fileURLWithPath:@"/Applications" isDirectory:YES];
        if ([panel runModal] != NSModalResponseOK) return @"[]";
        NSMutableArray *apps = [NSMutableArray array];
        for (NSURL *url in panel.URLs) {
            NSBundle *bundle = [NSBundle bundleWithURL:url];
            NSString *name = [NSFileManager.defaultManager displayNameAtPath:url.path];
            if ([name.pathExtension.lowercaseString isEqual:@"app"]) name = name.stringByDeletingPathExtension;
            if (bundle.bundleIdentifier.length && name.length)
                [apps addObject:@{@"bundle":bundle.bundleIdentifier, @"app":name}];
        }
        return json(apps);
    }
    if([op isEqual:@"openfile"]){
        NSOpenPanel *p=[NSOpenPanel openPanel];
        if([p runModal]==NSModalResponseOK) return string([NSData dataWithContentsOfURL:p.URL]);
    }
    if([op isEqual:@"confirm"]||[op isEqual:@"input"]||[op isEqual:@"alert"]){
        NSAlert *alert=[NSAlert new];
        alert.messageText=key;
        NSTextField *field=nil;
        if([op isEqual:@"input"]){
            field=[[NSTextField alloc] initWithFrame:NSMakeRect(0,0,280,24)];
            field.stringValue=v;
            alert.accessoryView=field;
            alert.window.initialFirstResponder=field;
        } else {alert.informativeText=v;}
        [alert addButtonWithTitle:@"OK"];
        if(![op isEqual:@"alert"]){
            NSButton *cancel=[alert addButtonWithTitle:[NSLocale.preferredLanguages.firstObject hasPrefix:@"ja"]?@"キャンセル":@"Cancel"];
            cancel.keyEquivalent=@"\e";
            if([op isEqual:@"confirm"]){ alert.buttons.firstObject.keyEquivalent=@""; cancel.keyEquivalent=@"\r"; }
        }
        [NSApp activateIgnoringOtherApps:YES];
        if([alert runModal]==NSAlertFirstButtonReturn) return field?field.stringValue:@"1";
    }
    return @"";
}
static NSString *utf8(const uint8_t *p,size_t n){
    return [[NSString alloc] initWithBytes:p length:n encoding:NSUTF8StringEncoding] ?: @"";
}
uint64_t fl_call(const uint8_t *op,size_t a,const uint8_t *key,size_t b,const uint8_t *v,size_t c){
    @autoreleasepool {
        reply=bytes(command(utf8(op,a),utf8(key,b),utf8(v,c)) ?: @"");
        return reply.length;
    }
}
void fl_read(uint8_t *out,size_t n){
    if(n==reply.length && n) memcpy(out,reply.bytes,n);
    reply=nil;
}
