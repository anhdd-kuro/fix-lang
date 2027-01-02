#import "FLInlineContext.h"
#import "FLInlineTarget.h"
#import <Carbon/Carbon.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import <Vision/Vision.h>
#import <stdatomic.h>

// AX has no public window-ID attribute. Never guess from a title or frame.
extern AXError _AXUIElementGetWindow(AXUIElementRef, CGWindowID *) __attribute__((weak_import));

static atomic_uint generation;
static NSMutableDictionary<NSString *, NSArray<NSNumber *> *> *styles;

static NSString *bounded(id value, NSUInteger limit) {
    if (![value isKindOfClass:NSString.class]) return @"";
    NSString *text = value;
    if (text.length > limit) {
        if (CFStringIsSurrogateHighCharacter([text characterAtIndex:limit - 1])) limit--;
        text = [text substringToIndex:limit];
    }
    return [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static NSString *styleFor(NSString *bundle) {
    NSArray *counts = styles[bundle];
    NSInteger total = [counts.firstObject integerValue];
    if (total < 3) return @"";
    return [NSString stringWithFormat:@"Prefer %@ completions%@.",
        [counts[1] integerValue] * 2 >= total ? @"short" : @"longer",
        [counts[2] integerValue] * 2 >= total ? @" with sentence-final punctuation" : @""];
}

static NSPasteboardItem *plainItem(NSPasteboard *board, NSInteger revision) {
    NSArray<NSPasteboardItem *> *items = board.pasteboardItems;
    if (items.count != 1) return nil;
    NSPasteboardItem *item = items.firstObject;
    // Strict allowlist also excludes proprietary password-manager markers.
    NSArray *types = item.types;
    if (![types containsObject:NSPasteboardTypeString]) return nil;
    for (NSString *type in [types arrayByAddingObjectsFromArray:board.types ?: @[]])
        if (![type isEqual:NSPasteboardTypeString] && ![type isEqual:@"NSStringPboardType"]) return nil;
    if (board.changeCount != revision) return nil;
    return item;
}

static NSString *plainText(NSPasteboard *board) {
    if (@available(macOS 15.4, *)) {
        if (board.accessBehavior != NSPasteboardAccessBehaviorAlwaysAllow) return @"";
    }
    NSInteger revision = board.changeCount;
    NSPasteboardItem *item = plainItem(board, revision);
    if (!item) return @"";
    NSString *text = [item stringForType:NSPasteboardTypeString];
    return board.changeCount == revision && text.length <= 512 ? bounded(text, 512) : @"";
}

static id attribute(AXUIElementRef element, CFStringRef name) {
    CFTypeRef value = NULL;
    if (AXUIElementCopyAttributeValue(element, name, &value) != kAXErrorSuccess) return nil;
    return CFBridgingRelease(value);
}

static AXUIElementRef elementRef(id obj) {
    return obj && CFGetTypeID((__bridge CFTypeRef)obj) == AXUIElementGetTypeID() ? (__bridge AXUIElementRef)obj : NULL;
}

static BOOL owned(AXUIElementRef element, pid_t pid) {
    pid_t owner;
    return element && AXUIElementSetMessagingTimeout(element, 0.025) == kAXErrorSuccess &&
        AXUIElementGetPid(element, &owner) == kAXErrorSuccess && owner == pid;
}

static BOOL falseOrAbsent(AXUIElementRef element, NSString *name) {
    CFTypeRef value = NULL;
    AXError error = AXUIElementCopyAttributeValue(element, (__bridge CFStringRef)name, &value);
    if (error == kAXErrorAttributeUnsupported || error == kAXErrorNoValue) return YES;
    return error == kAXErrorSuccess && [CFBridgingRelease(value) isEqual:@NO];
}

static id currentWindow(NSRunningApplication *app, AXUIElementRef field) {
    if (![FLInlineTarget isEditableField:field forApp:app]) return nil;
    id window = attribute(field, kAXWindowAttribute);
    AXUIElementRef win = elementRef(window);
    id owner = CFBridgingRelease(AXUIElementCreateApplication(app.processIdentifier));
    if (!owned(win, app.processIdentifier) || !falseOrAbsent(win, NSAccessibilityContainsProtectedContentAttribute) || !owned(elementRef(owner), app.processIdentifier) ||
        ![attribute(elementRef(owner), kAXFocusedWindowAttribute) isEqual:window]) return nil;
    return window;
}

static CGRect frameOf(AXUIElementRef element) {
    id position = attribute(element, kAXPositionAttribute), size = attribute(element, kAXSizeAttribute);
    CGRect frame;
    if (!position || !size || CFGetTypeID((__bridge CFTypeRef)position) != AXValueGetTypeID() ||
        CFGetTypeID((__bridge CFTypeRef)size) != AXValueGetTypeID() ||
        !AXValueGetValue((__bridge AXValueRef)position, kAXValueCGPointType, &frame.origin) ||
        !AXValueGetValue((__bridge AXValueRef)size, kAXValueCGSizeType, &frame.size)) return CGRectZero;
    return frame;
}

static NSString *nearbyText(id window, pid_t pid, CGRect region, unsigned epoch) {
    NSMutableArray *queue = [NSMutableArray arrayWithObject:window];
    NSMutableString *result = [NSMutableString string];
    double deadline = CACurrentMediaTime() + 0.07;
    for (NSUInteger i = 0; i < queue.count && result.length < 512; i++) {
        if (epoch != generation || IsSecureEventInputEnabled() || CACurrentMediaTime() > deadline) break;
        AXUIElementRef node = elementRef(queue[i]);
        if (!owned(node, pid) || !falseOrAbsent(node, NSAccessibilityContainsProtectedContentAttribute) ||
            !falseOrAbsent(node, @"AXHidden") || [attribute(node, CFSTR("AXVisible")) isEqual:@NO]) continue;
        if (i && (![attribute(node, kAXWindowAttribute) isEqual:window] ||
                  !CGRectIntersectsRect(region, frameOf(node)))) continue;
        id role = attribute(node, kAXRoleAttribute);
        if (i && [role isEqual:NSAccessibilityStaticTextRole]) {
            NSString *line = bounded(attribute(node, kAXValueAttribute), 160);
            if (line.length) [result appendFormat:@"%@\n", line];
        } else if (queue.count < 40 && (!i || [@[NSAccessibilityGroupRole, NSAccessibilityScrollAreaRole,
                   NSAccessibilitySplitGroupRole, @"AXWebArea", NSAccessibilityListRole] containsObject:role])) {
            CFArrayRef children = NULL;
            CFIndex count = MIN(12, 40 - queue.count);
            AXError error = AXUIElementCopyAttributeValues(node, kAXVisibleChildrenAttribute, 0, count, &children);
            if (error == kAXErrorAttributeUnsupported)
                error = AXUIElementCopyAttributeValues(node, kAXChildrenAttribute, 0, count, &children);
            if (error == kAXErrorSuccess && children) [queue addObjectsFromArray:CFBridgingRelease(children)];
        }
    }
    return bounded(result, 512);
}

static BOOL exactWindow(SCWindow *candidate, pid_t pid, CGWindowID number) {
    return number && candidate.windowID == number && candidate.owningApplication.processID == pid &&
        candidate.isOnScreen && candidate.windowLayer == 0;
}

// Keep only one Vision operation alive, even if cancellation takes time.
static BOOL runVision(VNImageRequestHandler *handler, VNRecognizeTextRequest *request, double deadline) {
    static atomic_bool busy;
    double remaining = deadline - CACurrentMediaTime();
    if (remaining <= 0 || atomic_exchange(&busy, true)) return NO;
    dispatch_semaphore_t ready = dispatch_semaphore_create(0);
    __block BOOL ok = NO;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        if (CACurrentMediaTime() < deadline) ok = [handler performRequests:@[request] error:nil];
        busy = false;
        dispatch_semaphore_signal(ready);
    });
    if (dispatch_semaphore_wait(ready, dispatch_time(DISPATCH_TIME_NOW, remaining * NSEC_PER_SEC))) {
        [request cancel];
        return NO;
    }
    return ok;
}

