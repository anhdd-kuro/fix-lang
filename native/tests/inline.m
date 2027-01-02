#import "../FLInlineContext.h"
#include <assert.h>

static void (^pending)(NSDictionary *);
static NSString *recorded, *queued;
static NSInteger clears, diagnostics;

@interface SyntheticContext : FLInlineContext
@end
@implementation SyntheticContext
+ (void)collectForApp:(NSRunningApplication *)app field:(AXUIElementRef)field options:(NSDictionary *)options
           completion:(void (^)(NSDictionary<NSString *, NSString *> *))completion {
    assert(field && [options[@"apps"] containsObject:app.bundleIdentifier]);
    pending = completion;
}
+ (void)recordAccepted:(NSString *)text bundle:(NSString *)bundle {
    assert([bundle isEqual:@"app.fixture"]);
    recorded = text;
}
+ (void)clear { clears++; recorded = nil; }
@end

#import "../FLInlineTarget.h"
static NSRange fixtureTail;
static NSInteger captures;
@interface SyntheticTarget : FLInlineTarget
- (instancetype)afterInserting:(NSString *)text;
@end
@implementation SyntheticTarget
- (instancetype)afterInserting:(NSString *)text { (void)text; return nil; }
+ (BOOL)isFocusedField:(AXUIElementRef)field forApp:(NSRunningApplication *)app {
    return field && app;
}
+ (BOOL)readTailRange:(NSRange *)range field:(AXUIElementRef)field forApp:(NSRunningApplication *)app {
    *range = fixtureTail;
    return field && app && fixtureTail.location != NSNotFound;
}
+ (instancetype)captureForApp:(NSRunningApplication *)app field:(AXUIElementRef)source midline:(BOOL)midline {
    (void)app; (void)source; (void)midline;
    captures++;
    return nil;
}
@end

#define CGEventSourceSecondsSinceLastEventType(state, type) 0.01
#define FLInlineTarget SyntheticTarget
#define FLInlineContext SyntheticContext
#import "../FLInline.m"
#undef FLInlineContext
#undef FLInlineTarget
#undef CGEventSourceSecondsSinceLastEventType
#import "../FLInlineInference.m"

void FLQueueEdit(NSString *identifier, NSString *value) {
    if ([identifier isEqual:@"inline-log"]) { diagnostics++; return; }
    assert([identifier isEqual:@"inline-type"] && !queued);
    queued = value;
}

@interface Draft : SyntheticTarget
@property NSString *inserted, *tail;
@property BOOL stale;
@property CGFloat width;
@property BOOL timeout;
@property NSInteger writes, checks, delay;
@end

@implementation Draft
- (NSString *)suffix { return self.tail ?: @""; }
- (NSRect)caret { return NSMakeRect(0, 0, 0, 16); }
- (NSRect)bounds { return NSMakeRect(0, 0, _width + 4, 20); }
- (BOOL)matchesCurrentFocus { return !_stale; }
- (FLInsertResult)insertText:(NSString *)text chromium:(BOOL)chromium {
    (void)chromium;
    if (_stale) return FLInsertRejected;
    _writes++;
    _inserted = text;
    return _timeout ? FLInsertUncertain : FLInsertSuccess;
}
- (instancetype)afterInserting:(NSString *)text {
    if (++_checks <= _delay) return nil;
    return [_inserted isEqual:text] ? self : nil;
}
@end

@interface Preview : FLInline
@end
@implementation Preview
- (void)configure:(NSArray *)apps { [self reset]; self.apps = apps; }
- (NSString *)bundleIdentifier { return @"app.fixture"; }
- (void)show:(NSString *)text { self.suggestion = text; }
@end

@interface PanelFixture : NSObject
@property NSView *contentView;
@property NSRect frame;
@property BOOL isVisible, isOnActiveSpace;
@end
@implementation PanelFixture
- (void)setFrame:(NSRect)frame display:(BOOL)display { self.frame = frame; (void)display; }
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
    draft.width = 300;
    draft.tail = @" world";
    preview.target = draft;
    [preview show:@" hello again"];
    assert(NSMaxY(preview.panel.frame) < NSMinY(draft.caret));
    assert([preview handleKey:Word] && [draft.inserted isEqual:@" hello"]);
    [preview reset];
    draft.width = 20;
    preview.target = draft;
    [preview show:@" exceptionally"];
    assert(!preview.suggestion && ![preview handleKey:Word]);
}

