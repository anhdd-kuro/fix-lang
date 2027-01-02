// Exercise AppKit delegate ordering offscreen with disposable text, no Keychain or hotkeys.
#import <Security/Security.h>
#import <LocalAuthentication/LocalAuthentication.h>
#include <assert.h>
#import <objc/runtime.h>

static Boolean interaction = true;
static BOOL failGet, failDisable, failRestore;
static int reads;
static OSStatus mockGet(Boolean *state) {
    *state = interaction;
    return failGet ? errSecNotAvailable : errSecSuccess;
}
static OSStatus mockSet(Boolean state) {
    if (state ? failRestore : failDisable) return errSecNotAvailable;
    interaction = state;
    return errSecSuccess;
}
static OSStatus mockRead(CFDictionaryRef query, CFTypeRef *data) {
    LAContext *context = ((__bridge NSDictionary *)query)[(__bridge id)kSecUseAuthenticationContext];
    if (context) assert(context.interactionNotAllowed && !interaction);
    else assert(interaction);
    reads++;
    if (reads == 1) return errSecItemNotFound;
    *data = CFBridgingRetain([@(reads).stringValue dataUsingEncoding:NSUTF8StringEncoding]);
    return errSecSuccess;
}
#define SecKeychainGetUserInteractionAllowed mockGet
#define SecKeychainSetUserInteractionAllowed mockSet
#define SecItemCopyMatching mockRead
#define SecItemUpdate(q, update) ((void)(update), errSecAuthFailed)
#define SecItemAdd(q, result) ((void)(q), errSecAuthFailed)
#define SecItemDelete(q) errSecSuccess
#import <ApplicationServices/ApplicationServices.h>
static int promptCount;
static BOOL allowed;
BOOL mockTrusted(void) { return allowed; }
static Boolean mockPrompt(CFDictionaryRef options) {
    assert(CFDictionaryGetValue(options, kAXTrustedCheckOptionPrompt) == kCFBooleanTrue);
    promptCount++;
    return false;
}
#define FLTrusted mockTrusted
#define AXIsProcessTrustedWithOptions mockPrompt
#import "../mac.m"
#undef AXIsProcessTrustedWithOptions
#undef FLTrusted
#undef SecKeychainGetUserInteractionAllowed
#undef SecKeychainSetUserInteractionAllowed
#undef SecItemCopyMatching
#undef SecItemUpdate
#undef SecItemAdd
#undef SecItemDelete

static void checkAccessPrompt(void) {
    testing = YES;
    command(@"request-access", @"", @"");
    testing = NO;
    allowed = YES;
    command(@"request-access", @"", @"");
    assert(!promptCount);
    allowed = NO;
    command(@"request-access", @"", @"");
    command(@"request-access", @"", @"");
    assert(promptCount == 1);
    assert(events.count == 1 && [events.firstObject[@"value"] isEqual:@"access-required"]);
    [events removeAllObjects];
    screen = @{};
    FLApp *app = [FLApp new];
    NSNotification *note = [NSNotification notificationWithName:NSApplicationDidBecomeActiveNotification object:NSApp];
    [app applicationDidBecomeActive:note];
    assert(!events.count);
    allowed = YES;
    [app applicationDidBecomeActive:note];
    [app applicationDidBecomeActive:note];
    assert(events.count == 1 && [events.firstObject[@"id"] isEqual:@"access-changed"]);
    [events removeAllObjects];
    screen = nil;
    allowed = lastTrusted = requestedAccess = NO;
}

static void checkAutomaticKeychain(void) {
    NSString *op = @"automatic-secret";
    failGet = YES;
    assert(!keychain(op, @"get", @"").length && !reads && interaction);
    failGet = NO;
    failDisable = YES;
    assert(!keychain(op, @"set", @"").length && !reads && interaction);
    failDisable = NO;
    assert(!keychain(op, @"a", @"").length && reads == 1 && interaction);
    assert(!keychain(op, @"a", @"").length && reads == 1);
    assert([keychain(@"secret", @"a", @"") isEqual:@"2"]);
    assert(!keychain(@"store", @"a", @"changed").length);
    assert([keychain(op, @"a", @"") isEqual:@"3"] && interaction);
    assert([keychain(@"store", @"a", @"") isEqual:@"1"]);
    interaction = false;
    assert([keychain(op, @"a", @"") isEqual:@"4"] && !interaction);
    interaction = true;
    failRestore = YES;
    assert(!keychain(op, @"restore", @"").length && reads == 5);
    failRestore = NO;
    interaction = true;
    assert(!keychain(op, @"restore", @"").length && reads == 5);
    assert([keychain(@"secret", @"restore", @"") isEqual:@"6"]);
}

