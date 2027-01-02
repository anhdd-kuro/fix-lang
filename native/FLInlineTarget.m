#import "FLInlineTarget.h"
#import <Carbon/Carbon.h>

static const CFIndex prefixLimit = 512;
static const CFIndex suffixLimit = 160;
static const float axTimeout = 0.06;

BOOL FLValidSuggestionText(NSString *text) {
    if (!text.length ||
        [text rangeOfCharacterFromSet:NSCharacterSet.newlineCharacterSet].location != NSNotFound) {
        return NO;
    }
    NSRange remaining = NSMakeRange(0, text.length);
    while (remaining.length) {
        NSRange control = [text rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet options:0 range:remaining];
        if (control.location == NSNotFound) break;
        NSRange cluster = [text rangeOfComposedCharacterSequenceAtIndex:control.location];
        if ([text characterAtIndex:control.location] != 0x200D || control.location == cluster.location ||
            NSMaxRange(control) >= NSMaxRange(cluster) ||
            [text rangeOfCharacterFromSet:NSCharacterSet.symbolCharacterSet options:0 range:cluster].location == NSNotFound) {
            return NO;
        }
        remaining = NSMakeRange(NSMaxRange(control), text.length - NSMaxRange(control));
    }
    return YES;
}

static BOOL activeApp(NSRunningApplication *app) {
    return app && !app.terminated && [app isEqual:NSWorkspace.sharedWorkspace.frontmostApplication]
        && !IsSecureEventInputEnabled();
}

static id focusedField(AXUIElementRef application) {
    CFTypeRef value = NULL;
    if (AXUIElementCopyAttributeValue(application, kAXFocusedUIElementAttribute, &value) != kAXErrorSuccess)
        return nil;
    id field = CFBridgingRelease(value);
    return field && CFGetTypeID(value) == AXUIElementGetTypeID() ? field : nil;
}

static BOOL readValue(id value, AXValueType type, void *result) {
    return value && CFGetTypeID((__bridge CFTypeRef)value) == AXValueGetTypeID()
        && AXValueGetValue((__bridge AXValueRef)value, type, result);
}

// AX may represent an absent optional attribute with either a null or an AX error.
static BOOL absent(id value) {
    AXError error;
    return value == NSNull.null || (readValue(value, kAXValueAXErrorType, &error)
        && (error == kAXErrorAttributeUnsupported || error == kAXErrorNoValue));
}

static BOOL excludedMetadata(id value) {
    if (absent(value)) return NO;
    if (![value isKindOfClass:NSString.class]) return YES;
    NSString *text = value;
    if (text.length > 1024) return YES;
    // Split camelCase and acronym boundaries so PINField matches but shipping does not.
    static NSRegularExpression *boundary, *sensitive;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        boundary = [NSRegularExpression regularExpressionWithPattern:
            @"(?<=[a-z])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])" options:0 error:nil];
        // Require complete terms. Separators may vary inside a known phrase.
        sensitive = [NSRegularExpression regularExpressionWithPattern:
            @"(?<![\\p{L}])(?:pin|otp|cvv|cvc|csc|pwd|url|secret|search|omnibox|"
             "search(?:box|field|bar|input)|url(?:bar|field|input)|secretkey|"
             "pass[^\\p{L}]+(?:word|wd|code)|"
             "secure[^\\p{L}]*text|one[^\\p{L}]*time[^\\p{L}]*code|"
             "credit[^\\p{L}]*card|cc[^\\p{L}]*(?:number|csc|exp)|card[^\\p{L}]*number|"
             "(?:security|verification)[^\\p{L}]*code|api[^\\p{L}]*key|address[^\\p{L}]*bar)(?![\\p{L}])"
            options:0 error:nil];
    });
    NSString *words = [boundary stringByReplacingMatchesInString:text options:0
        range:NSMakeRange(0, text.length) withTemplate:@" "].lowercaseString;
    if ([sensitive firstMatchInString:words options:0 range:NSMakeRange(0, words.length)]) return YES;
    NSString *lower = text.lowercaseString;
    for (NSString *word in @[@"password", @"passwd", @"passcode", @"パスワード", @"暗証番号",
                             @"認証コード", @"カード番号", @"セキュリティコード", @"アドレスバー", @"検索"]) {
        if ([lower containsString:word]) return YES;
    }
    return NO;
}