static void contextCommands(void) {
    Preview *preview = [Preview new];
    preview.app = (NSRunningApplication *)preview;
    NSString *config = @"{\"apps\":[\"app.fixture\"],\"midline\":true,\"personalize\":true,\"ocr\":\"true\"}";
    [preview command:@"inline-config" token:@" Blocked " value:config];
    assert([preview.blockedNames containsObject:@"blocked"] && clears == 1);
    assert([preview.options[@"midline"] boolValue] && ![preview.options[@"ocr"] boolValue]);
    Draft *draft = [Draft new];
    draft.tail = @" world";
    AXUIElementRef field = (AXUIElementRef)CFSTR("fixture");
    preview.target = draft;
    preview.token = @"old";
    [preview collectContext:field];
    [preview reset];
    pending(@{});
    assert(!queued && !preview.context && clears == 1);
    preview.target = draft;
    preview.token = @"stale";
    [preview collectContext:field];
    draft.stale = YES;
    pending(@{});
    assert(!queued && !preview.token);
    draft.stale = NO;
    preview.target = draft;
    preview.token = @"current";
    [preview collectContext:field];
    pending(@{@"style":@"short", @"bundle":@"wrong", @"suffix":@"wrong"});
    pending = nil;
    assert([queued isEqual:@"current"]);
    assert(![preview command:@"inline-context" token:@"old" value:@""].length);
    NSString *json = [preview command:@"inline-context" token:queued value:@""];
    NSDictionary *context = [NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    NSDictionary *expected = @{@"bundle":@"app.fixture", @"suffix":@" world", @"style":@"short",
        @"app":@"", @"title":@"", @"nearby":@"", @"ocr":@"", @"clipboard":@""};
    assert([context isEqual:expected]);
    queued = nil;
    preview.suggestion = @" hello";
    assert([preview handleKey:Whole] && !recorded);
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
    assert([recorded isEqual:@" hello"] && !preview.target && !preview.token);
    NSString *other = [config stringByReplacingOccurrencesOfString:@"midline" withString:@"clipboard"];
    [preview command:@"inline-config" token:@" Blocked " value:other];
    assert([recorded isEqual:@" hello"] && clears == 1);
    draft.delay = 99;
    preview.target = draft;
    preview.suggestion = @" unverified";
    assert([preview handleKey:Whole]);
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
    assert([recorded isEqual:@" hello"] && !preview.token);
    [preview command:@"inline-config" token:@"" value:@"[\"app.fixture\"]"];
    assert(!recorded && clears == 2 && ![preview.options[@"midline"] boolValue]);
    draft.tail = nil;
    preview.target = draft;
    preview.token = @"basic";
    [preview collectContext:field];
    assert([queued isEqual:@"basic"] && !pending && [preview.context containsString:@"app.fixture"]);
    queued = nil;
    preview.app = nil;
}

static void chromiumNotifications(void) {
    Preview *preview = [Preview new];
    preview.app = (NSRunningApplication *)preview;
    preview.chromium = YES;
    AXUIElementRef field = (AXUIElementRef)CFSTR("editor");
    fixtureTail = NSMakeRange(3, 4);
    [preview changed:field notification:kAXFocusedUIElementChangedNotification];
    preview.focusTime = 0;
    fixtureTail = NSMakeRange(4, 3);
    [preview changed:field notification:kAXSelectedTextChangedNotification];
    assert(!preview.debounce);
    fixtureTail = NSMakeRange(7, 0);
    [preview changed:field notification:kAXSelectedTextChangedNotification];
    assert(!preview.debounce);
    fixtureTail = NSMakeRange(8, 0);
    [preview changed:field notification:kAXSelectedTextChangedNotification];
    NSTimer *timer = preview.debounce;
    assert(timer);
    [preview changed:field notification:kAXSelectedTextChangedNotification];
    assert(timer == preview.debounce);
    fixtureTail = NSMakeRange(7, 1);
    [preview changed:field notification:kAXSelectedTextChangedNotification];
    assert(!preview.debounce && !timer.valid);
    preview.focusTime = 0;
    [preview changed:field notification:kAXValueChangedNotification];
    timer = preview.debounce;
    assert(timer);
    [preview changed:field notification:kAXSelectedTextChangedNotification];
    assert(preview.debounce == timer);
    fixtureTail = NSMakeRange(8, 0);
    [timer fire];
    assert(!captures);
    preview.focusTime = 0;
    fixtureTail = NSMakeRange(9, 0);
    [preview changed:(AXUIElementRef)CFSTR("another") notification:kAXSelectedTextChangedNotification];
    assert(!preview.debounce);
    [preview changed:NULL notification:kAXFocusedWindowChangedNotification];
    assert(!preview.baselineField);
    preview.focusTime = 0;
    [preview changed:field notification:kAXSelectedTextChangedNotification];
    assert(!preview.debounce);
    preview.focusTime = 0;
    fixtureTail = NSMakeRange(10, 0);
    [preview changed:field notification:kAXSelectedTextChangedNotification];
    assert(preview.debounce);
    [preview.debounce fire];
    assert(captures == 1);
    NSInteger initial = clears;
    [preview command:@"inline-config" token:@"" value:@"{\"apps\":[\"a\",\"b\"],\"profile\":\"one\"}"];
    assert(!preview.baselineField && clears == initial + 1);
    [preview command:@"inline-config" token:@"" value:@"{\"apps\":[\"b\",\"a\"],\"profile\":\"one\"}"];
    assert(clears == initial + 1);
    [preview command:@"inline-config" token:@"" value:@"{\"apps\":[\"a\",\"b\"],\"profile\":\"two\"}"];
    assert(clears == initial + 2);
    [preview command:@"inline-config" token:@"" value:@"{\"apps\":[],\"profile\":\"two\"}"];
    assert(clears == initial + 3);
    preview.app = nil;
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
    NSInteger before = diagnostics;
    FLInlineLog(@"rate-limited");
    FLInlineLog(@"rate-limited");
    assert(diagnostics == before + 1);
    for (NSString *url in @[@"http://example.org:1234/api/chat", @"https://openrouter.ai.example.com/api/v1/chat/completions",
             @"https://api.openai.com.example.com/v1/chat/completions", @"http://api.openai.com/v1/chat/completions",
             @"https://api.openai.com/v1/responses", @"https://api.anthropic.com/v1/messages?other=1",
             @"https://api.anthropic.com.example.com/v1/messages", @"https://api.anthropic.com/v1/chat/completions",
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
    NSMutableDictionary *direct = [spec(@"https://api.openai.com/v1/chat/completions") mutableCopy];
    direct[@"headers"] = @[@"Content-Type: application/json", @"Authorization: Bearer fixture"];
    direct[@"body"] = @"{\"model\":\"fixture\",\"max_tokens\":4096,\"max_completion_tokens\":4096}";
    NSURLRequest *openAI = inlineRequest(direct);
    assert([[openAI valueForHTTPHeaderField:@"Authorization"] isEqual:@"Bearer fixture"]);
    body = [NSJSONSerialization JSONObjectWithData:openAI.HTTPBody options:0 error:nil];
    assert([body[@"max_completion_tokens"] isEqual:@96] && !body[@"max_tokens"]);
    direct[@"url"] = @"https://api.anthropic.com/v1/messages";
    direct[@"headers"] = @[@"Content-Type: application/json", @"x-api-key: fixture", @"anthropic-version: 2023-06-01"];
    direct[@"body"] = @"{\"model\":\"fixture\",\"max_tokens\":4096}";
    NSURLRequest *anthropic = inlineRequest(direct);
    assert([[anthropic valueForHTTPHeaderField:@"x-api-key"] isEqual:@"fixture"]);
    assert([[anthropic valueForHTTPHeaderField:@"anthropic-version"] isEqual:@"2023-06-01"]);
    body = [NSJSONSerialization JSONObjectWithData:anthropic.HTTPBody options:0 error:nil];
    assert([body[@"max_tokens"] isEqual:@96] && !body[@"max_completion_tokens"]);
    NSMutableDictionary *raw = [spec(@"http://127.0.0.1:4321/v1/completions") mutableCopy];
    assert(!inlineRequest(raw));
    raw[@"headers"] = @[@"Content-Type: application/json", @"Authorization: Bearer fixture"];
    raw[@"body"] = @"{\"model\":\"Qwen/Qwen3-1.7B\",\"prompt\":\"Mình sẽ gửi \"}";
    NSURLRequest *completion = inlineRequest(raw);
    assert([completion.HTTPMethod isEqual:@"POST"] && [completion.URL.absoluteString isEqual:raw[@"url"]]);
    assert([[completion valueForHTTPHeaderField:@"Authorization"] isEqual:@"Bearer fixture"]);
    body = [NSJSONSerialization JSONObjectWithData:completion.HTTPBody options:0 error:nil];
    assert([body[@"prompt"] isEqual:@"Mình sẽ gửi "] && [body[@"max_tokens"] isEqual:@16]);
    assert([body[@"temperature"] isEqual:@0.1] && !body[@"messages"] && !body[@"response_format"]);
    assert(([body[@"stop"] isEqual:@[@"\n", @".", @",", @"?", @"!", @"。", @"<|"]]));
    for (NSString *endpoint in @[@"http://example.org:4321/v1/completions", @"https://openrouter.ai/api/v1/completions",
            @"http://127.0.0.1:4321/v1/completions?x=1", @"http://user@127.0.0.1:4321/v1/completions"]) {
        raw[@"url"] = endpoint;
        assert(!inlineRequest(raw));
    }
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
        contextCommands();
        notifications();
        chromiumNotifications();
        keys();
        transport(argc > 1 ? [NSString stringWithUTF8String:argv[1]] : nil);
    }
    return 0;
}
