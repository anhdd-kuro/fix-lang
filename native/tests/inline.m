#import "../FLInline.m"
#import "../FLInlineInference.m"
#include <assert.h>

void FLQueueEdit(NSString *identifier, NSString *value) {
    (void)identifier; (void)value;
    assert(false);
}

@interface Draft : FLInlineTarget
@property NSString *inserted;
@property BOOL stale;
@property CGFloat width;
@property BOOL timeout;
@property NSInteger writes, checks, delay;
@end

@implementation Draft
- (NSRect)caret { return NSMakeRect(0, 0, 0, 16); }
- (NSRect)bounds { return NSMakeRect(0, 0, _width + 4, 20); }
- (BOOL)matchesCurrentFocus { return !_stale; }
- (FLInsertResult)insertText:(NSString *)text {
    if (_stale) return FLInsertRejected;
    _writes++;
    _inserted = text;
    return _timeout ? FLInsertUncertain : FLInsertSuccess;
}
- (FLInlineTarget *)afterInserting:(NSString *)text {
    if (++_checks <= _delay) return nil;
    return [_inserted isEqual:text] ? self : nil;
}
@end

@interface Preview : FLInline
@end
@implementation Preview
- (void)show:(NSString *)text { self.suggestion = text; }
@end

@interface PanelFixture : NSObject
@property NSView *contentView;
@property BOOL isVisible, isOnActiveSpace;
@end
@implementation PanelFixture
- (void)setFrame:(NSRect)frame display:(BOOL)display { (void)frame; (void)display; }
- (void)orderFrontRegardless {}
- (void)orderOut:(id)sender { (void)sender; }
@end

@interface ClippedPreview : FLInline
@end
@implementation ClippedPreview
- (BOOL)watchKeys { return YES; }
@end

static void clipping(void) {
    ClippedPreview *preview = [ClippedPreview new];
    preview.panel = (NSPanel *)[PanelFixture new];
    Draft *draft = [Draft new];
    for (NSString *word in @[@" hello", @" cafe\u0301", @" 👩‍💻"]) {
        NSTextField *label = [NSTextField labelWithString:[word stringByAppendingString:@" ex"]];
        label.font = [NSFont systemFontOfSize:16 * 0.76];
        draft.width = label.intrinsicContentSize.width;
        preview.target = draft;
        [preview show:[word stringByAppendingString:@" example"]];
        assert([preview.suggestion isEqual:word]);
        assert([preview handleKey:Whole] && [draft.inserted isEqual:word]);
    }
    NSString *sentence = @"日本語の文章";
    NSString *first = nextWord(sentence);
    assert(first.length && first.length < sentence.length);
    NSTextField *label = [NSTextField labelWithString:first];
    label.font = [NSFont systemFontOfSize:16 * 0.76];
    draft.width = ceil(label.intrinsicContentSize.width);
    preview.target = draft;
    [preview show:sentence];
    assert([preview.suggestion isEqual:first]);
    assert([preview handleKey:Whole] && [draft.inserted isEqual:first]);
    for (NSString *hidden in @[@" \u200d", @" a\u200db", @" a\u200b", @" \n"]) {
        preview.target = draft;
        [preview show:hidden];
        assert(!preview.suggestion);
    }
    draft.width = 20;
    preview.target = draft;
    [preview show:@" exceptionally"];
    assert(!preview.suggestion && ![preview handleKey:Word]);
}

static void notifications(void) {
    Preview *preview = [Preview new];
    preview.target = [Draft new];
    preview.token = @"pending";
    preview.suggestion = @" current";
    [preview changed:(AXUIElementRef)CFSTR("other") notification:kAXSelectedTextChangedNotification];
    assert(preview.token && preview.suggestion);
    [preview changed:(AXUIElementRef)CFSTR("other") notification:kAXValueChangedNotification];
    assert(preview.token && preview.suggestion);
    [preview changed:NULL notification:kAXFocusedWindowChangedNotification];
    assert(!preview.token && !preview.suggestion);
}

