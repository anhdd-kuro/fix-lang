#import <Cocoa/Cocoa.h>

NSFont *FLFont(CGFloat baseSize, NSFontWeight weight);

@interface FLChoice : NSSegmentedControl
@property(nonatomic, copy) NSArray<NSString *> *values;
+ (instancetype)choiceWithLabels:(NSArray<NSString *> *)labels
                          values:(NSArray<NSString *> *)values
                        selected:(NSString *)selected
                          target:(id)target
                          action:(SEL)action;
@end

@interface FLEffortCell : NSSliderCell
@property(nonatomic, strong) NSColor *track;
@property(nonatomic, strong) NSColor *tint;
@property(nonatomic, strong) NSColor *background;
@end
