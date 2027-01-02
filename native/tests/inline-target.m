#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>
#include <assert.h>

// Synthetic field and two displays. Never query or write to an actual focused app.
static NSRunningApplication *app;
static BOOL secure, fixtureWritable = YES, switched, selectDuringRead;
static pid_t fixturePID;
static NSString *field = @"first", *document;
static NSInteger reads, writes;
static NSUInteger offset;
static BOOL fallback;
static AXError writeResult;
static NSMutableDictionary *attributes;
static CGRect caret, glyph, marker;

@interface Fixture : NSObject
@property NSRect frame;
@end
@implementation Fixture
+ (instancetype)sharedWorkspace { return [self new]; }
- (BOOL)isTerminated { return NO; }
- (pid_t)processIdentifier { return 42; }
- (NSRunningApplication *)frontmostApplication { return switched ? nil : app; }
+ (NSArray *)screens {
    Fixture *primary = [self new], *other = [self new];
    primary.frame = NSMakeRect(0, 0, 800, 600);
    other.frame = NSMakeRect(-800, 100, 800, 600);
    return @[primary, other];
}
- (NSRect)visibleFrame { return self.frame; }
@end

static id rangeValue(CFIndex location, CFIndex length) {
    CFRange range = CFRangeMake(location, length);
    return CFBridgingRelease(AXValueCreate(kAXValueCFRangeType, &range));
}

static void moveCaret(NSUInteger location) {
    offset = location;
    attributes[NSAccessibilitySelectedTextRangeAttribute] = rangeValue(offset, 0);
    attributes[NSAccessibilitySelectedTextRangesAttribute] = @[rangeValue(offset, 0)];
}

static void edit(NSString *text) {
    document = text;
    attributes[NSAccessibilityNumberOfCharactersAttribute] = @(text.length);
    moveCaret(text.length);
}

static AXError copyAttributes(CFArrayRef names, CFArrayRef *output) {
    NSMutableArray *values = [NSMutableArray array];
    for (NSString *name in (__bridge NSArray *)names) {
        assert(![name isEqual:NSAccessibilityValueAttribute]);
        [values addObject:attributes[name] ?: NSNull.null];
    }
    *output = CFBridgingRetain(values);
    return kAXErrorSuccess;
}

static AXError rangeAttribute(CFStringRef name, CFTypeRef parameter, CFTypeRef *output) {
    if (CFEqual(name, CFSTR("AXBoundsForTextMarkerRange"))) {
        assert(CFEqual(parameter, CFSTR("marker")));
        if (!marker.size.height) return kAXErrorNoValue;
        *output = AXValueCreate(kAXValueCGRectType, &marker);
        return kAXErrorSuccess;
    }
    CFRange range;
    assert(AXValueGetValue((AXValueRef)parameter, kAXValueCFRangeType, &range));
    NSUInteger end = range.location + range.length;
    assert(end <= document.length);
    if (CFEqual(name, kAXBoundsForRangeParameterizedAttribute)) {
        if (!range.length && fallback) return kAXErrorNoValue;
        CGRect rect = range.length ? glyph : caret;
        if (end < offset) rect.origin.x -= rect.size.width;
        *output = AXValueCreate(kAXValueCGRectType, &rect);
    } else {
        if (fallback && CFEqual(name, kAXStringForRangeParameterizedAttribute)) return kAXErrorAttributeUnsupported;
        assert(CFEqual(name, fallback ? kAXAttributedStringForRangeParameterizedAttribute : kAXStringForRangeParameterizedAttribute));
        if ((NSUInteger)range.location == offset) assert(range.length <= 160);
        else assert(end == offset && range.length <= 512);
        reads++;
        NSString *text = [document substringWithRange:NSMakeRange(range.location, range.length)];
        if (fallback) *output = CFBridgingRetain([[NSAttributedString alloc] initWithString:text]);
        else *output = CFBridgingRetain(text);
        if (selectDuringRead) attributes[NSAccessibilitySelectedTextRangeAttribute] = rangeValue(1, 4);
    }
    return kAXErrorSuccess;
}