static NSString *recognize(CGImageRef image, CGRect frame, CGRect region, double deadline) {
    CGRect crop = CGRectOffset(CGRectIntersection(frame, region), -frame.origin.x, -frame.origin.y);
    if (CGRectIsEmpty(crop)) return @"";
    crop = CGRectApplyAffineTransform(crop, CGAffineTransformMakeScale(CGImageGetWidth(image) / frame.size.width,
                                                                       CGImageGetHeight(image) / frame.size.height));
    CGImageRef part = CGImageCreateWithImageInRect(image, crop);
    if (!part) return @"";
    VNRecognizeTextRequest *request = [VNRecognizeTextRequest new];
    request.recognitionLanguages = @[@"en-US", @"ja-JP"];
    VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCGImage:part options:@{}];
    CGImageRelease(part);
    if (!runVision(handler, request, deadline)) return @"";
    NSMutableString *text = [NSMutableString string];
    for (VNRecognizedTextObservation *line in request.results) {
        if (text.length >= 512) break;
        [text appendFormat:@"%@\n", bounded([line topCandidates:1].firstObject.string, 160)];
    }
    return bounded(text, 512);
}

static dispatch_time_t captureTimeout(double deadline, double limit) {
    double remaining = MAX(0, deadline - CACurrentMediaTime());
    return dispatch_time(DISPATCH_TIME_NOW, MIN(limit, remaining) * NSEC_PER_SEC);
}