static BOOL editableCaret(AXUIElementRef field, CFRange *selection, CGRect *frame, CFIndex *remaining) {
    NSArray *metadata = @[NSAccessibilityIdentifierAttribute, @"AXDOMIdentifier", NSAccessibilityTitleAttribute,
                          NSAccessibilityDescriptionAttribute, NSAccessibilityPlaceholderValueAttribute];
    NSArray *names = [@[NSAccessibilityRoleAttribute, NSAccessibilitySubroleAttribute,
        NSAccessibilityContainsProtectedContentAttribute, NSAccessibilitySelectedTextRangeAttribute,
        NSAccessibilitySelectedTextRangesAttribute, NSAccessibilityNumberOfCharactersAttribute,
        NSAccessibilityPositionAttribute, NSAccessibilitySizeAttribute,
        @"AXTextInputMarkedTextMarkerRange", @"AXEditable", @"AXEnabled", @"AXMarkedTextRange"]
        arrayByAddingObjectsFromArray:metadata];
    CFArrayRef values = NULL;
    if (AXUIElementCopyMultipleAttributeValues(field, (__bridge CFArrayRef)names, 0, &values) != kAXErrorSuccess)
        return NO;
    NSArray *results = CFBridgingRelease(values);
    if (results.count != names.count) return NO;
    NSDictionary *attributes = [NSDictionary dictionaryWithObjects:results forKeys:names];
    id role = attributes[NSAccessibilityRoleAttribute];
    id subrole = attributes[NSAccessibilitySubroleAttribute];
    BOOL plain = [role isEqual:NSAccessibilityTextAreaRole] || [role isEqual:NSAccessibilityTextFieldRole];
    BOOL content = [subrole isEqual:@"AXContentEditable"] || [subrole isEqual:@"AXTextEntryArea"];
    if (!plain && !([role isEqual:NSAccessibilityGroupRole] && content && [attributes[@"AXEditable"] isEqual:@YES]))
        return NO;
    for (NSString *key in @[@"AXEnabled", @"AXEditable"])
        if (!absent(attributes[key]) && ![attributes[key] isEqual:@YES]) return NO;
    id protected = attributes[NSAccessibilityContainsProtectedContentAttribute];
    if ((!absent(subrole) && !content) || !absent(attributes[@"AXMarkedTextRange"]) || (!absent(protected) && ![protected isEqual:@NO]) ||
        !absent(attributes[@"AXTextInputMarkedTextMarkerRange"])) return NO;
    for (NSString *key in metadata) {
        // AppKit NSTextView returns kAXErrorFailure for an unset identifier
        // or description. Keep every other metadata and secure-field check.
        AXError error;
        if ([role isEqual:NSAccessibilityTextAreaRole] && absent(subrole) &&
            ([key isEqual:NSAccessibilityIdentifierAttribute] || [key isEqual:NSAccessibilityDescriptionAttribute]) &&
            readValue(attributes[key], kAXValueAXErrorType, &error) && error == kAXErrorFailure) continue;
        if (excludedMetadata(attributes[key])) return NO;
    }
    id ranges = attributes[NSAccessibilitySelectedTextRangesAttribute];
    id count = attributes[NSAccessibilityNumberOfCharactersAttribute];
    id range = attributes[NSAccessibilitySelectedTextRangeAttribute];
    if (!absent(ranges)) {
        if (![ranges isKindOfClass:NSArray.class] || [ranges count] != 1) return NO;
        if (absent(range)) range = ranges[0];
    }
    if (!readValue(range, kAXValueCFRangeType, selection) || selection->length || selection->location < 0 ||
        ![count isKindOfClass:NSNumber.class] || [count integerValue] < selection->location) return NO;
    CFRange single;
    if (!absent(ranges) && (!readValue(ranges[0], kAXValueCFRangeType, &single) ||
        single.location != selection->location || single.length)) return NO;
    *remaining = [count integerValue] - selection->location;
    if (!readValue(attributes[NSAccessibilityPositionAttribute], kAXValueCGPointType, &frame->origin) ||
        !readValue(attributes[NSAccessibilitySizeAttribute], kAXValueCGSizeType, &frame->size)) return NO;
    Boolean writable = false;
    return AXUIElementIsAttributeSettable(field, kAXSelectedTextAttribute, &writable) == kAXErrorSuccess && writable;
}