static AXError setText(AXUIElementRef element, CFStringRef name, CFTypeRef text) {
    assert(CFEqual(element, (__bridge CFTypeRef)field) && CFEqual(name, kAXSelectedTextAttribute));
    writes++;
    NSString *part = (__bridge NSString *)text;
    NSUInteger next = offset + part.length;
    edit([document stringByReplacingCharactersInRange:NSMakeRange(offset, 0) withString:part]);
    moveCaret(next);
    return writeResult;
}

static int posted;
static void postKey(pid_t pid, CGEventRef key) {
    assert(pid == fixturePID && !CGEventGetFlags(key));
    assert(CGEventGetType(key) == (posted ? kCGEventKeyUp : kCGEventKeyDown));
    UniChar chars[32];
    UniCharCount n;
    CGEventKeyboardGetUnicodeString(key, 32, &n, chars);
    assert([[NSString stringWithCharacters:chars length:n] isEqual:@" bạn"]);
    posted++;
}
#define CGEventPostToPid postKey
#define NSWorkspace Fixture
#define NSScreen Fixture
#define IsSecureEventInputEnabled() secure
#define AXUIElementCreateApplication(process) ((AXUIElementRef)CFRetain(CFSTR("owner")))
#define AXUIElementGetTypeID() CFStringGetTypeID()
#define AXUIElementGetPid(element, result) (*(result) = fixturePID, kAXErrorSuccess)
#define AXUIElementSetMessagingTimeout(element, timeout) ((element) && (timeout) > 0 ? kAXErrorSuccess : kAXErrorFailure)
#define AXUIElementCopyAttributeValue(element, name, result) ((void)(element), *(result) = CFEqual(name, CFSTR("AXSelectedTextMarkerRange")) ? CFRetain(CFSTR("marker")) : CFBridgingRetain(field), kAXErrorSuccess)
#define AXUIElementCopyMultipleAttributeValues(element, names, options, result) copyAttributes(names, result)
#define AXUIElementIsAttributeSettable(element, name, result) ((void)(element), *(result) = fixtureWritable, kAXErrorSuccess)
#define AXUIElementCopyParameterizedAttributeValue(element, name, param, result) ((void)(element), rangeAttribute(name, param, result))
#define AXUIElementSetAttributeValue setText
#import "../FLInlineTarget.m"

static id axError(AXError error) {
    return CFBridgingRelease(AXValueCreate(kAXValueAXErrorType, &error));
}

static FLInlineTarget *capture(void) {
    return [FLInlineTarget captureForApp:app field:(AXUIElementRef)CFSTR("first")];
}

