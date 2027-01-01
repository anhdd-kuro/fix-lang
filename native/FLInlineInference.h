#import <Foundation/Foundation.h>

@interface FLInlineInference : NSObject
+ (BOOL)onDeviceAvailable;
- (BOOL)start:(NSString *)operation payload:(NSString *)value reply:(void (^)(NSString *))reply;
- (void)cancel;
@end