#import "../widgets.m"
#import "../popups.m"

static void checkEdit(NSString *kind, NSString *identifier, NSString *next) {
    NSColor *ink = NSColor.whiteColor;
    NSDictionary *spec = @{@"kind":kind, @"id":identifier, @"text":@"Field", @"value":@"", @"extra":@""};
    FLWidgetView *widget = (FLWidgetView *)FLWidget(spec, 400, ink, ink, ink, ink, ink, NO);
    scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0,0,420,300)];
    scroll.documentView = [[NSView alloc] initWithFrame:scroll.bounds];
    [scroll.documentView addSubview:widget];
    window.contentView = scroll;
    NSTextView *editor;
    if ([kind isEqual:@"editor"]) {
        editor = [(NSScrollView *)widget.subviews.lastObject documentView];
        editor.string = @"test draft";
        [widget textDidChange:[NSNotification notificationWithName:NSTextDidChangeNotification object:editor]];
    } else {
        NSTextField *field = widget.subviews.lastObject;
        [window makeFirstResponder:field];
        editor = (NSTextView *)field.currentEditor;
        assert(editor);
        editor.string = @"test draft";
        [widget controlTextDidChange:[NSNotification notificationWithName:NSControlTextDidChangeNotification object:field]];
    }
    FLAction(next, @"");
    [window makeFirstResponder:nil];
    [widget removeFromSuperview];
    assert(events.count == 2);
    assert([events.firstObject[@"id"] isEqual:identifier]);
    assert([events.firstObject[@"value"] isEqual:@"test draft"]);
    assert([events.lastObject[@"id"] isEqual:next]);
    [events removeAllObjects];
}

static void checkFieldGeometry(NSColor *primary, NSString *kind, NSString *value) {
    NSDictionary *spec = @{@"kind":kind, @"id":@"fixture", @"text":@"Field",
                           @"value":value, @"extra":@"日本語"};
    NSView *row = FLWidget(spec, 600, NSColor.whiteColor, FLBloodOnSurface(), primary,
                           FLBloodSurface(), FLBloodContainer(), NO);
    window.contentView = row;
    [window makeFirstResponder:nil];
    NSTextField *field = row.subviews.lastObject;
    assert(NSHeight(field.frame) == 32 && [field.accessibilityLabel isEqual:@"Field"]);
    assert([field hitTest:NSMakePoint(NSMinX(field.frame) + 2, NSMinY(field.frame) + 2)] == field);
    if ([kind isEqual:@"password"]) assert([field.cell isKindOfClass:NSSecureTextFieldCell.class]);
    NSRect text = [field.cell drawingRectForBounds:field.bounds];
    assert(fabs(NSMidY(text) - NSMidY(field.bounds)) <= 0.5);
    assert(NSHeight(text) >= ceil(field.font.ascender - field.font.descender));
    assert([window makeFirstResponder:field]);
    NSTextView *editor = (NSTextView *)field.currentEditor;
    assert(editor && NSEqualRects([field convertRect:editor.visibleRect fromView:editor], text));
    if ([kind isEqual:@"search"]) {
        assert(NSMinX(text) > 13 && NSWidth(field.bounds) - NSMaxX(text) > 13);
    } else {
        assert(NSMinX(text) + editor.textContainer.lineFragmentPadding == 13);
    }
    editor.selectedRange = NSMakeRange(0, value.length);
    assert(editor.selectedRange.length == value.length);
    editor.selectedRange = NSMakeRange(0, 0);
    NSRect caret = [editor firstRectForCharacterRange:editor.selectedRange actualRange:NULL];
    caret = [field convertRect:[window convertRectFromScreen:caret] fromView:nil];
    assert(fabs(NSMidY(caret) - NSMidY(text)) <= 1);
    [window makeFirstResponder:nil];
    assert(NSEqualRects([field.cell drawingRectForBounds:field.bounds], text));
}