static id forRange(AXUIElementRef field, CFStringRef attribute, CFRange range) {
    AXValueRef parameter = AXValueCreate(kAXValueCFRangeType, &range);
    if (!parameter) return nil;
    CFTypeRef result = NULL;
    AXError error = AXUIElementCopyParameterizedAttributeValue(field, attribute, parameter, &result);
    CFRelease(parameter);
    return error == kAXErrorSuccess ? CFBridgingRelease(result) : nil;
}

static NSString *rangeText(AXUIElementRef field, CFRange range) {
    if (!range.length) return @"";
    id text = forRange(field, kAXStringForRangeParameterizedAttribute, range);
    if (!text) {
        id attributed = forRange(field, kAXAttributedStringForRangeParameterizedAttribute, range);
        if ([attributed isKindOfClass:NSAttributedString.class]) text = [attributed string];
    }
    return [text isKindOfClass:NSString.class] && [text length] == (NSUInteger)range.length &&
        [text canBeConvertedToEncoding:NSUTF8StringEncoding] ? text : nil;
}

// Chromium contenteditable fields can expose empty bounds for every CFRange
// while their collapsed selection still has valid text marker geometry.
static BOOL markerCaret(AXUIElementRef source, NSRect *caret) {
    CFTypeRef selection = NULL, result = NULL;
    if (AXUIElementCopyAttributeValue(source, CFSTR("AXSelectedTextMarkerRange"), &selection) != kAXErrorSuccess ||
        !selection) return NO;
    AXError error = AXUIElementCopyParameterizedAttributeValue(source, CFSTR("AXBoundsForTextMarkerRange"),
                                                               selection, &result);
    CFRelease(selection);
    if (error != kAXErrorSuccess) return NO;
    return readValue(CFBridgingRelease(result), kAXValueCGRectType, caret) && NSHeight(*caret) > 0;
}

static BOOL caretRect(AXUIElementRef field, NSRect *caret, CFRange selection, NSString *prefix, BOOL *marker) {
    BOOL direct = readValue(forRange(field, kAXBoundsForRangeParameterizedAttribute, selection),
                            kAXValueCGRectType, caret) && NSHeight(*caret) > 0;
    if (!direct && markerCaret(field, caret)) { *marker = YES; return YES; }
    NSRange last = [prefix rangeOfComposedCharacterSequenceAtIndex:prefix.length - 1];
    if ([NSCharacterSet.newlineCharacterSet characterIsMember:[prefix characterAtIndex:last.location]]) return direct;
    CFRange range = CFRangeMake(selection.location - (CFIndex)last.length, last.length);
    NSRect glyph;
    if (!readValue(forRange(field, kAXBoundsForRangeParameterizedAttribute, range), kAXValueCGRectType, &glyph) ||
        NSWidth(glyph) <= 0 || NSHeight(glyph) <= 0) return direct;
    if (!direct) {
        // Some editors only expose bounds for non-empty ranges. Require a
        // preceding glyph on the same line to determine writing direction.
        if (!last.location) return NO;
        NSRange prior = [prefix rangeOfComposedCharacterSequenceAtIndex:last.location - 1];
        NSRect previous;
        if ([NSCharacterSet.newlineCharacterSet characterIsMember:[prefix characterAtIndex:prior.location]] ||
            !readValue(forRange(field, kAXBoundsForRangeParameterizedAttribute,
                CFRangeMake(range.location - prior.length, prior.length)), kAXValueCGRectType, &previous) ||
            NSWidth(previous) <= 0 || fabs(NSMidY(previous) - NSMidY(glyph)) > 1) return NO;
        CGFloat x;
        if (NSMaxX(previous) <= NSMinX(glyph)) x = NSMaxX(glyph);
        else if (NSMinX(previous) >= NSMaxX(glyph)) x = NSMinX(glyph);
        else return NO;
        *caret = NSMakeRect(x, NSMinY(glyph), 0, NSHeight(glyph));
    } else if (fabs(NSMaxX(glyph) - NSMinX(*caret)) < 1 && fabs(NSMinY(glyph) - NSMaxY(*caret)) < 1) {
        // NSTextView can report an empty range one line above its insertion point.
        caret->origin.y = NSMinY(glyph);
    }
    return YES;
}

