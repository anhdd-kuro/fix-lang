#import "segments.h"
#import "BloodPalette.h"
#import <QuartzCore/QuartzCore.h>

NSColor *FLContrastInk(NSColor *fill) {
    NSColor *rgb = [fill colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    CGFloat (^linear)(CGFloat) = ^CGFloat(CGFloat c) { return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4); };
    CGFloat luminance = 0.2126 * linear(rgb.redComponent) + 0.7152 * linear(rgb.greenComponent) + 0.0722 * linear(rgb.blueComponent);
    return luminance > 0.179 ? NSColor.blackColor : NSColor.whiteColor;
}

@interface FLChoiceItem : NSButton
@property NSColor *ink;
@property NSColor *muted;
@property NSColor *chosenInk;
@property BOOL hovered;
@end

@interface FLChoice ()
@property NSArray<FLChoiceItem *> *items;
@property NSView *thumb;
@property BOOL joined;
- (void)pick:(FLChoiceItem *)sender;
@end

@implementation FLChoiceItem
- (void)mouseEntered:(NSEvent *)event { self.hovered = YES; self.needsDisplay = YES; }
- (void)mouseExited:(NSEvent *)event { self.hovered = NO; self.needsDisplay = YES; }
- (void)resetCursorRects {
    if (self.enabled) [self addCursorRect:self.bounds cursor:NSCursor.pointingHandCursor];
}
- (void)keyDown:(NSEvent *)event {
    FLChoice *choice = self.target;
    NSInteger delta = 0;
    if (!event.charactersIgnoringModifiers.length) { [super keyDown:event]; return; }
    switch ([event.charactersIgnoringModifiers characterAtIndex:0]) {
        case NSLeftArrowFunctionKey: case NSUpArrowFunctionKey: delta = -1; break;
        case NSRightArrowFunctionKey: case NSDownArrowFunctionKey: delta = 1; break;
        case '\r': [self performClick:nil]; return;
        default: [super keyDown:event]; return;
    }
    NSInteger count = choice.items.count;
    if (self.enabled) [choice pick:choice.items[(self.tag + delta + count) % count]];
}
- (void)drawRect:(NSRect)dirty {
    BOOL chosen = self.state == NSControlStateValueOn;
    BOOL hover = self.enabled && (self.hovered || self.highlighted);
    if (hover && !chosen) {
        [[self.ink colorWithAlphaComponent:self.highlighted ? 0.13 : 0.075] setFill];
        [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:6 yRadius:6] fill];
    }
    NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
    style.alignment = NSTextAlignmentCenter;
    style.lineBreakMode = NSLineBreakByTruncatingTail;
    NSDictionary *attrs = @{NSFontAttributeName:self.font, NSParagraphStyleAttributeName:style,
        NSForegroundColorAttributeName:chosen ? self.chosenInk : hover ? self.ink : self.muted};
    CGFloat height = ceil([self.title sizeWithAttributes:attrs].height);
    [self.title drawInRect:NSMakeRect(3, floor((NSHeight(self.bounds)-height)/2), NSWidth(self.bounds)-6, height)
            withAttributes:attrs];
}
@end

@implementation FLChoice
- (BOOL)isFlipped { return YES; }

+ (instancetype)choiceWithLabels:(NSArray<NSString *> *)labels values:(NSArray<NSString *> *)values
                        selected:(NSString *)selected target:(id)target action:(SEL)action {
    FLChoice *choice = [[self alloc] initWithFrame:NSZeroRect];
    choice.target = target;
    choice.action = action;
    choice.values = values;
    choice.accessibilityRole = NSAccessibilityRadioGroupRole;
    NSUInteger index = [values indexOfObject:selected];
    choice->_selectedSegment = index == NSNotFound ? -1 : (NSInteger)index;
    choice.wantsLayer = YES;
    choice.thumb = [[NSView alloc] initWithFrame:NSZeroRect];
    choice.thumb.wantsLayer = YES;
    choice.thumb.layer.cornerRadius = 6;
    [choice addSubview:choice.thumb];
    NSMutableArray *items = [NSMutableArray array];
    for (NSString *label in labels) {
        FLChoiceItem *item = [[FLChoiceItem alloc] initWithFrame:NSZeroRect];
        item.title = label;
        item.tag = items.count;
        item.bordered = NO;
        item.target = choice;
        item.action = @selector(pick:);
        item.accessibilityRole = NSAccessibilityRadioButtonRole;
        item.accessibilityLabel = label;
        item.state = item.tag == choice.selectedSegment;
        [item addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
            options:NSTrackingInVisibleRect | NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways
            owner:item userInfo:nil]];
        [items addObject:item];
        [choice addSubview:item];
    }
    choice.items = items;
    return choice;
}