static void checkControls(void) {
    NSColor *ink = color(@"#FFFFFF"), *muted = color(@"#aaa79f"), *card = color(@"#141414");
    NSColor *red = color(@"#DC1F3A"), *wine = color(@"#5A2236"), *green = color(@"#4d9375");
    NSDictionary *spec = @{@"kind":@"segment", @"id":@"language", @"options":@[@"English",@"日本語"], @"value":@"English"};
    for (NSColor *primary in @[red, green]) {
        BOOL blood = [primary isEqual:red];
        checkFieldGeometry(primary, @"field", @"1");
        checkFieldGeometry(primary, @"field", @"Égj 日本語");
        checkFieldGeometry(primary, @"field", @"");
        checkFieldGeometry(primary, @"password", @"fixture");
        checkFieldGeometry(primary, @"search", @"検索");
        NSColor *accent = blood ? wine : color(@"#2e2e2c");
        NSView *row = FLWidget(spec, 144, ink, muted, primary, card, accent, NO);
        FLChoice *choice = row.subviews.lastObject;
        NSView *thumb = choice.subviews.firstObject;
        assert(CGColorEqualToColor(thumb.layer.backgroundColor, primary.CGColor));
        if (blood) {
            assert(CGColorEqualToColor(choice.layer.backgroundColor, color(@"#141414").CGColor));
            assert(CGColorEqualToColor(choice.layer.borderColor, color(@"#262626").CGColor));
            assert([FLBloodSurface() isEqual:color(@"#0A0A0A")]);
        }
        assert(NSMinX(thumb.frame) == 4 && NSHeight(thumb.frame) == 24);
        NSButton *first = choice.subviews[1], *second = choice.subviews[2];
        assert(NSMinX(second.frame) - NSMaxX(first.frame) == 4);
        [first performClick:nil];
        assert(!events.count);
        [second performClick:nil];
        assert(events.count == 1 && [events.lastObject[@"value"] isEqual:@"日本語"]);
        [events removeAllObjects];
        choice.enabled = NO;
        assert(!second.enabled);
        NSDictionary *range = @{@"kind":@"segment", @"id":@"dash/range", @"options":@[@"All",@"30d",@"7d"], @"value":@"30d"};
        NSView *group = FLWidget(range, 190, ink, muted, primary, card, accent, NO).subviews.lastObject;
        assert(CGColorEqualToColor(group.subviews.firstObject.layer.backgroundColor, primary.CGColor));
    }
    NSDictionary *model = @{@"kind":@"select", @"id":@"model", @"options":@[@"lmstudio::fixture"], @"value":@"lmstudio::fixture"};
    NSView *row = FLWidget(model, 400, ink, muted, red, card, wine, NO);
    FLSelect *select = row.subviews.lastObject;
    assert([select.accessibilityValue isEqual:@"LM Studio · fixture"]);
    assert([select.selectedValue isEqual:@"lmstudio::fixture"]);

    CGFloat savedSize = bodySize;
    bodySize = 16;
    NSString *longName = @"International documentation and publishing workspace 日本語";
    NSView *toggle = FLWidget(@{@"kind":@"toggle", @"text":longName, @"extra":@"disabled"},
                              200, ink, muted, red, card, wine, NO);
    NSButton *check = toggle.subviews.lastObject;
    assert(check.cell.wraps);
    assert(check.cell.lineBreakMode == NSLineBreakByWordWrapping);
    assert(NSWidth(check.frame) == 200);
    assert(NSHeight(check.frame) > 30);
    assert(NSHeight(toggle.frame) >= NSMaxY(check.frame));
    assert(!check.enabled);
    assert([check.accessibilityLabel isEqual:longName]);
    NSView *shortToggle = FLWidget(@{@"kind":@"toggle", @"text":@"Enabled"},
                                   200, ink, muted, red, card, wine, NO);
    assert(NSHeight(shortToggle.frame) == 30);
    NSView *output = FLWidget(@{@"kind":@"segment", @"id":@"preset/output/test", @"text":@"Output",
        @"value":@"Default", @"options":@[@"Default", @"Direct paste", @"Show popup"]},
        600, ink, muted, red, card, wine, NO);
    assert(fabs(NSMidY(output.subviews.firstObject.frame) - NSMidY(output.subviews.lastObject.frame)) <= 0.5);
    for (NSString *name in @[@"Correction", longName]) {
        NSView *entry = FLWidget(@{@"kind":@"row", @"id":@"dash/entry/1", @"text":name,
            @"value":@"Sample", @"extra":@"2026-12-30T12:00:00Z", @"options":@[@"model", @"USD 0.001234", @"Delete", @"1"]},
            236, ink, muted, red, card, wine, NO);
        NSTextField *preset = nil;
        for (NSView *child in entry.subviews.firstObject.subviews) {
            if (![child isKindOfClass:NSTextField.class]) continue;
            NSTextField *label = (NSTextField *)child;
            assert(NSHeight(label.frame) >= label.intrinsicContentSize.height);
            if ([label.stringValue isEqual:name]) preset = label;
        }
        assert(preset);
        if ([name isEqual:longName]) assert([preset.toolTip isEqual:name]);
        else assert(!preset.toolTip);
    }
    bodySize = savedSize;
}