static BOOL screenRects(NSRect *caret, NSRect *bounds) {
    if (!isfinite(caret->origin.x) || !isfinite(caret->origin.y) || !isfinite(caret->size.width) ||
        !isfinite(caret->size.height) || caret->size.width < 0 || caret->size.height <= 0 ||
        !isfinite(bounds->origin.x) || !isfinite(bounds->origin.y) || !isfinite(bounds->size.width) ||
        !isfinite(bounds->size.height) || bounds->size.width <= 0 || bounds->size.height <= 0) return NO;
    // AX uses the top left of the primary display, including for displays above or left of it.
    NSArray<NSScreen *> *screens = NSScreen.screens;
    CGFloat top = NSMaxY(screens.firstObject.frame);
    caret->origin.y = top - NSMaxY(*caret);
    bounds->origin.y = top - NSMaxY(*bounds);
    NSPoint center = NSMakePoint(NSMidX(*caret), NSMidY(*caret));
    for (NSScreen *screen in screens) {
        NSRect visible = NSIntersectionRect(*bounds, screen.visibleFrame);
        if (NSPointInRect(center, visible)) {
            *bounds = visible;
            return YES;
        }
    }
    return NO;
}

@implementation FLInlineTarget {
    NSRunningApplication *_app;
    id _field;
    CFIndex _offset, _remaining;
    BOOL _marker;
}

static id focusedSource(NSRunningApplication *app, AXUIElementRef source) {
    if (!source || !activeApp(app) || app.processIdentifier <= 0) return nil;
    __attribute__((objc_precise_lifetime)) id owner = CFBridgingRelease(AXUIElementCreateApplication(app.processIdentifier));
    AXUIElementRef application = (__bridge AXUIElementRef)owner;
    if (!owner || AXUIElementSetMessagingTimeout(application, axTimeout) != kAXErrorSuccess) return nil;
    id focused = focusedField(application);
    AXUIElementRef field = (__bridge AXUIElementRef)focused;
    pid_t pid;
    if (!focused || !CFEqual(source, field) ||
        AXUIElementGetPid(field, &pid) != kAXErrorSuccess || pid != app.processIdentifier ||
        AXUIElementSetMessagingTimeout(field, axTimeout) != kAXErrorSuccess) return nil;
    return focused;
}

+ (BOOL)readTailRange:(NSRange *)range field:(AXUIElementRef)source forApp:(NSRunningApplication *)app {
    id focused = focusedSource(app, source);
    CFRange selection;
    NSRect bounds;
    CFIndex remaining;
    if (!focused || !editableCaret((__bridge AXUIElementRef)focused, &selection, &bounds, &remaining) ||
        !activeApp(app)) return NO;
    *range = NSMakeRange(selection.location, remaining);
    return YES;
}

+ (BOOL)isEditableField:(AXUIElementRef)source forApp:(NSRunningApplication *)app {
    NSRange tail;
    return [self readTailRange:&tail field:source forApp:app] && tail.location > 0;
}

+ (BOOL)isFocusedField:(AXUIElementRef)source forApp:(NSRunningApplication *)app {
    return focusedSource(app, source) != nil;
}

+ (instancetype)captureForApp:(NSRunningApplication *)app field:(AXUIElementRef)source {
    return [self captureForApp:app field:source midline:NO];
}

+ (instancetype)captureForApp:(NSRunningApplication *)app field:(AXUIElementRef)source midline:(BOOL)midline {
    id focused = focusedSource(app, source);
    if (!focused) return nil;
    AXUIElementRef field = (__bridge AXUIElementRef)focused;
    CFRange selection;
    NSRect bounds, caret;
    CFIndex remaining;
    if (!editableCaret(field, &selection, &bounds, &remaining) || !selection.location ||
        (remaining && !midline) || !activeApp(app)) return nil;
    CFIndex length = MIN(prefixLimit, selection.location);
    NSString *text = rangeText(field, CFRangeMake(selection.location - length, length));
    if (!text || !activeApp(app) || (remaining && ![self isFocusedField:field forApp:app])) return nil;
    NSString *suffix = rangeText(field, CFRangeMake(selection.location, MIN(remaining, suffixLimit)));
    BOOL marker = NO;
    if (!suffix || !caretRect(field, &caret, selection, text, &marker)) return nil;
    if (!screenRects(&caret, &bounds) ||
        ![self isFocusedField:field forApp:app] || !activeApp(app)) return nil;
    FLInlineTarget *target = [self new];
    target->_app = app;
    target->_field = focused;
    target->_marker = marker;
    target->_offset = selection.location;
    target->_remaining = remaining;
    target->_suffix = [suffix copy];
    target->_prefix = [text copy];
    target->_caret = caret;
    target->_bounds = bounds;
    return target;
}