static void checkTextFields(void) {
    attributes[NSAccessibilityRoleAttribute] = NSAccessibilityTextFieldRole;
    id unsupported = axError(kAXErrorAttributeUnsupported);
    attributes[NSAccessibilitySubroleAttribute] = unsupported;
    attributes[NSAccessibilitySelectedTextRangesAttribute] = unsupported;
    attributes[NSAccessibilityContainsProtectedContentAttribute] = unsupported;
    FLInlineTarget *target = capture();
    assert([target.prefix isEqual:document]);
    attributes[@"AXIdentifier"] = axError(kAXErrorFailure);
    attributes[@"AXDescription"] = axError(kAXErrorFailure);
    assert(!capture());
    attributes[NSAccessibilityRoleAttribute] = NSAccessibilityTextAreaRole;
    assert(capture());
    attributes[@"AXTitle"] = @"password";
    assert(!capture());
    [attributes removeObjectForKey:@"AXTitle"];
    attributes[@"AXDescription"] = axError(kAXErrorCannotComplete);
    assert(!capture());
    [attributes removeObjectForKey:@"AXIdentifier"];
    [attributes removeObjectForKey:@"AXDescription"];
    attributes[NSAccessibilityRoleAttribute] = NSAccessibilityTextFieldRole;
    NSInteger previousReads = reads;
    for (id subrole in @[NSAccessibilitySecureTextFieldSubrole, NSAccessibilitySearchFieldSubrole,
                         @"AXURLField", @"AXUnknown", axError(kAXErrorCannotComplete)]) {
        attributes[NSAccessibilitySubroleAttribute] = subrole;
        assert(![target insertText:@"bad" chromium:NO]);
    }
    attributes[NSAccessibilitySubroleAttribute] = unsupported;
    attributes[NSAccessibilityContainsProtectedContentAttribute] = axError(kAXErrorCannotComplete);
    assert(![target insertText:@"bad" chromium:NO]);
    attributes[NSAccessibilityContainsProtectedContentAttribute] = @NO;
    for (NSString *key in @[@"AXTitle", @"AXDescription", @"AXPlaceholderValue", @"AXDOMIdentifier", @"AXIdentifier"]) {
        for (id label in @[@"loginPassword", @"pass-code", @"address-bar", @"searchBox", @"cc-number", @"Enter CVV",
                           @"payment_cvc", @"OTPField", @"loginPin", @"PIN", @"One time code",
                           @"URLField", @"web URL", @"clientSecret", @"secret-key", @"Search",
                           @"searchbox", @"SearchField", @"APIKey", @"creditCardNumber", @"security code",
                           @"ここで検索する", @"カード番号", @"暗証番号", axError(kAXErrorCannotComplete)]) {
            attributes[key] = label;
            NSRange tail;
            assert(![FLInlineTarget readTailRange:&tail field:(AXUIElementRef)CFSTR("first") forApp:app]);
            assert(![target insertText:@"bad" chromium:NO]);
        }
        for (NSString *label in @[@"shipping instructions", @"Message #user-research", @"Write your letter",
                                  @"your last message", @"secretary", @"curl", @"API public key", @"my address barn"]) {
            attributes[key] = label;
            NSRange tail;
            assert([FLInlineTarget readTailRange:&tail field:(AXUIElementRef)CFSTR("first") forApp:app]);
        }
    }
    assert(reads == previousReads && !writes);
    attributes[@"AXDOMIdentifier"] = @"chat-input";
    assert([target insertText:@" bạn" chromium:NO] == FLInsertSuccess && [document isEqual:@"Xin chào bạn"]);
}

static FLInlineTarget *midline(void) {
    return [FLInlineTarget captureForApp:app field:(AXUIElementRef)CFSTR("first") midline:YES];
}

static void checkMidline(void) {
    writeResult = kAXErrorSuccess;
    writes = reads = 0;
    edit(@"Hello world");
    moveCaret(5);
    NSRange tail;
    assert([FLInlineTarget readTailRange:&tail field:(AXUIElementRef)CFSTR("first") forApp:app]);
    assert(tail.location == 5 && NSMaxRange(tail) == document.length);
    moveCaret(0);
    assert([FLInlineTarget readTailRange:&tail field:(AXUIElementRef)CFSTR("first") forApp:app]);
    assert(!tail.location && tail.length == document.length && !midline());
    moveCaret(5);
    assert(!capture() && !reads);
    FLInlineTarget *target = midline();
    assert([target.prefix isEqual:@"Hello"] && [target.suffix isEqual:@" world"]);
    edit(@"Hello there");
    moveCaret(5);
    assert(![target matchesCurrentFocus] && ![target insertText:@"bad" chromium:NO] && !writes);
    edit(@"Hello world");
    moveCaret(5);
    selectDuringRead = YES;
    assert(![target insertText:@"bad" chromium:NO] && !writes);
    selectDuringRead = NO;
    moveCaret(5);
    assert([target insertText:@" 👋" chromium:NO] == FLInsertSuccess);
    assert(writes == 1 && [document isEqual:@"Hello 👋 world"] && offset == @"Hello 👋".length);
    assert([[[target afterInserting:@" 👋"] suffix] isEqual:@" world"]);
    edit(@"Hello 👋 there");
    moveCaret(@"Hello 👋".length);
    assert(![target afterInserting:@" 👋"]);
    edit([@"Hello" stringByPaddingToLength:220 withString:@"x" startingAtIndex:0]);
    moveCaret(5);
    target = midline();
    assert(target.suffix.length == 160);
    edit([document stringByAppendingString:@"!"]);
    moveCaret(5);
    assert(![target matchesCurrentFocus]);
}