// Wait only on the serial context queue. Late callbacks can only fill their own result.
static NSString *screenText(pid_t pid, id window, CGRect region, double deadline, BOOL (^current)(void)) {
    static double nextCapture;
    if (!_AXUIElementGetWindow || CACurrentMediaTime() < nextCapture || CGRectIsEmpty(region)) return @"";
    CGWindowID number = 0;
    if (!CGPreflightScreenCaptureAccess() ||
        _AXUIElementGetWindow(elementRef(window), &number) != kAXErrorSuccess || !number) return @"";
    nextCapture = CACurrentMediaTime() + 3;
    dispatch_semaphore_t ready = dispatch_semaphore_create(0);
    __block SCWindow *match;
    [SCShareableContent getShareableContentExcludingDesktopWindows:YES onScreenWindowsOnly:YES
        completionHandler:^(SCShareableContent *content, NSError *error) {
            if (!error) for (SCWindow *candidate in content.windows) {
                if (exactWindow(candidate, pid, number)) { match = candidate; break; }
            }
            dispatch_semaphore_signal(ready);
        }];
    if (dispatch_semaphore_wait(ready, captureTimeout(deadline, 0.18)) ||
        !match || !current()) return @"";
    CGRect frame = match.frame;
    if (!CGRectIntersectsRect(frame, region)) return @"";
    SCContentFilter *filter = [[SCContentFilter alloc] initWithDesktopIndependentWindow:match];
    SCStreamConfiguration *config = [SCStreamConfiguration new];
    config.ignoreShadowsSingleWindow = YES;
    config.includeChildWindows = NO;
    config.showsCursor = NO;
    CGFloat scale = MIN(2, 2048 / MAX(frame.size.width, frame.size.height));
    config.width = MAX(1, ceil(frame.size.width * scale));
    config.height = MAX(1, ceil(frame.size.height * scale));
    __block id screenshot;
    [SCScreenshotManager captureImageWithFilter:filter configuration:config
        completionHandler:^(CGImageRef image, NSError *error) {
            if (image && !error) screenshot = (__bridge id)image;
            dispatch_semaphore_signal(ready);
        }];
    if (dispatch_semaphore_wait(ready, captureTimeout(deadline, 0.24)) ||
        !screenshot || !current()) return @"";
    return recognize((__bridge CGImageRef)screenshot, frame, region, deadline);
}

@implementation FLInlineContext
+ (NSString *)clipboardPermission:(BOOL)request {
    if (@available(macOS 15.4, *)) {
        NSPasteboard *board = NSPasteboard.generalPasteboard;
        NSPasteboardAccessBehavior behavior = board.accessBehavior;
        if (request && (behavior == NSPasteboardAccessBehaviorDefault || behavior == NSPasteboardAccessBehaviorAsk)) {
            NSPasteboardItem *item = plainItem(board, board.changeCount);
            if (!item) return @"empty";
            // Only a user-initiated read may trigger the system permission dialog.
            (void)[item stringForType:NSPasteboardTypeString];
        }
        return board.accessBehavior == NSPasteboardAccessBehaviorAlwaysAllow ? @"1" : @"";
    }
    return @"1";
}

+ (NSString *)screenPermission:(BOOL)request {
    return CGPreflightScreenCaptureAccess() || (request && CGRequestScreenCaptureAccess()) ? @"1" : @"";
}

