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

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        events = [NSMutableArray array];
        window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,420,300)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        checkEdit(@"editor", @"preset/set/preset/correction/prompt", @"key/correction");
        checkEdit(@"password", @"connect/api", @"switch");
        checkEdit(@"password", @"connect/secret", @"page");
        checkEdit(@"field", @"connect/host", @"connect/provider");
    }
    return 0;
}