- (void)pick:(FLChoiceItem *)sender {
    if (!self.enabled || sender.tag == self.selectedSegment) return;
    NSInteger previous = _selectedSegment;
    _selectedSegment = sender.tag;
    [self sendAction:self.action to:self.target];
    _selectedSegment = previous;
}
- (void)setEnabled:(BOOL)enabled {
    [super setEnabled:enabled];
    self.alphaValue = enabled ? 1 : 0.55;
    for (FLChoiceItem *item in self.items) item.enabled = enabled;
}

- (NSSize)arrangeForWidth:(CGFloat)width joined:(BOOL)joined compact:(BOOL)compact
                      ink:(NSColor *)ink muted:(NSColor *)muted primary:(NSColor *)primary surface:(NSColor *)surface {
    self.joined = joined;
    CGFloat inset = joined ? 4 : 0, gap = 4, height = compact ? 24 : 28;
    self.layer.cornerRadius = 9;
    NSColor *track = FLIsBlood(primary) ? FLBloodContainer() : [surface blendedColorWithFraction:0.07 ofColor:ink];
    self.layer.backgroundColor = (joined ? track : NSColor.clearColor).CGColor;
    if (joined && FLIsBlood(primary)) FLBloodBorder(self);
    self.thumb.layer.backgroundColor = primary.CGColor;
    self.thumb.hidden = self.selectedSegment < 0;
    CGFloat x = inset, y = inset;
    CGFloat stride = (width - inset * 2 + gap) / MAX(1, self.items.count);
    for (FLChoiceItem *item in self.items) {
        item.ink = ink;
        item.muted = muted;
        item.chosenInk = FLContrastInk(primary);
        item.font = FLFont(compact ? 12 : 13, NSFontWeightMedium);
        CGFloat length = ceil([item.title sizeWithAttributes:@{NSFontAttributeName:item.font}].width) + (compact ? 16 : 22);
        if (joined) {
            x = inset + round(item.tag * stride);
            length = inset + round((item.tag + 1) * stride) - x - gap;
        } else {
            length = MIN(length, width);
            if (x + length > width) { x = 0; y += height + gap; }
        }
        item.frame = NSMakeRect(x, y, length, height);
        if (item.state) self.thumb.frame = item.frame;
        x += length + gap;
    }
    return NSMakeSize(joined || y > 0 ? width : MAX(0, x - gap), y + height + inset);
}

// Dashboard widgets own their ID, while tray controls carry it directly.
static NSString *focusIdentifier(NSView *view) {
    for (; view; view = view.superview) {
        if (view.identifier.length) return view.identifier;
    }
    return nil;
}

// Blood replaces the view tree after committing an event. Animate only a committed change.
+ (BOOL)restoreFrom:(NSView *)previous to:(NSView *)current focus:(NSResponder *)focus {
    if (!previous || !current) return NO;
    BOOL restored = NO;
    NSView *active = [focus isKindOfClass:NSControl.class] || [focus isKindOfClass:NSTextView.class] ? (NSView *)focus : nil;
    NSString *identifier = [active isDescendantOf:previous] ? focusIdentifier(active) : nil;
    NSMutableDictionary *prior = [NSMutableDictionary dictionary];
    for (NSView *root in @[previous, current]) {
        NSMutableArray<NSView *> *stack = [NSMutableArray arrayWithObject:root];
        while (stack.count) {
            NSView *view = stack.lastObject;
            [stack removeLastObject];
            if (![view isKindOfClass:self]) {
                if (root == current && !restored && identifier && view.class == active.class && view.tag == active.tag &&
                    [identifier isEqual:focusIdentifier(view)] && !view.hiddenOrHasHiddenAncestor && !NSIsEmptyRect(view.bounds)) {
                    BOOL enabled = [view isKindOfClass:NSControl.class] ? ((NSControl *)view).enabled : ((NSTextView *)view).editable;
                    if (enabled) restored = [view.window makeFirstResponder:view];
                }
                [stack addObjectsFromArray:view.subviews];
                continue;
            }
            FLChoice *choice = (FLChoice *)view;
            if (!choice.identifier || choice.selectedSegment < 0) continue;
            if (root == previous) { prior[choice.identifier] = choice; continue; }
            FLChoice *old = prior[choice.identifier];
            if (!old || old.items.count != choice.items.count) continue;
            if ([old.items containsObject:(id)focus] && choice.enabled && !choice.hiddenOrHasHiddenAncestor)
                restored = [choice.window makeFirstResponder:choice.items[choice.selectedSegment]];
            if (!choice.joined || old.selectedSegment == choice.selectedSegment ||
                NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion) continue;
            CABasicAnimation *slide = [CABasicAnimation animationWithKeyPath:@"position.x"];
            slide.fromValue = @(choice.thumb.layer.position.x + NSMinX(choice.items[old.selectedSegment].frame) - NSMinX(choice.thumb.frame));
            slide.toValue = @(choice.thumb.layer.position.x);
            slide.duration = 0.24;
            slide.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.3 :0.7 :0.2 :1];
            [choice.thumb.layer addAnimation:slide forKey:@"selection"];
        }
    }
    return restored;
}
@end