+ (void)clear {
    generation++;
    styles = nil;
}

+ (void)recordAccepted:(NSString *)text bundle:(NSString *)bundle {
    if (!bundle.length || !text.length) return;
    if (!styles) styles = [NSMutableDictionary dictionary];
    NSArray *counts = styles[bundle] ?: @[@0, @0, @0];
    BOOL punctuated = [@".!?。！？" rangeOfString:[text substringFromIndex:text.length - 1]].location != NSNotFound;
    styles[bundle] = @[@([counts[0] integerValue] + 1), @([counts[1] integerValue] + (text.length <= 20)),
                       @([counts[2] integerValue] + punctuated)];
}

+ (void)collectForApp:(NSRunningApplication *)app field:(AXUIElementRef)field options:(NSDictionary *)options
           completion:(void (^)(NSDictionary<NSString *, NSString *> *))completion {
    NSString *bundle = app.bundleIdentifier;
    BOOL window = [options[@"window"] isEqual:@YES], ocr = [options[@"ocr"] isEqual:@YES];
    BOOL clipboard = [options[@"clipboard"] isEqual:@YES], personalize = [options[@"personalize"] isEqual:@YES];
    if (!field || !bundle.length || ![options[@"apps"] isKindOfClass:NSArray.class] ||
        ![options[@"apps"] containsObject:bundle] ||
        !(window || ocr || clipboard || personalize)) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(@{}); });
        return;
    }
    static dispatch_queue_t worker;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ worker = dispatch_queue_create("com.fixlang.inline.context", DISPATCH_QUEUE_SERIAL); });
    unsigned epoch = generation;
    id source = (__bridge id)field;
    NSString *style = personalize ? styleFor(bundle) : @"";
    __block BOOL finished = NO;
    void (^finish)(NSDictionary *) = ^(NSDictionary *result) {
        if (finished) return;
        finished = YES;
        completion(epoch == generation ? result : @{});
    };
    double deadline = CACurrentMediaTime() + (ocr ? 0.85 : 0.3);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (ocr ? 850 : 300) * NSEC_PER_MSEC),
                   dispatch_get_main_queue(), ^{ finish(@{}); });
    dispatch_async(worker, ^{
        @autoreleasepool {
            if (epoch != generation || CACurrentMediaTime() >= deadline) return;
            AXUIElementRef input = (__bridge AXUIElementRef)source;
            id win = currentWindow(app, input);
            BOOL (^current)(void) = ^BOOL{
                return epoch == generation && CACurrentMediaTime() < deadline &&
                    [win isEqual:currentWindow(app, (__bridge AXUIElementRef)source)];
            };
            NSMutableDictionary *result = [NSMutableDictionary dictionary];
            if (win && epoch == generation && CACurrentMediaTime() < deadline) {
                if (personalize) result[@"style"] = style;
                if (clipboard) result[@"clipboard"] = plainText(NSPasteboard.generalPasteboard);
                CGRect region = CGRectZero;
                if ((window || ocr) && epoch == generation) {
                    CGRect bounds = frameOf(input);
                    if (!CGRectIsEmpty(bounds)) region = CGRectIntersection(frameOf(elementRef(win)),
                        CGRectMake(CGRectGetMidX(bounds) - 480, CGRectGetMidY(bounds) - 320, 960, 640));
                }
                if (window && epoch == generation) {
                    result[@"app"] = bounded(app.localizedName, 64);
                    result[@"title"] = bounded(attribute(elementRef(win), kAXTitleAttribute), 128);
                    if (!CGRectIsEmpty(region)) result[@"nearby"] = nearbyText(win, app.processIdentifier, region, epoch);
                }
                // Reserve time to revalidate the non-OCR snapshot even when Vision times out.
                double ocrDeadline = deadline - 0.20;
                BOOL (^canCapture)(void) = ^BOOL{
                    return CACurrentMediaTime() < ocrDeadline && current() && CACurrentMediaTime() < ocrDeadline;
                };
                if (ocr && canCapture())
                    result[@"ocr"] = screenText(app.processIdentifier, win, region, ocrDeadline, canCapture);
            }
            NSDictionary *snapshot = win && current() ? [result copy] : @{};
            dispatch_async(dispatch_get_main_queue(), ^{ finish(snapshot); });
        }
    });
}
@end
