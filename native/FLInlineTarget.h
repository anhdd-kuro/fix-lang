#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, FLInsertResult) {
    FLInsertRejected,
    FLInsertUncertain,
    FLInsertSuccess
};

@interface FLInlineTarget : NSObject
@property(nonatomic, readonly, copy) NSString *prefix;
@property(nonatomic, readonly) NSRect caret;
@property(nonatomic, readonly) NSRect bounds;

+ (BOOL)isFocusedField:(AXUIElementRef)source forApp:(NSRunningApplication *)app;
+ (nullable instancetype)captureForApp:(NSRunningApplication *)app field:(AXUIElementRef)source;
- (BOOL)isField:(AXUIElementRef)field;
- (BOOL)matchesCurrentFocus;
- (FLInsertResult)insertText:(NSString *)text;
- (nullable FLInlineTarget *)afterInserting:(NSString *)text;
@end

NS_ASSUME_NONNULL_END
