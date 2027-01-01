#import <Cocoa/Cocoa.h>

@interface FLChoice : NSSegmentedControl
@property(nonatomic, copy) NSArray<NSString *> *values;
+ (instancetype)choiceWithLabels:(NSArray<NSString *> *)labels
                          values:(NSArray<NSString *> *)values
                        selected:(NSString *)selected
                          target:(id)target
                          action:(SEL)action;
@end