static void checkWebEditor(void) {
    edit(@"Example");
    reads = 0;
    attributes[NSAccessibilityRoleAttribute] = NSAccessibilityGroupRole;
    attributes[NSAccessibilitySubroleAttribute] = @"AXContentEditable";
    assert(!capture() && !reads);
    attributes[@"AXEditable"] = @YES;
    attributes[NSAccessibilitySelectedTextRangeAttribute] = axError(kAXErrorAttributeUnsupported);
    fallback = YES;
    assert([FLInlineTarget isEditableField:(AXUIElementRef)CFSTR("first") forApp:app]);
    FLInlineTarget *target = capture();
    assert([target.prefix isEqual:document] && NSEqualRects(target.caret, NSMakeRect(-250, 652, 0, 18)));
    reads = 0;
    for (NSString *key in @[@"AXMarkedTextRange", @"AXEnabled", @"AXEditable"]) {
        attributes[key] = @NO;
        assert(!capture() && !reads);
        attributes[key] = [key isEqual:@"AXEditable"] ? @YES : nil;
    }
    attributes[NSAccessibilitySelectedTextRangeAttribute] = axError(kAXErrorCannotComplete);
    assert(!capture() && !reads);
    attributes[NSAccessibilitySelectedTextRangeAttribute] = nil;
    attributes[NSAccessibilitySelectedTextRangesAttribute] = @[rangeValue(1, 0), rangeValue(2, 0)];
    assert(!capture() && !reads);
}

