#import <Cocoa/Cocoa.h>

NSFont *FLFont(CGFloat baseSize, NSFontWeight weight);

NSColor *FLContrastInk(NSColor *fill);

@interface FLChoice : NSControl
@property(nonatomic, readonly) NSInteger selectedSegment;
- (NSSize)arrangeForWidth:(CGFloat)width joined:(BOOL)joined compact:(BOOL)compact
                      ink:(NSColor *)ink muted:(NSColor *)muted primary:(NSColor *)primary surface:(NSColor *)surface;
+ (void)restoreFrom:(NSView *)previous to:(NSView *)current focus:(NSResponder *)focus;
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
