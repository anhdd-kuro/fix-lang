#import <Foundation/Foundation.h>

@interface FLInlineInference : NSObject
// inline-apple-status: available, modelNotReady, appleIntelligenceNotEnabled,
// deviceNotEligible, requiresMacOS26, adapterUnavailable or unavailable.
+ (NSString *)onDeviceStatus;
+ (BOOL)onDeviceAvailable;
- (BOOL)start:(NSString *)operation payload:(NSString *)value reply:(void (^)(NSString *))reply;
- (void)cancel;
@end