@interface FLWheelSink : NSView
@property NSInteger count;
@end

@implementation FLWheelSink
- (void)scrollWheel:(NSEvent *)event { self.count++; }
@end

static void checkHistoryScroll(void) {
    NSColor *ink = NSColor.whiteColor;
    FLWheelSink *preview = [FLWheelSink new];
    NSView *row = FLWidget(@{@"kind":@"history-body", @"text":@"Original", @"value":@"Draft"},
                           320, ink, ink, ink, NSColor.blackColor, ink, NO);
    [preview addSubview:row];
    NSTextView *text = [(NSScrollView *)row.subviews.firstObject documentView];
    assert(text.selectable && !text.editable);
    for (NSNumber *delta in @[@(-20), @20]) {
        CGEventRef wheel = CGEventCreateScrollWheelEvent(NULL, kCGScrollEventUnitPixel, 1, delta.intValue);
        [text scrollWheel:[NSEvent eventWithCGEvent:wheel]];
        CFRelease(wheel);
    }
    assert(preview.count == 2);
}

static void checkPicker(void) {
    NSDictionary *spec = @{@"kind":@"select", @"id":@"model", @"text":@"Model",
        @"options":@[@"ollama::alpha", @"openrouter::openai/beta", @"openai::beta", @"openai::gamma",
                     @"lmstudio::text-embedding-nomic-embed-text-v1.5",
                     @"lmstudio::text-embedding-nomic-embed-text-v1.6"], @"value":@"ollama::alpha"};
    NSView *row = FLWidget(spec, 400, NSColor.whiteColor, FLBloodOnSurface(), color(@"#DC1F3A"),
                           FLBloodSurface(), FLBloodContainer(), NO);
    window.contentView = row;
    FLSelect *picker = row.subviews.lastObject;
    picker.frame = NSMakeRect(160, 0, 250, 32);
    assert([picker accessibilityPerformShowMenu]);
    NSWindow *panel = window.childWindows.firstObject;
    assert([FLSelect isPickerPanel:panel] && !panel.visible);
    NSRect anchor = [window convertRectToScreen:[picker convertRect:picker.bounds toView:nil]];
    assert(NSWidth(panel.frame) > NSWidth(anchor));
    NSTextField *field = panel.contentView.subviews.lastObject;
    NSRect input = [panel convertRectToScreen:field.frame];
    assert(fabs(NSMinX(input) - NSMinX(anchor) - 11) < 1);
    assert(fabs(NSMidY(input) - NSMidY(anchor)) <= 1);
    assert(NSWidth(input) == NSWidth(anchor) - 45);
    assert([picker.toolTip isEqual:picker.accessibilityValue]);
    NSTextView *editor = (NSTextView *)panel.firstResponder;
    assert([editor isKindOfClass:NSTextView.class]);
    assert([editor.string isEqual:@"Ollama · alpha"]);
    [editor insertText:@"missing" replacementRange:editor.selectedRange];
    assert([editor.string isEqual:@"missing"]);
    [editor doCommandBySelector:@selector(insertNewline:)];
    assert(picker.isAccessibilityExpanded && !events.count);
    [editor doCommandBySelector:@selector(cancelOperation:)];
    assert(!picker.isAccessibilityExpanded && [picker.selectedValue isEqual:@"ollama::alpha"]);

    [picker accessibilityPerformShowMenu];
    editor = (NSTextView *)window.childWindows.firstObject.firstResponder;
    [editor selectAll:nil];
    [editor insertText:@"Ollama · alpha-plus" replacementRange:editor.selectedRange];
    assert([editor.string isEqual:@"Ollama · alpha-plus"]);
    [editor selectAll:nil];
    [editor insertText:@"openai" replacementRange:editor.selectedRange];
    [editor doCommandBySelector:@selector(moveDown:)];
    assert([picker.selectedValue isEqual:@"ollama::alpha"]);
    [editor doCommandBySelector:@selector(insertNewline:)];
    assert(!picker.isAccessibilityExpanded && [picker.selectedValue isEqual:@"openai::gamma"]);
    assert(events.count == 1 && [events.firstObject[@"value"] isEqual:@"openai::gamma"]);
    assert([picker.toolTip isEqual:@"OpenAI · gamma"]);
    NSRect screen = window.screen.visibleFrame;
    NSPoint origin = window.frame.origin;
    [window setFrameOrigin:NSMakePoint(NSMaxX(screen) - NSWidth(window.frame), NSMidY(screen))];
    assert([picker accessibilityPerformShowMenu]);
    panel = window.childWindows.firstObject;
    anchor = [window convertRectToScreen:[picker convertRect:picker.bounds toView:nil]];
    input = [panel convertRectToScreen:panel.contentView.subviews.lastObject.frame];
    assert(NSMaxX(panel.frame) <= NSMaxX(screen) && NSMinX(panel.frame) < NSMinX(anchor));
    assert(fabs(NSMinX(input) - NSMinX(anchor) - 11) < 1);
    [NSNotificationCenter.defaultCenter postNotificationName:NSWindowWillStartLiveResizeNotification object:window];
    assert(!picker.isAccessibilityExpanded);
    [window setFrameOrigin:origin];
    [events removeAllObjects];
}

