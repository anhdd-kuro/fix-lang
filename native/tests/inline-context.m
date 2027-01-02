#import "../FLInlineTarget.h"
#import <Carbon/Carbon.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#include <assert.h>

static BOOL safe, switched, granted, fallback, slow, loseFocus;
static NSInteger itemReads;
static BOOL preflight(void) {
    if (slow) {
        [NSThread sleepForTimeInterval:0.66];
        switched = loseFocus;
    }
    return granted;
}
static NSInteger prompts, checks, values, reads, titles, boardReads;
@interface FixtureContext : NSObject
@property(nonatomic) NSArray *types, *pasteboardItems;
@property NSInteger changeCount, accessBehavior;
@property BOOL cancelled;
@property dispatch_semaphore_t gate;
@property NSString *text;
@property CGWindowID windowID;
@property pid_t processID;
@end

static FixtureContext *board;
@implementation FixtureContext
@synthesize pasteboardItems = _pasteboardItems;
- (NSArray *)pasteboardItems { itemReads++; return _pasteboardItems; }
- (BOOL)performRequests:(NSArray *)requests error:(NSError **)error {
    (void)requests;
    (void)error;
    dispatch_semaphore_wait(self.gate, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC));
    return NO;
}
- (void)cancel { self.cancelled = YES; }
+ (BOOL)isEditableField:(AXUIElementRef)field forApp:(NSRunningApplication *)app {
    assert(field && app);
    checks++;
    return safe;
}
- (pid_t)processIdentifier { return 42; }
- (NSString *)bundleIdentifier { return @"fixture"; }
- (NSString *)localizedName { return @"Test"; }
+ (instancetype)generalPasteboard { boardReads++; return board; }
- (NSString *)stringForType:(NSString *)type {
    assert([type isEqual:NSPasteboardTypeString]);
    reads++;
    return self.text;
}
- (instancetype)owningApplication { return self; }
- (BOOL)isOnScreen { return YES; }
- (NSInteger)windowLayer { return 0; }
@end

static AXError getAttribute(AXUIElementRef element, CFStringRef name, CFTypeRef *result) {
    NSString *key = (__bridge NSString *)element;
    CGPoint point = CGPointMake([key isEqual:@"far"] ? 3000 : 10, 10);
    CGSize size = CGSizeMake(100, 40);
    if (CFEqual(name, kAXPositionAttribute)) *result = AXValueCreate(kAXValueCGPointType, &point);
    else if (CFEqual(name, kAXSizeAttribute)) *result = AXValueCreate(kAXValueCGSizeType, &size);
    else if (CFEqual(name, kAXWindowAttribute)) *result = CFRetain(CFSTR("window"));
    else if (CFEqual(name, kAXFocusedWindowAttribute)) *result = CFRetain(switched ? CFSTR("other") : CFSTR("window"));
    else if (CFEqual(name, kAXTitleAttribute)) { titles++; *result = CFRetain(CFSTR("Title")); }
    else if (CFEqual(name, CFSTR("AXHidden")) && [key isEqual:@"hidden"]) *result = CFRetain(kCFBooleanTrue);
    else if (CFEqual(name, CFSTR("AXVisible")) && [key isEqual:@"invisible"]) *result = CFRetain(kCFBooleanFalse);
    else if (CFEqual(name, kAXRoleAttribute)) *result = CFRetain([key isEqual:@"input"] ? kAXTextFieldRole : kAXStaticTextRole);
    else if (CFEqual(name, kAXValueAttribute)) {
        assert([key isEqual:@"label"]);
        values++;
        *result = CFRetain(CFSTR("Visible text"));
    } else if ([key isEqual:@"protected"]) *result = CFRetain(kCFBooleanTrue);
    else return kAXErrorAttributeUnsupported;
    return kAXErrorSuccess;
}

static AXError visible(AXUIElementRef element, CFStringRef name, CFIndex count, CFArrayRef *result) {
    assert(CFEqual(element, CFSTR("window")) && count <= 12);
    if (fallback && CFEqual(name, kAXVisibleChildrenAttribute)) return kAXErrorAttributeUnsupported;
    assert(CFEqual(name, fallback ? kAXChildrenAttribute : kAXVisibleChildrenAttribute));
    *result = CFBridgingRetain(@[@"input", @"protected", @"far", @"hidden", @"invisible", @"label"]);
    return kAXErrorSuccess;
}

#define FLInlineTarget FixtureContext
#define NSPasteboard FixtureContext
#define AXUIElementCreateApplication(pid) ((AXUIElementRef)CFRetain(CFSTR("owner")))
#define AXUIElementGetTypeID() CFStringGetTypeID()
#define AXUIElementGetPid(element, result) (*(result) = 42, kAXErrorSuccess)
#define AXUIElementSetMessagingTimeout(element, timeout) kAXErrorSuccess
#define AXUIElementCopyAttributeValue getAttribute
#define AXUIElementCopyAttributeValues(element, name, start, count, result) visible(element, name, count, result)
#define CGPreflightScreenCaptureAccess() preflight()
#define CGRequestScreenCaptureAccess() (++prompts, granted)
#define IsSecureEventInputEnabled() (!safe)
#import "../FLInlineContext.m"