- (BOOL)isField:(AXUIElementRef)field {
    return field && _field && CFEqual((__bridge AXUIElementRef)_field, field);
}

- (BOOL)matchesCurrentFocus {
    FLInlineTarget *now = [FLInlineTarget captureForApp:_app field:(__bridge AXUIElementRef)_field midline:_remaining > 0];
    return now && _marker == now->_marker && _offset == now->_offset && _remaining == now->_remaining && [_suffix isEqual:now.suffix] &&
        [_prefix isEqualToString:now.prefix] && NSEqualRects(_caret, now.caret) && NSEqualRects(_bounds, now.bounds);
}

- (BOOL)canInsertAtCaret {
    if (![self matchesCurrentFocus]) return NO;
    // A selection formed while retrieving the prefix would make AXSelectedText replace user text.
    AXUIElementRef field = (__bridge AXUIElementRef)_field;
    CFRange selection;
    NSRect bounds;
    CFIndex remaining;
    return editableCaret(field, &selection, &bounds, &remaining) && selection.location == _offset &&
        remaining == _remaining && [FLInlineTarget isFocusedField:field forApp:_app] && activeApp(_app);
}

- (FLInsertResult)insertText:(NSString *)text chromium:(BOOL)chromium {
    if (!text.length) return FLInsertRejected;
    // Chromium can acknowledge AXSelectedText without inserting anything in
    // contenteditable. Send one Unicode key pair, never retry an uncertain edit.
    if (chromium && _marker) {
        if (text.length > 512 || !FLValidSuggestionText(text))
            return FLInsertRejected;
        UniChar chars[512];
        [text getCharacters:chars range:NSMakeRange(0, text.length)];
        CGEventRef down = CGEventCreateKeyboardEvent(NULL, 0xff, true);
        CGEventRef up = CGEventCreateKeyboardEvent(NULL, 0xff, false);
        if (!down || !up) {
            if (down) CFRelease(down);
            if (up) CFRelease(up);
            return FLInsertRejected;
        }
        CGEventSetFlags(down, 0);
        CGEventSetFlags(up, 0);
        CGEventKeyboardSetUnicodeString(down, text.length, chars);
        CGEventKeyboardSetUnicodeString(up, text.length, chars);
        UniChar check[512];
        UniCharCount count = 0;
        CGEventKeyboardGetUnicodeString(down, 512, &count, check);
        BOOL valid = count == text.length && !memcmp(chars, check, count * sizeof(UniChar)) &&
            [self canInsertAtCaret];
        if (valid) {
            CGEventPostToPid(_app.processIdentifier, down);
            CGEventPostToPid(_app.processIdentifier, up);
        }
        CFRelease(down);
        CFRelease(up);
        return valid ? FLInsertSuccess : FLInsertRejected;
    }
    if (![self canInsertAtCaret]) return FLInsertRejected;
    AXUIElementRef field = (__bridge AXUIElementRef)_field;
    AXError result = AXUIElementSetAttributeValue(field, kAXSelectedTextAttribute, (__bridge CFStringRef)text);
    return result == kAXErrorSuccess ? FLInsertSuccess : FLInsertUncertain;
}

- (FLInlineTarget *)afterInserting:(NSString *)text {
    if (!text.length) return nil;
    FLInlineTarget *now = [FLInlineTarget captureForApp:_app field:(__bridge AXUIElementRef)_field midline:_remaining > 0];
    if (!now || now->_offset < _offset || now->_remaining != _remaining || ![_suffix isEqual:now.suffix] ||
        (NSUInteger)(now->_offset - _offset) != text.length) return nil;
    NSString *expected = [_prefix stringByAppendingString:text];
    if (expected.length > (NSUInteger)prefixLimit)
        expected = [expected substringFromIndex:expected.length - prefixLimit];
    return [expected isEqualToString:now.prefix] ? now : nil;
}
@end