static void checkLongTrayModel(void) {
    NSString *model = @"lmstudio::text-embedding-nomic-embed-text-v1.5";
    NSString *label = @"LM Studio · text-embedding-nomic-embed-text-v1.5";
    for (NSString *language in @[@"en", @"ja"]) {
        BOOL ja = [language isEqual:@"ja"];
        FLTrayController *tray = [[FLTrayController alloc] initWithStatusItem:NO];
        [tray update:@{@"language":language, @"dark":@(!ja), @"profile":@"Personal",
                       @"models":@[model], @"model":model}];
        NSButton *overview = nil, *profile = nil;
        NSArray *actions = @[@"updates", @"settings", @"quit"];
        NSUInteger headerCount = 0;
        FLSelect *picker = nil;
        for (NSView *item in tray.panel.contentView.subviews) {
            if ([item.identifier isEqual:@"overview"]) overview = (NSButton *)item;
            else if ([item isKindOfClass:NSButton.class] && NSMinY(item.frame) == 15) {
                assert(headerCount < actions.count && [item.identifier isEqual:actions[headerCount]]);
                assert(NSMaxX(item.frame) == NSWidth(tray.panel.contentView.bounds) - 13 - (2 - headerCount) * 36);
                assert(item.accessibilityLabel.length);
                headerCount++;
            }
            if ([item.identifier isEqual:@"switch"]) profile = (NSButton *)item;
            if ([item.identifier isEqual:@"model"]) picker = (FLSelect *)item;
        }
        assert(headerCount == actions.count);
        assert(overview.imageHugsTitle && [overview.title isEqual:(ja ? @"概要" : @"Overview")]);
        assert(profile.imageHugsTitle && [profile.accessibilityLabel containsString:@"Personal"]);
        assert(!tray.panel.visible && [picker.accessibilityValue isEqual:label]);
        assert([picker accessibilityPerformShowMenu]);
        NSWindow *child = tray.panel.childWindows.firstObject;
        assert(!child.visible && [FLSelect isPickerPanel:child]);
        NSTextView *editor = (NSTextView *)child.firstResponder;
        assert([editor.string isEqual:label] && editor.horizontallyResizable);
        assert(!editor.textContainer.widthTracksTextView);
        [editor.layoutManager ensureLayoutForTextContainer:editor.textContainer];
        NSRect used = [editor.layoutManager usedRectForTextContainer:editor.textContainer];
        assert(NSWidth(used) > NSWidth(picker.frame) && NSHeight(used) < NSHeight(picker.frame));
        [editor insertText:@"embedding" replacementRange:editor.selectedRange];
        assert([editor.string isEqual:@"embedding"]);
        [editor doCommandBySelector:@selector(cancelOperation:)];
        assert(!picker.isAccessibilityExpanded && [picker.selectedValue isEqual:model]);
        assert(!events.count && !tray.panel.visible);
    }
}

