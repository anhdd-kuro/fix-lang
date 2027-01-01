// Exercise AppKit delegate ordering offscreen with disposable text, no Keychain or hotkeys.
#import "../mac.m"
#import "../widgets.m"
#include <assert.h>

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

static void checkControls(void) {
    NSColor *ink = color(@"#FFFFFF"), *muted = color(@"#aaa79f"), *card = color(@"#141414");
    NSColor *red = color(@"#DC1F3A"), *wine = color(@"#5A2236"), *green = color(@"#4d9375");
    NSDictionary *spec = @{@"kind":@"segment", @"id":@"language", @"options":@[@"English",@"日本語"], @"value":@"English"};
    for (NSColor *primary in @[red, green]) {
        BOOL blood = [primary isEqual:red];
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
        @"options":@[@"ollama::alpha", @"openai::beta", @"openai::gamma"], @"value":@"ollama::alpha"};
    NSView *row = FLWidget(spec, 400, NSColor.whiteColor, FLBloodOnSurface(), color(@"#DC1F3A"),
                           FLBloodSurface(), FLBloodContainer(), NO);
    window.contentView = row;
    [window setFrameOrigin:NSMakePoint(-20000, 500)];
    [window orderFront:nil];
    FLSelect *picker = row.subviews.lastObject;
    assert([picker accessibilityPerformShowMenu]);
    NSWindow *panel = window.childWindows.firstObject;
    assert([FLSelect isPickerPanel:panel]);
    assert(NSWidth(panel.frame) == NSWidth(picker.frame));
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
    [events removeAllObjects];
    [window orderOut:nil];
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

static void checkDashboardDock(void) {
    delegate = [FLApp new];
    window.delegate = delegate;
    window.releasedWhenClosed = NO;
    window.styleMask |= NSWindowStyleMaskClosable;
    window.alphaValue = 0;
    command(@"show", @"", @"");
    assert(window.visible && NSApp.activationPolicy == NSApplicationActivationPolicyRegular);

    [window performClose:nil];
    assert(!window.visible && NSApp.activationPolicy == NSApplicationActivationPolicyAccessory);
    assert(!events.count);
    command(@"show", @"", @"");
    assert(window.visible && NSApp.activationPolicy == NSApplicationActivationPolicyRegular);

    [window close];
    [delegate applicationShouldHandleReopen:NSApp hasVisibleWindows:NO];
    assert(window.visible && NSApp.activationPolicy == NSApplicationActivationPolicyRegular);
    [window close];
    [delegate quit:nil];
    assert(events.count == 1 && [events.firstObject[@"id"] isEqual:@"quit"]);
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc == 2 && !strcmp(argv[1], "--worker")) return runFixtureWorker();
        [NSApplication sharedApplication];
        events = [NSMutableArray array];
        window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,420,300)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        checkControls();
        checkPicker();
        checkHistoryScroll();
        checkEdit(@"editor", @"preset/set/preset/correction/prompt", @"key/correction");
        checkEdit(@"password", @"connect/api", @"switch");
        checkEdit(@"password", @"connect/secret", @"page");
        checkEdit(@"field", @"connect/host", @"connect/provider");
        checkWorkerReplies();
        checkDashboardDock();
    }
    return 0;
}