int main(void) {
    @autoreleasepool {
        app = (NSRunningApplication *)[Fixture new];
        fixturePID = app.processIdentifier;
        CGPoint origin = CGPointMake(-300, -70);
        CGSize size = CGSizeMake(300, 200);
        caret = CGRectMake(-250, -88, 0, 18);
        glyph = CGRectMake(-258, -70, 8, 18);
        attributes = [@{NSAccessibilityRoleAttribute: NSAccessibilityTextAreaRole,
            NSAccessibilityPositionAttribute: CFBridgingRelease(AXValueCreate(kAXValueCGPointType, &origin)),
            NSAccessibilitySizeAttribute: CFBridgingRelease(AXValueCreate(kAXValueCGSizeType, &size))} mutableCopy];
        edit(@"Xin chào");
        assert(![FLInlineTarget captureForApp:app field:(AXUIElementRef)CFSTR("second")] && !reads);
        assert([FLInlineTarget isFocusedField:(AXUIElementRef)CFSTR("first") forApp:app]);
        assert(![FLInlineTarget isFocusedField:(AXUIElementRef)CFSTR("second") forApp:app]);
        switched = YES;
        assert(![FLInlineTarget isFocusedField:(AXUIElementRef)CFSTR("first") forApp:app] && !reads);
        switched = NO;
        FLInlineTarget *target = capture();
        assert([target.prefix isEqual:document] && [target matchesCurrentFocus]);
        assert([target isField:(AXUIElementRef)CFSTR("first")]);
        assert(![target isField:(AXUIElementRef)CFSTR("second")]);
        assert(NSEqualRects(target.caret, NSMakeRect(-250, 652, 0, 18)));
        assert(NSEqualRects(target.bounds, NSMakeRect(-300, 470, 300, 200)));
        caret.origin.y = -70;
        assert([target matchesCurrentFocus]);
        caret.origin.y = -52;
        assert(![target matchesCurrentFocus]);
        caret.origin.y = -70;
        CGRect savedCaret = caret, savedGlyph = glyph;
        caret = glyph = CGRectZero;
        assert(!capture());
        marker = savedCaret;
        FLInlineTarget *web = capture();
        assert(web && [web matchesCurrentFocus]);
        assert([web insertText:@" bạn" chromium:YES] == FLInsertSuccess && posted == 2);
        assert([web insertText:@"bad\n" chromium:YES] == FLInsertRejected && posted == 2);
        selectDuringRead = YES;
        assert([web insertText:@"bad" chromium:YES] == FLInsertRejected && posted == 2);
        selectDuringRead = NO;
        moveCaret(document.length);
        marker.origin.x += 12;
        assert([web insertText:@" bạn" chromium:YES] == FLInsertRejected && posted == 2);
        assert(![target matchesCurrentFocus]);
        marker.origin.x = 400;
        assert(!capture());
        marker = CGRectZero;
        caret = savedCaret;
        glyph = savedGlyph;
        reads = 0;
        secure = YES;
        assert(![target insertText:@"bad" chromium:NO]);
        secure = NO;
        switched = YES;
        assert(![target insertText:@"bad" chromium:NO]);
        switched = NO;
        fixtureWritable = NO;
        assert(![target insertText:@"bad" chromium:NO]);
        fixtureWritable = YES;
        fixturePID++;
        assert(![target insertText:@"bad" chromium:NO]);
        fixturePID--;
        NSDictionary *invalid = @{NSAccessibilityRoleAttribute: NSAccessibilityStaticTextRole,
            NSAccessibilitySubroleAttribute: NSAccessibilitySecureTextFieldSubrole,
            NSAccessibilityContainsProtectedContentAttribute: @YES,
            NSAccessibilitySelectedTextRangeAttribute: rangeValue(2, 1),
            NSAccessibilitySelectedTextRangesAttribute: @[rangeValue(8, 0), rangeValue(2, 0)],
            NSAccessibilityNumberOfCharactersAttribute: @12,
            @"AXTextInputMarkedTextMarkerRange": @YES};
        for (NSString *key in invalid) {
            id previous = attributes[key];
            attributes[key] = invalid[key];
            assert(!capture());
            attributes[key] = previous;
        }
        assert(!reads && !writes);
        field = @"second";
        assert(![target insertText:@"bad" chromium:NO] && !reads);
        field = @"first";
        selectDuringRead = YES;
        assert(![target insertText:@"bad" chromium:NO] && !writes);
        selectDuringRead = NO;
        edit(@"Xin chào".uppercaseString);
        assert(![target insertText:@"bad" chromium:NO] && !writes);
        edit([@"x" stringByPaddingToLength:620 withString:@"a" startingAtIndex:0]);
        target = capture();
        assert(target.prefix.length == 512 && ![target.prefix hasPrefix:@"x"]);
        assert([target insertText:@" 👋" chromium:NO] && writes == 1);
        assert(![target insertText:@" 👋" chromium:NO] && writes == 1);
        assert(![target afterInserting:@" xx"]);
        FLInlineTarget *next = [target afterInserting:@" 👋"];
        assert(next.prefix.length == 512 && [next.prefix hasSuffix:@" 👋"]);
        field = @"second";
        assert(![target afterInserting:@" 👋"]);
        field = @"first";
        writes = 0;
        edit(@"Xin chào");
        checkTextFields();
        writeResult = kAXErrorCannotComplete;
        assert([capture() insertText:@"!" chromium:NO] == FLInsertUncertain && writes == 2 && [document isEqual:@"Xin chào bạn!"]);
        checkMidline();
        checkWebEditor();
    }
    return 0;
}