static void checkPresetInput(void) {
    FLPopupController *popup = [FLPopupController new];
    popup.offscreen = YES;
    [popup update:@{@"kind":@"ask", @"language":@"en"}];
    assert([popup.inputPanel.title isEqual:@"Enter text"] && !popup.send.enabled);
    [popup.question insertText:@"Test input" replacementRange:NSMakeRange(0, 0)];
    assert(popup.send.enabled && !events.count);
    [popup.question doCommandBySelector:@selector(insertNewline:)];
    assert(!popup.inputPanel && events.count == 1 && [events.firstObject[@"id"] isEqual:@"submit"]);
    assert([events.firstObject[@"value"] isEqual:@"Test input"]);
    [events removeAllObjects];
    [popup update:@{@"kind":@"ask", @"language":@"ja"}];
    assert([popup.inputPanel.title isEqual:@"テキストを入力"]);
    [popup.question doCommandBySelector:@selector(cancelOperation:)];
    assert(!popup.inputPanel && events.count == 1 && [events.firstObject[@"id"] isEqual:@"dismiss"]);
    [events removeAllObjects];
}

static void checkTraySuggestions(void) {
    FLTrayController *tray = [[FLTrayController alloc] initWithStatusItem:NO];
    [tray update:@{@"language":@"en", @"models":@[@"openai::general"], @"model":@"openai::general",
                   @"inlineModels":@[@"Apple Intelligence", @"ollama::small"],
                   @"inlineModel":@"Apple Intelligence", @"inlineEnabled":@YES}];
    NSView *view = tray.panel.contentView;
    NSSwitch *toggle = nil;
    FLSelect *picker = nil;
    for (NSView *item in view.subviews) {
        if ([item.identifier isEqual:@"preset/inline/enabled"]) toggle = (NSSwitch *)item;
        if ([item.identifier isEqual:@"preset/inline/model"]) picker = (FLSelect *)item;
    }
    assert(toggle && toggle.state == NSControlStateValueOn);
    toggle.state = NSControlStateValueOff;
    [toggle sendAction:toggle.action to:toggle.target];
    assert(events.count == 1 && [events.firstObject[@"id"] isEqual:@"preset/inline/enabled"]);
    assert([events.firstObject[@"value"] isEqual:@"0"]);
    [events removeAllObjects];
    assert([picker.selectedValue isEqual:@"Apple Intelligence"] && [picker accessibilityPerformShowMenu]);
    NSTextView *editor = (NSTextView *)tray.panel.childWindows.firstObject.firstResponder;
    [editor selectAll:nil];
    [editor insertText:@"small" replacementRange:editor.selectedRange];
    [editor doCommandBySelector:@selector(insertNewline:)];
    assert(events.count == 1 && [events.firstObject[@"id"] isEqual:@"preset/inline/model"]);
    assert([events.firstObject[@"value"] isEqual:@"ollama::small"]);
    [tray fitContent:view toHeight:480];
    assert(NSHeight(tray.panel.frame) == 480 && NSHeight(view.frame) == 588);
    assert(view.enclosingScrollView && tray.trayContent == view);
    [view scrollPoint:NSMakePoint(0, 108)];
    assert(NSMaxY(view.visibleRect) == 588);
    [tray fitContent:view toHeight:900];
    assert(tray.panel.contentView == view && NSHeight(tray.panel.frame) == 588);
    assert(!tray.panel.visible);
    [events removeAllObjects];
}

