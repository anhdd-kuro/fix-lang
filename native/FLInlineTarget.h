#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

BOOL FLValidSuggestionText(NSString *text);

typedef NS_ENUM(NSInteger, FLInsertResult) {
    FLInsertRejected,
    FLInsertUncertain,
    FLInsertSuccess
};

@interface FLInlineTarget : NSObject
@property(nonatomic, readonly, copy) NSString *prefix;
@property(nonatomic, readonly, copy) NSString *suffix;
@property(nonatomic, readonly) NSRect caret;
@property(nonatomic, readonly) NSRect bounds;

// The range from the caret to the end, without reading any document text.
+ (BOOL)readTailRange:(NSRange *)range field:(AXUIElementRef)source forApp:(NSRunningApplication *)app;
+ (BOOL)isEditableField:(AXUIElementRef)source forApp:(NSRunningApplication *)app;
+ (BOOL)isFocusedField:(AXUIElementRef)source forApp:(NSRunningApplication *)app;
+ (nullable instancetype)captureForApp:(NSRunningApplication *)app field:(AXUIElementRef)source;
+ (nullable instancetype)captureForApp:(NSRunningApplication *)app field:(AXUIElementRef)source midline:(BOOL)midline;
- (BOOL)isField:(AXUIElementRef)field;
- (BOOL)matchesCurrentFocus;
- (FLInsertResult)insertText:(NSString *)text chromium:(BOOL)chromium;
- (nullable FLInlineTarget *)afterInserting:(NSString *)text;
@end

NS_ASSUME_NONNULL_END
