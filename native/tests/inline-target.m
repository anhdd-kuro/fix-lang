#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>
#include <assert.h>

// Synthetic field and two displays. Never query or write to an actual focused app.
static NSRunningApplication *app;
static BOOL secure, fixtureWritable = YES, switched, selectDuringRead;
static pid_t fixturePID;
static NSString *field = @"first", *document;
static NSInteger reads, writes;
static AXError writeResult;
static NSMutableDictionary *attributes;
static CGRect caret, glyph;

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

static void edit(NSString *text) {
    document = text;
    attributes[NSAccessibilityNumberOfCharactersAttribute] = @(text.length);
    attributes[NSAccessibilitySelectedTextRangeAttribute] = rangeValue(text.length, 0);
    attributes[NSAccessibilitySelectedTextRangesAttribute] = @[rangeValue(text.length, 0)];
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

static AXError rangeAttribute(CFStringRef name, AXValueRef parameter, CFTypeRef *output) {
    CFRange range;
    assert(AXValueGetValue(parameter, kAXValueCFRangeType, &range));
    assert((NSUInteger)(range.location + range.length) == document.length);
    if (CFEqual(name, kAXBoundsForRangeParameterizedAttribute)) {
        if (range.length) {
            NSRange last = [document rangeOfComposedCharacterSequenceAtIndex:document.length - 1];
            assert((NSUInteger)range.length == last.length);
        }
        *output = AXValueCreate(kAXValueCGRectType, range.length ? &glyph : &caret);
    } else {
        assert(CFEqual(name, kAXStringForRangeParameterizedAttribute) && range.length <= 512);
        reads++;
        *output = CFBridgingRetain([document substringFromIndex:range.location]);
        if (selectDuringRead) attributes[NSAccessibilitySelectedTextRangeAttribute] = rangeValue(1, 4);
    }
    return kAXErrorSuccess;
}

static AXError setText(AXUIElementRef element, CFStringRef name, CFTypeRef text) {
    assert(CFEqual(element, (__bridge CFTypeRef)field) && CFEqual(name, kAXSelectedTextAttribute));
    writes++;
    edit([document stringByAppendingString:(__bridge NSString *)text]);
    return writeResult;
}

#define NSWorkspace Fixture
#define NSScreen Fixture
#define IsSecureEventInputEnabled() secure
#define AXUIElementCreateApplication(process) ((AXUIElementRef)CFRetain(CFSTR("owner")))
#define AXUIElementGetTypeID() CFStringGetTypeID()
#define AXUIElementGetPid(element, result) (*(result) = fixturePID, kAXErrorSuccess)
#define AXUIElementSetMessagingTimeout(element, timeout) ((element) && (timeout) > 0 ? kAXErrorSuccess : kAXErrorFailure)
#define AXUIElementCopyAttributeValue(element, name, result) ((void)(element), *(result) = CFBridgingRetain(field), kAXErrorSuccess)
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
    NSInteger previousReads = reads;
    for (id subrole in @[NSAccessibilitySecureTextFieldSubrole, NSAccessibilitySearchFieldSubrole,
                         @"AXURLField", @"AXUnknown", axError(kAXErrorCannotComplete)]) {
        attributes[NSAccessibilitySubroleAttribute] = subrole;
        assert(![target insertText:@"bad"]);
    }
    attributes[NSAccessibilitySubroleAttribute] = unsupported;
    attributes[NSAccessibilityContainsProtectedContentAttribute] = axError(kAXErrorCannotComplete);
    assert(![target insertText:@"bad"]);
    attributes[NSAccessibilityContainsProtectedContentAttribute] = @NO;
    for (NSString *identifier in @[@"loginPassword", @"address-bar", @"searchBox"]) {
        attributes[@"AXDOMIdentifier"] = identifier;
        assert(![target insertText:@"bad"]);
    }
    assert(reads == previousReads && !writes);
    attributes[@"AXDOMIdentifier"] = @"chat-input";
    assert([target insertText:@" bạn"] == FLInsertSuccess && [document isEqual:@"Xin chào bạn"]);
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
        reads = 0;
        secure = YES;
        assert(![target insertText:@"bad"]);
        secure = NO;
        switched = YES;
        assert(![target insertText:@"bad"]);
        switched = NO;
        fixtureWritable = NO;
        assert(![target insertText:@"bad"]);
        fixtureWritable = YES;
        fixturePID++;
        assert(![target insertText:@"bad"]);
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
        assert(![target insertText:@"bad"] && !reads);
        field = @"first";
        selectDuringRead = YES;
        assert(![target insertText:@"bad"] && !writes);
        selectDuringRead = NO;
        edit(@"Xin chào".uppercaseString);
        assert(![target insertText:@"bad"] && !writes);
        edit([@"x" stringByPaddingToLength:620 withString:@"a" startingAtIndex:0]);
        target = capture();
        assert(target.prefix.length == 512 && ![target.prefix hasPrefix:@"x"]);
        assert([target insertText:@" 👋"] && writes == 1);
        assert(![target insertText:@" 👋"] && writes == 1);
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
        assert([capture() insertText:@"!"] == FLInsertUncertain && writes == 2 && [document isEqual:@"Xin chào bạn!"]);
    }
    return 0;
}