static int runFixtureWorker(void) {
    NSData *input = [NSFileHandle.fileHandleWithStandardInput readDataToEndOfFile];
    NSFileHandle *output = NSFileHandle.fileHandleWithStandardOutput;
    [output writeData:input];
    [output closeFile];
    return [input isEqual:bytes(@"partial")] ? 1 : 0;
}

static void checkWorkerReplies(void) {
    // A response larger than the pipe must drain before the worker can exit.
    NSString *large = [@"" stringByPaddingToLength:256*1024 withString:@"文" startingAtIndex:0];
    worker(@"done/chat", large);
    NSDictionary *event = decode(command(@"next", @"", @""));
    assert([event[@"id"] isEqual:@"done/chat"] && [event[@"value"] isEqual:large]);

    worker(@"done/chat", @"partial");
    event = decode(command(@"next", @"", @""));
    assert([event[@"id"] isEqual:@"done/chat"] && [event[@"value"] isEqual:@""]);

    worker(@"done/chat", large);
    command(@"cancel", @"", @"");
    worker(@"done/chat", @"current");
    event = decode(command(@"next", @"", @""));
    assert([event[@"value"] isEqual:@"current"]);
    assert(!activeWorker && !events.count);
}

// Keep the executable background-only. Record dashboard requests without
// forwarding them to Launch Services or ordering a window onto the screen.
@interface FLTestApplication : NSApplication
@property NSApplicationActivationPolicy requestedPolicy;
@property NSUInteger policyChanges;
@property NSUInteger activations;
@end

@implementation FLTestApplication
- (BOOL)setActivationPolicy:(NSApplicationActivationPolicy)policy {
    self.requestedPolicy = policy;
    self.policyChanges++;
    return YES;
}
- (void)activateIgnoringOtherApps:(BOOL)flag { self.activations++; }
@end

@interface FLTestWindow : NSWindow
@property NSUInteger shows;
@end

@implementation FLTestWindow
- (void)makeKeyAndOrderFront:(id)sender { self.shows++; }
@end