static void keys(void) {
    PanelFixture *panel = [PanelFixture new];
    panel.isVisible = YES;
    Preview *hidden = [Preview new];
    hidden.panel = (NSPanel *)panel;
    hidden.target = [Draft new];
    hidden.suggestion = @" hidden";
    CGEventRef tab = CGEventCreateKeyboardEvent(NULL, kVK_Tab, true);
    CGEventSetFlags(tab, 0);
    assert(keyEvent(NULL, kCGEventKeyDown, tab, (__bridge void *)hidden) == tab);
    CFRelease(tab);
    assert(actionForKey(kVK_Tab, 0) == Word);
    assert(actionForKey(kVK_Tab, kCGEventFlagMaskControl) == Whole);
    assert(actionForKey(kVK_Tab, kCGEventFlagMaskShift) == Pass);
    assert(actionForKey(kVK_Tab, kCGEventFlagMaskAlternate) == Pass);
    assert(actionForKey(kVK_Escape, 0) == Dismiss);
    assert(actionForKey(kVK_Escape, kCGEventFlagMaskControl) == Pass);
    assert(actionForKey(kVK_ANSI_A, 0) == Pass);
    assert(!recentEdit(1, 10) && !recentEdit(0.1, 0.01) && recentEdit(0.05, 1));
    assert([nextWord(@" chào, bạn") isEqual:@" chào,"]);
    assert([nextWord(@" cafe\u0301 tomorrow") isEqual:@" cafe\u0301"]);
    assert([nextWord(@" 👩‍💻") isEqual:@" 👩‍💻"]);
    Preview *preview = [Preview new];
    Draft *draft = [Draft new];
    preview.target = draft;
    preview.token = @"current";
    [preview command:@"inline-show" token:@"previous" value:@" old"];
    assert(!preview.suggestion && ![preview handleKey:Word]);
    preview.target = draft;
    preview.suggestion = @" gửi lại ngày mai";
    assert([preview handleKey:Word] && [draft.inserted isEqual:@" gửi"]);
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    assert([preview.suggestion isEqual:@" lại ngày mai"]);
    assert([preview handleKey:Whole] && [draft.inserted isEqual:@" lại ngày mai"]);
    assert(!preview.suggestion && !preview.target);
    preview.target = draft;
    preview.suggestion = @" ignored";
    assert([preview handleKey:Dismiss] && ![preview handleKey:Dismiss]);
    preview.target = draft;
    preview.suggestion = @" ignored";
    draft.stale = YES;
    assert(![preview handleKey:Whole] && [draft.inserted isEqual:@" lại ngày mai"]);
    assert(!preview.suggestion);
    draft.stale = NO;
    draft.timeout = YES;
    preview.target = draft;
    preview.suggestion = @" one two";
    assert([preview handleKey:Word] && !preview.token && draft.writes == 3);
    draft.timeout = NO;
    draft.delay = draft.checks + 1;
    preview.target = draft;
    preview.suggestion = @" one two";
    assert([preview handleKey:Word]);
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.15]];
    assert([preview.suggestion isEqual:@" two"] && draft.writes == 4);
    preview.suggestion = @" two three";
    assert([preview handleKey:Word]);
    [preview reset];
    NSInteger checks = draft.checks;
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.15]];
    assert(!preview.suggestion && draft.checks == checks && draft.writes == 5);
}

static NSDictionary *spec(NSString *url) {
    return @{@"url":url, @"headers":@[@"Content-Type: application/json"],
        @"body":@"{\"model\":\"fixture\",\"messages\":[{\"role\":\"user\",\"content\":\"Text before the caret:\\nSynthetic draft\"}]}"};
}

static void transport(NSString *port) {
    for (NSString *url in @[@"http://example.org:1234/api/chat", @"https://openrouter.ai.example.com/api/v1/chat/completions",
             @"http://127.0.0.1:1234/other", @"http://127.0.0.1:1234/api/chat?url=remote"]) {
        assert(!inlineRequest(spec(url)));
    }
    NSURLRequest *ollama = inlineRequest(spec(@"http://127.0.0.1:11434/api/chat"));
    NSDictionary *body = [NSJSONSerialization JSONObjectWithData:ollama.HTTPBody options:0 error:nil];
    assert([body[@"options"][@"num_predict"] isEqual:@96]);
    assert([body[@"format"][@"required"] isEqual:@[@"suggestion"]]);
    assert([body[@"think"] isEqual:@NO]);
    NSURLRequest *cloud = inlineRequest(spec(@"https://openrouter.ai/api/v1/chat/completions"));
    body = [NSJSONSerialization JSONObjectWithData:cloud.HTTPBody options:0 error:nil];
    assert([body[@"max_tokens"] isEqual:@96]);
    FLInlineInference *inference = [FLInlineInference new];
    __block BOOL refused = NO;
    NSURLSession *session = NSURLSession.sharedSession;
    NSURLSessionTask *task = [session dataTaskWithRequest:ollama];
    NSHTTPURLResponse *redirect = [[NSHTTPURLResponse alloc] initWithURL:ollama.URL statusCode:307
        HTTPVersion:@"HTTP/1.1" headerFields:@{}];
    [inference URLSession:session task:task willPerformHTTPRedirection:redirect newRequest:cloud
        completionHandler:^(NSURLRequest *next) { refused = !next; }];
    [task cancel];
    assert(refused);
    if (!port) return;
    NSString *url = [NSString stringWithFormat:@"http://127.0.0.1:%@/v1/chat/completions", port];
    NSData *data = [NSJSONSerialization dataWithJSONObject:spec(url) options:0 error:nil];
    NSString *payload = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    __block NSString *result;
    assert([inference start:@"inline-request" payload:payload reply:^(NSString *text) { result = text; }]);
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:8];
    while (!result && end.timeIntervalSinceNow > 0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    assert([result containsString:@"suggestion"]);
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        clipping();
        notifications();
        keys();
        transport(argc > 1 ? [NSString stringWithUTF8String:argv[1]] : nil);
    }
    return 0;
}
