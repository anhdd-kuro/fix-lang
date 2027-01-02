#import <Cocoa/Cocoa.h>

@interface FLInlineContext : NSObject
+ (void)collectForApp:(NSRunningApplication *)app field:(AXUIElementRef)field options:(NSDictionary *)options
           completion:(void (^)(NSDictionary<NSString *, NSString *> *))completion;
+ (void)recordAccepted:(NSString *)text bundle:(NSString *)bundle;
+ (void)clear;
+ (NSString *)clipboardPermission:(BOOL)request;
+ (NSString *)screenPermission:(BOOL)request;
@end