static void checkDashboardDock(FLTestApplication *app) {
    delegate = [FLApp new];
    for (NSUInteger cycle = 1; cycle <= 3; cycle++) {
        // A closed window cannot close again until ordered in. Use a fresh
        // hidden window for each real AppKit close notification.
        FLTestWindow *dashboard = [[FLTestWindow alloc] initWithContentRect:NSMakeRect(0,0,420,300)
            styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
        window = dashboard;
        window.delegate = delegate;
        window.releasedWhenClosed = NO;
        if (cycle == 3) {
            BOOL handled = [delegate applicationShouldHandleReopen:app hasVisibleWindows:NO];
            assert(handled);
        } else {
            command(@"show", @"", @"");
        }
        assert(app.policyChanges == 2 * cycle - 1 && app.requestedPolicy == NSApplicationActivationPolicyRegular);
        assert(dashboard.shows == 1 && app.activations == cycle);
        assert(!window.visible && app.activationPolicy != NSApplicationActivationPolicyRegular);

        if (cycle == 1) [window performClose:nil];
        else [window close];
        assert(app.policyChanges == 2 * cycle && app.requestedPolicy == NSApplicationActivationPolicyAccessory);
        assert(!window.visible && !events.count);
    }
    [delegate quit:nil];
    assert(events.count == 1 && [events.firstObject[@"id"] isEqual:@"quit"]);
}

static void checkRedrawFocus(void) {
    NSDictionary *field = @{@"kind":@"field", @"id":@"host", @"text":@"Host", @"value":@"example"};
    NSMutableDictionary *page = [@{@"page":@"settings", @"route":@"settings/general", @"title":@"Settings",
        @"background":@"#FFFFFF", @"primary":@"#2463EB", @"accent":@"#DBE4FF", @"rail":@[],
        @"widgets":@[field, @{@"kind":@"toggle", @"id":@"enabled", @"text":@"Enabled", @"value":@"1"},
            @{@"kind":@"select", @"id":@"model", @"text":@"Model", @"value":@"a", @"options":@[@"a",@"b"]},
            @{@"kind":@"editor", @"id":@"prompt", @"text":@"Prompt", @"value":@"example"}]} mutableCopy];
    NSView *(^control)(NSString *) = ^NSView *(NSString *key) {
        for (NSView *row in scroll.documentView.subviews) {
            if (![row.identifier isEqual:key]) continue;
            NSView *view = row.subviews.lastObject;
            return [view isKindOfClass:NSScrollView.class] ? [(NSScrollView *)view documentView] : view;
        }
        return nil;
    };
    render(page.copy);
    for (NSString *key in @[@"host", @"enabled", @"model", @"prompt"]) {
        NSView *before = control(key);
        assert(before && [window makeFirstResponder:before]);
        BOOL text = [window.firstResponder isKindOfClass:NSTextView.class];
        if (text) [(NSTextView *)window.firstResponder setSelectedRange:NSMakeRange(2, 3)];
        render(page.copy);
        NSView *after = control(key);
        assert(after && before != after);
        NSResponder *expected = [after isKindOfClass:NSTextField.class] ? [(NSTextField *)after currentEditor] : after;
        assert(expected && window.firstResponder == expected);
        if (text) assert(NSEqualRanges([(NSTextView *)expected selectedRange], NSMakeRange(2, 3)));
    }
    assert([window makeFirstResponder:control(@"host")]);
    [(NSTextView *)window.firstResponder setSelectedRange:NSMakeRange(2, 3)];
    NSMutableDictionary *shorter = field.mutableCopy;
    shorter[@"value"] = @"x";
    page[@"widgets"] = @[shorter, page[@"widgets"][1], page[@"widgets"][3]];
    render(page.copy);
    NSTextView *editor = (NSTextView *)[(NSTextField *)control(@"host") currentEditor];
    assert([editor.string isEqual:@"x"] && NSEqualRanges(editor.selectedRange, NSMakeRange(1, 0)));
    assert([window makeFirstResponder:control(@"prompt")]);
    page[@"route"] = @"settings/other";
    render(page.copy);
    assert(window.firstResponder != control(@"prompt"));
    assert([window makeFirstResponder:control(@"enabled")]);
    page[@"locked"] = @YES;
    render(page.copy);
    assert(window.firstResponder != control(@"enabled"));
    assert(!window.visible && !events.count);
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc == 2 && !strcmp(argv[1], "--worker")) return runFixtureWorker();
        checkAutomaticKeychain();
        FLTestApplication *app = [FLTestApplication sharedApplication];
        assert([NSApp isKindOfClass:FLTestApplication.class]);
        assert(app.activationPolicy != NSApplicationActivationPolicyRegular);
        // FLSelect creates its own private panel. Keep its real field editor
        // and child-window relationship without making it key.
        BOOL installed = class_addMethod(NSClassFromString(@"FLSelectPanel"), @selector(makeKeyAndOrderFront:),
            imp_implementationWithBlock(^(NSPanel *panel, id sender) { (void)panel; (void)sender; }), "v@:@");
        assert(installed);
        events = [NSMutableArray array];
        window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,420,300)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        checkAccessPrompt();
        checkControls();
        checkPicker();
        checkLongTrayModel();
        checkTraySuggestions();
        checkPresetInput();
        checkHistoryScroll();
        checkRedrawFocus();
        checkEdit(@"editor", @"preset/set/preset/correction/prompt", @"key/correction");
        checkEdit(@"password", @"connect/api", @"switch");
        checkEdit(@"password", @"connect/secret", @"page");
        checkEdit(@"field", @"connect/host", @"connect/provider");
        checkWorkerReplies();
        checkDashboardDock(app);
        assert(app.activationPolicy != NSApplicationActivationPolicyRegular);
    }
    return 0;
}