static NSDictionary *collect(NSDictionary *flags) {
    NSMutableDictionary *options = [@{@"apps": @[@"fixture"]} mutableCopy];
    [options addEntriesFromDictionary:flags];
    __block NSDictionary *answer;
    [FLInlineContext collectForApp:(id)[FixtureContext new] field:(AXUIElementRef)CFSTR("field") options:options
        completion:^(NSDictionary *result) {
            assert(NSThread.isMainThread && !answer);
            answer = result;
        }];
    while (!answer) [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    return answer;
}

int main(void) {
    @autoreleasepool {
        assert(![FLInlineContext screenPermission:NO].length && prompts == 0);
        assert(![FLInlineContext screenPermission:YES].length && prompts == 1);
        granted = YES;
        assert([[FLInlineContext screenPermission:YES] isEqual:@"1"] && prompts == 1);
        granted = NO;
        FixtureContext *candidate = [FixtureContext new];
        candidate.windowID = 10;
        candidate.processID = 42;
        assert(exactWindow((id)candidate, 42, 10));
        assert(!exactWindow((id)candidate, 41, 10) && !exactWindow((id)candidate, 42, 11));
        assert([bounded(@"abc😀", 4) isEqual:@"abc"]);
        board = [FixtureContext new];
        FixtureContext *item = [FixtureContext new];
        board.pasteboardItems = @[item];
        item.text = @" Plain ";
        item.types = @[NSPasteboardTypeString];
        if (@available(macOS 15.4, *)) {
            for (NSNumber *behavior in @[@(NSPasteboardAccessBehaviorDefault), @(NSPasteboardAccessBehaviorAsk),
                                          @(NSPasteboardAccessBehaviorAlwaysDeny)]) {
                board.accessBehavior = behavior.integerValue;
                itemReads = 0;
                assert(![FLInlineContext clipboardPermission:NO].length);
                assert(!plainText(board).length && !itemReads && !reads);
                assert(![FLInlineContext clipboardPermission:YES].length);
                BOOL mayRequest = board.accessBehavior != NSPasteboardAccessBehaviorAlwaysDeny;
                assert(itemReads == mayRequest && reads == mayRequest);
                reads = 0;
                if (mayRequest) {
                    board.pasteboardItems = @[];
                    assert([[FLInlineContext clipboardPermission:YES] isEqual:@"empty"]);
                    board.pasteboardItems = @[item];
                    board.types = @[@"org.nspasteboard.ConcealedType"];
                    assert([[FLInlineContext clipboardPermission:YES] isEqual:@"empty"] && !reads);
                    board.types = nil;
                    item.types = @[NSPasteboardTypeRTF];
                    assert([[FLInlineContext clipboardPermission:YES] isEqual:@"empty"] && !reads);
                    item.types = @[NSPasteboardTypeString];
                }
            }
            board.accessBehavior = NSPasteboardAccessBehaviorAlwaysAllow;
            assert([[FLInlineContext clipboardPermission:NO] isEqual:@"1"]);
            assert([[FLInlineContext clipboardPermission:YES] isEqual:@"1"] && !reads);
            boardReads = 0;
        }
        for (NSString *marker in @[@"org.nspasteboard.TransientType", @"org.nspasteboard.ConcealedType",
                 @"org.nspasteboard.AutoGeneratedType", @"com.agilebits.onepassword", NSPasteboardTypeRTF]) {
            item.types = @[NSPasteboardTypeString, marker];
            assert(!plainText(board).length && !reads);
        }
        item.types = @[NSPasteboardTypeString];
        board.types = @[@"org.nspasteboard.ConcealedType"];
        assert(!plainText(board).length && !reads);
        board.types = item.types;
        assert(!collect(@{}).count && !collect(@{@"apps": @[], @"clipboard": @YES}).count && !checks);
        assert(!collect(@{@"clipboard": @YES}).count && !boardReads);
        safe = YES;
        switched = YES;
        assert(!collect(@{@"clipboard": @YES}).count && !boardReads);
        switched = NO;
        NSDictionary *result = collect(@{@"window": @YES});
        assert([result[@"nearby"] isEqual:@"Visible text"] && [result[@"title"] isEqual:@"Title"]);
        assert([result[@"app"] isEqual:@"Test"] && values == 1 && titles == 1 && !boardReads);
        assert([collect(@{@"clipboard": @YES})[@"clipboard"] isEqual:@"Plain"] && reads == 1);
        assert(![collect(@{@"ocr": @YES})[@"ocr"] length] && prompts == 1);
        for (int i = 0; i < 3; i++) [FLInlineContext recordAccepted:@"private!" bundle:@"fixture"];
        assert(!styleFor(@"other").length);
        NSString *style = collect(@{@"personalize": @YES})[@"style"];
        assert([style containsString:@"short"] && ![style containsString:@"private"]);
        assert(values == 1 && titles == 1 && boardReads == 1);
        fallback = YES;
        result = collect(@{@"window": @YES});
        assert([result[@"nearby"] isEqual:@"Visible text"] && values == 2);
        FixtureContext *vision = [FixtureContext new];
        vision.gate = dispatch_semaphore_create(0);
        assert(!runVision((id)vision, (id)vision, CACurrentMediaTime() + 0.05));
        assert(vision.cancelled);
        FixtureContext *other = [FixtureContext new];
        assert(!runVision((id)other, (id)other, CACurrentMediaTime() + 0.05) && !other.cancelled);
        dispatch_semaphore_signal(vision.gate);
        if (_AXUIElementGetWindow) {
            slow = YES;
            NSDictionary *all = @{@"window": @YES, @"ocr": @YES, @"clipboard": @YES, @"personalize": @YES};
            result = collect(all);
            assert([result[@"title"] isEqual:@"Title"] && [result[@"clipboard"] isEqual:@"Plain"] &&
                   [result[@"style"] isEqual:style] && ![result[@"ocr"] length]);
            loseFocus = YES;
            assert(!collect(all).count && switched);
        }
        [FLInlineContext clear];
        assert(!styleFor(@"fixture").length);
    }
}
