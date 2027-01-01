#import "FLInlineTarget.h"
#import <Carbon/Carbon.h>

static const CFIndex prefixLimit = 512;
static const float axTimeout = 0.06;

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

static BOOL excludedIdentifier(id value) {
    if (absent(value)) return NO;
    if (![value isKindOfClass:NSString.class]) return YES;
    NSArray *parts = [value componentsSeparatedByCharactersInSet:NSCharacterSet.alphanumericCharacterSet.invertedSet];
    NSString *identifier = [parts componentsJoinedByString:@""].lowercaseString;
    for (NSString *word in @[@"password", @"passwd", @"passcode", @"securetext", @"onetimecode",
                             @"creditcard", @"apikey", @"secret", @"search", @"addressbar", @"omnibox", @"url"]) {
        if ([identifier containsString:word]) return YES;
    }
    return NO;
}

static BOOL editableEnd(AXUIElementRef field, CFRange *selection, CGRect *frame) {
    NSArray *names = @[NSAccessibilityRoleAttribute, NSAccessibilitySubroleAttribute,
        NSAccessibilityContainsProtectedContentAttribute, NSAccessibilitySelectedTextRangeAttribute,
        NSAccessibilitySelectedTextRangesAttribute, NSAccessibilityNumberOfCharactersAttribute,
        NSAccessibilityPositionAttribute, NSAccessibilitySizeAttribute,
        @"AXTextInputMarkedTextMarkerRange", NSAccessibilityIdentifierAttribute, @"AXDOMIdentifier"];
    CFArrayRef values = NULL;
    if (AXUIElementCopyMultipleAttributeValues(field, (__bridge CFArrayRef)names, 0, &values) != kAXErrorSuccess)
        return NO;
    NSArray *results = CFBridgingRelease(values);
    if (results.count != names.count) return NO;
    NSDictionary *attributes = [NSDictionary dictionaryWithObjects:results forKeys:names];
    id role = attributes[NSAccessibilityRoleAttribute];
    if (![role isEqual:NSAccessibilityTextAreaRole] && ![role isEqual:NSAccessibilityTextFieldRole]) return NO;
    // Plain NSTextField reports an unsupported subrole. Reject specialized or unknown fields.
    id subrole = attributes[NSAccessibilitySubroleAttribute];
    id protected = attributes[NSAccessibilityContainsProtectedContentAttribute];
    if (!absent(subrole) || (!absent(protected) && ![protected isEqual:@NO]) ||
        !absent(attributes[@"AXTextInputMarkedTextMarkerRange"]) ||
        excludedIdentifier(attributes[NSAccessibilityIdentifierAttribute]) ||
        excludedIdentifier(attributes[@"AXDOMIdentifier"])) return NO;
    id ranges = attributes[NSAccessibilitySelectedTextRangesAttribute];
    id count = attributes[NSAccessibilityNumberOfCharactersAttribute];
    if (!readValue(attributes[NSAccessibilitySelectedTextRangeAttribute], kAXValueCFRangeType, selection) || selection->length ||
        selection->location <= 0 || ![count isEqual:@(selection->location)]) return NO;
    CFRange single;
    if (!absent(ranges) && (![ranges isKindOfClass:NSArray.class] || [ranges count] != 1 ||
        !readValue(ranges[0], kAXValueCFRangeType, &single) ||
        single.location != selection->location || single.length)) return NO;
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

static void alignCaret(AXUIElementRef field, NSRect *caret, CFIndex offset, NSString *prefix) {
    // NSTextView can report an empty range one line above its real insertion point.
    // Only correct that exact offset when the last glyph ends at the caret.
    NSRange last = [prefix rangeOfComposedCharacterSequenceAtIndex:prefix.length - 1];
    if ([NSCharacterSet.newlineCharacterSet characterIsMember:[prefix characterAtIndex:last.location]]) return;
    CFRange range = CFRangeMake(offset - (CFIndex)last.length, last.length);
    NSRect glyph;
    if (readValue(forRange(field, kAXBoundsForRangeParameterizedAttribute, range), kAXValueCGRectType, &glyph) &&
        NSWidth(glyph) > 0 && NSHeight(glyph) > 0 && fabs(NSMaxX(glyph) - NSMinX(*caret)) < 1 &&
        fabs(NSMinY(glyph) - NSMaxY(*caret)) < 1) caret->origin.y = NSMinY(glyph);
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
    CFIndex _offset;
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

+ (BOOL)isFocusedField:(AXUIElementRef)source forApp:(NSRunningApplication *)app {
    return focusedSource(app, source) != nil;
}

+ (instancetype)captureForApp:(NSRunningApplication *)app field:(AXUIElementRef)source {
    id focused = focusedSource(app, source);
    if (!focused) return nil;
    AXUIElementRef field = (__bridge AXUIElementRef)focused;
    CFRange selection;
    NSRect bounds, caret;
    if (!editableEnd(field, &selection, &bounds) ||
        !readValue(forRange(field, kAXBoundsForRangeParameterizedAttribute, selection), kAXValueCGRectType, &caret) ||
        !activeApp(app)) return nil;
    CFIndex length = MIN(prefixLimit, selection.location);
    CFRange before = CFRangeMake(selection.location - length, length);
    NSString *text = forRange(field, kAXStringForRangeParameterizedAttribute, before);
    if (![text isKindOfClass:NSString.class] || text.length != (NSUInteger)length ||
        ![text canBeConvertedToEncoding:NSUTF8StringEncoding]) return nil;
    alignCaret(field, &caret, selection.location, text);
    if (!screenRects(&caret, &bounds) ||
        ![self isFocusedField:field forApp:app] || !activeApp(app)) return nil;
    FLInlineTarget *target = [self new];
    target->_app = app;
    target->_field = focused;
    target->_offset = selection.location;
    target->_prefix = [text copy];
    target->_caret = caret;
    target->_bounds = bounds;
    return target;
}

- (BOOL)isField:(AXUIElementRef)field {
    return field && _field && CFEqual((__bridge AXUIElementRef)_field, field);
}

- (BOOL)matchesCurrentFocus {
    FLInlineTarget *now = [FLInlineTarget captureForApp:_app field:(__bridge AXUIElementRef)_field];
    return now && _offset == now->_offset &&
        [_prefix isEqualToString:now.prefix] && NSEqualRects(_caret, now.caret) && NSEqualRects(_bounds, now.bounds);
}

- (FLInsertResult)insertText:(NSString *)text {
    if (!text.length || ![self matchesCurrentFocus]) return FLInsertRejected;
    // A selection formed while retrieving the prefix would make AXSelectedText replace user text.
    AXUIElementRef field = (__bridge AXUIElementRef)_field;
    CFRange selection;
    NSRect bounds;
    if (!editableEnd(field, &selection, &bounds) || selection.location != _offset || !activeApp(_app)) return FLInsertRejected;
    AXError result = AXUIElementSetAttributeValue(field, kAXSelectedTextAttribute, (__bridge CFStringRef)text);
    return result == kAXErrorSuccess ? FLInsertSuccess : FLInsertUncertain;
}

- (FLInlineTarget *)afterInserting:(NSString *)text {
    if (!text.length) return nil;
    FLInlineTarget *now = [FLInlineTarget captureForApp:_app field:(__bridge AXUIElementRef)_field];
    if (!now || now->_offset < _offset ||
        (NSUInteger)(now->_offset - _offset) != text.length) return nil;
    NSString *expected = [_prefix stringByAppendingString:text];
    if (expected.length > (NSUInteger)prefixLimit)
        expected = [expected substringFromIndex:expected.length - prefixLimit];
    return [expected isEqualToString:now.prefix] ? now : nil;
}
@end
