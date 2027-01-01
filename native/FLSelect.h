#import <Cocoa/Cocoa.h>

NSArray<NSString *> *FLModelLabels(NSArray<NSString *> *values);

@interface FLSelect : NSButton
+ (BOOL)isPickerPanel:(NSWindow *)window;
@property(nonatomic, readonly) NSString *selectedValue;
@property(nonatomic, copy) NSString *placeholder;
+ (instancetype)selectWithLabels:(NSArray<NSString *> *)labels
                          values:(NSArray<NSString *> *)values
                        selected:(NSString *)selected
                      background:(NSColor *)background
                             ink:(NSColor *)ink
                          primary:(NSColor *)primary
                        japanese:(BOOL)japanese
                          target:(id)target
                          action:(SEL)action;
@end
