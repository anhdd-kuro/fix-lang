#import "segments.h"
#import <QuartzCore/QuartzCore.h>

extern void FLAction(NSString *identifier, NSString *value);
extern void FLQueueEdit(NSString *identifier, NSString *value);

@implementation FLChoice
+ (instancetype)choiceWithLabels:(NSArray<NSString *> *)labels
                          values:(NSArray<NSString *> *)values
                        selected:(NSString *)selected
                          target:(id)target
                          action:(SEL)action {
    FLChoice *choice = [self segmentedControlWithLabels:labels
        trackingMode:NSSegmentSwitchTrackingSelectOne target:target action:action];
    choice.values = values;
    choice.segmentStyle = NSSegmentStyleRounded;
    // Long setting tabs need proportional widths at the minimum window size.
    choice.segmentDistribution = labels.count > 3 ?
        NSSegmentDistributionFillProportionally : NSSegmentDistributionFillEqually;
    choice.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
    NSUInteger index = [values indexOfObject:selected];
    choice.selectedSegment = index == NSNotFound ? -1 : (NSInteger)index;
    return choice;
}
@end

@interface FLWidgetView : NSView <NSTextFieldDelegate, NSTextViewDelegate>
@property(copy) NSString *actionID;
@property(copy) NSString *clickValue;
@property(weak) NSText *pendingEditor;
@property BOOL sentEmptySearch;
@end

@implementation FLWidgetView
- (BOOL)isFlipped { return YES; }

- (void)sendChoice:(NSString *)value {
    // Buttons can leave a field editor active. Commit before the host handles the click.
    NSString *identifier = self.actionID;
    if ([self.window.firstResponder isKindOfClass:NSTextView.class]) {
        [self.window makeFirstResponder:nil];
    }
    FLAction(identifier, value ?: @"");
}

- (void)activate:(NSButton *)sender { [self sendChoice:self.clickValue]; }
- (void)toggle:(NSButton *)sender {
    [self sendChoice:sender.state == NSControlStateValueOn ? @"1" : @"0"];
}
- (void)selectItem:(NSPopUpButton *)sender { [self sendChoice:sender.titleOfSelectedItem]; }
- (void)selectSegment:(FLChoice *)sender {
    if (sender.selectedSegment >= 0) [self sendChoice:sender.values[sender.selectedSegment]];
}
- (void)search:(NSSearchField *)sender {
    // Escape can send two empty actions for one cancellation.
    NSString *query = sender.stringValue;
    if (!query.length) {
        if (self.sentEmptySearch) return;
        self.sentEmptySearch = YES;
        dispatch_async(dispatch_get_main_queue(), ^{ self.sentEmptySearch = NO; });
    }
    FLAction(self.actionID, query);
}

- (void)commit:(NSString *)value {
    self.pendingEditor = nil;
    FLQueueEdit(self.actionID, value.copy);
}

- (void)controlTextDidChange:(NSNotification *)notification {
    NSTextField *field = notification.object;
    self.pendingEditor = field.currentEditor;
}

- (void)controlTextDidEndEditing:(NSNotification *)notification {
    NSTextMovement movement = [notification.userInfo[NSTextMovementUserInfoKey] integerValue];
    if (movement == NSTextMovementCancel) {
        self.pendingEditor = nil;
    } else if (self.pendingEditor) {
        NSTextField *field = notification.object;
        [self commit:field.stringValue];
    }
}

- (void)textDidChange:(NSNotification *)notification {
    self.pendingEditor = notification.object;
}

- (void)textDidEndEditing:(NSNotification *)notification {
    if (self.pendingEditor) [self commit:self.pendingEditor.string];
}

@end

// Queue edits before the action that might change their profile, provider or preset.
void FLFlushSettings(NSView *document) {
    for (FLWidgetView *widget in document.subviews) {
        if ([widget isKindOfClass:FLWidgetView.class] && widget.pendingEditor)
            [widget commit:widget.pendingEditor.string];
    }
}

@interface FLRowButton : NSButton
@property(strong) NSColor *restingColor;
@property(strong) NSColor *hoverColor;
@end

@implementation FLRowButton
- (BOOL)isFlipped { return YES; }
- (NSView *)hitTest:(NSPoint)point {
    return [super hitTest:point] ? self : nil;
}
- (void)mouseEntered:(NSEvent *)event { self.layer.backgroundColor = self.hoverColor.CGColor; }
- (void)mouseExited:(NSEvent *)event { self.layer.backgroundColor = self.restingColor.CGColor; }
- (void)resetCursorRects { [self addCursorRect:self.bounds cursor:NSCursor.pointingHandCursor]; }
@end

static NSTextField *FLLabel(NSView *parent, NSString *text, NSRect frame,
                            CGFloat size, NSFontWeight weight, NSColor *color) {
    NSTextField *label = [NSTextField labelWithString:text];
    label.font = [NSFont systemFontOfSize:size weight:weight];
    label.textColor = color;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    label.frame = frame;
    if (label.intrinsicContentSize.width > frame.size.width) label.toolTip = text;
    [parent addSubview:label];
    return label;
}

static void FLRoundCard(NSView *view, NSColor *color) {
    view.wantsLayer = YES;
    view.layer.cornerRadius = 10;
    view.layer.backgroundColor = color.CGColor;
}

static CGFloat FLStats(FLWidgetView *root, NSString *text, NSString *value, NSString *extra,
                       NSColor *ink, NSColor *muted, NSColor *card) {
    NSArray<NSString *> *names = [text componentsSeparatedByString:@"|"];
    NSArray<NSString *> *numbers = [value componentsSeparatedByString:@"|"];
    NSArray<NSString *> *captions = [extra componentsSeparatedByString:@"|"];
    CGFloat height = [extra stringByReplacingOccurrencesOfString:@"|" withString:@""].length ? 84 : 64;
    CGFloat stride = (NSWidth(root.frame) + 8) / names.count;
    for (NSUInteger i = 0; i < names.count; i++) {
        CGFloat x = round(i * stride);
        CGFloat width = MAX(1, round((i + 1) * stride) - x - 8);
        CGFloat inset = MIN(12, floor(width / 8));
        CGFloat space = width - 2 * inset;
        FLWidgetView *tile = [[FLWidgetView alloc] initWithFrame:NSMakeRect(x, 0, width, height)];
        FLRoundCard(tile, card);
        [root addSubview:tile];
        FLLabel(tile, names[i], NSMakeRect(inset, 9, space, 16), 12, NSFontWeightMedium, muted);
        NSString *number = i < numbers.count ? numbers[i] : @"";
        NSTextField *metric = FLLabel(tile, number, NSMakeRect(inset, 28, space, 28),
                                     21, NSFontWeightSemibold, ink);
        metric.font = [NSFont monospacedDigitSystemFontOfSize:21 weight:NSFontWeightSemibold];
        if (i < captions.count && captions[i].length) {
            FLLabel(tile, captions[i], NSMakeRect(inset, 59, space, 16), 11, NSFontWeightRegular, muted);
        }
    }
    return height;
}

static CGFloat FLRow(FLWidgetView *root, NSString *text, NSString *value, NSString *extra,
                     NSColor *ink, NSColor *muted, NSColor *card, NSColor *selected) {
    CGFloat width = NSWidth(root.frame);
    CGFloat height = value.length ? 56 : 40;
    FLRowButton *row = [[FLRowButton alloc] initWithFrame:NSMakeRect(0, 0, width, height)];
    row.title = @"";
    row.bordered = NO;
    row.target = root;
    row.action = @selector(activate:);
    row.restingColor = card;
    row.hoverColor = selected;
    FLRoundCard(row, card);
    [row addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseEnteredAndExited | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect
        owner:row userInfo:nil]];
    [root addSubview:row];
    CGFloat space = MAX(1, width - 24);
    if (extra.length) {
        NSTextField *detail = FLLabel(row, extra, NSMakeRect(0, 0, space * 0.4, 16),
                                     12, NSFontWeightMedium, muted);
        CGFloat right = MIN(ceil(detail.intrinsicContentSize.width), floor(space * 0.4));
        detail.frame = NSMakeRect(width - 12 - right, (height - 16) / 2, right, 16);
        detail.alignment = NSTextAlignmentRight;
        space = MAX(1, space - right - 12);
    }
    FLLabel(row, text, NSMakeRect(12, value.length ? 9 : 11, space, 18), 13, NSFontWeightMedium, ink);
    if (value.length) {
        FLLabel(row, value, NSMakeRect(12, 30, space, 17), 12, NSFontWeightRegular, muted);
    }
    row.accessibilityLabel = text;
    row.accessibilityValue = value.length && extra.length ?
        [@[value, extra] componentsJoinedByString:@", "] : (value.length ? value : extra);
    row.accessibilityChildren = @[];
    return height;
}

static NSScrollView *FLEditor(FLWidgetView *root, NSString *name, NSString *value,
                              NSRect frame, NSColor *ink, NSColor *accent, NSColor *card) {
    NSScrollView *scroll = [NSTextView scrollableTextView];
    scroll.frame = frame;
    scroll.borderType = NSNoBorder;
    scroll.autohidesScrollers = YES;
    scroll.backgroundColor = card;
    FLRoundCard(scroll, card);
    scroll.layer.masksToBounds = YES;
    NSTextView *editor = scroll.documentView;
    editor.richText = NO;
    editor.importsGraphics = NO;
    editor.allowsUndo = YES;
    editor.automaticQuoteSubstitutionEnabled = NO;
    editor.automaticDashSubstitutionEnabled = NO;
    editor.automaticTextReplacementEnabled = NO;
    editor.textContainerInset = NSMakeSize(6, 9);
    editor.font = [NSFont systemFontOfSize:13];
    editor.backgroundColor = card;
    editor.textColor = ink;
    editor.insertionPointColor = accent;
    editor.string = value;
    editor.accessibilityLabel = name;
    editor.delegate = root;
    return scroll;
}

NSView *FLWidget(NSDictionary *w, CGFloat width, NSColor *ink, NSColor *muted,
                 NSColor *accent, NSColor *card, NSColor *selected, BOOL locked) {
    NSString *kind = w[@"kind"], *text = w[@"text"], *value = w[@"value"], *extra = w[@"extra"];
    NSArray<NSString *> *options = w[@"options"];
    FLWidgetView *root = [[FLWidgetView alloc] initWithFrame:NSMakeRect(0, 0, width, 0)];
    root.actionID = w[@"id"];
    CGFloat height = 0;
    if ([kind isEqual:@"stat"]) {
        height = FLStats(root, text, value, extra, ink, muted, card);
    } else if ([kind isEqual:@"row"]) {
        root.clickValue = value;
        height = FLRow(root, text, value, extra, ink, muted, card, selected);
    } else if ([kind isEqual:@"title"] || [kind isEqual:@"section"] ||
               [kind isEqual:@"note"] || [kind isEqual:@"text"]) {
        BOOL title = [kind isEqual:@"title"], section = [kind isEqual:@"section"];
        BOOL note = [kind isEqual:@"note"];
        NSTextField *label = [NSTextField wrappingLabelWithString:text];
        label.font = title ? [NSFont systemFontOfSize:22 weight:NSFontWeightMedium] :
                     section ? [NSFont boldSystemFontOfSize:15] : [NSFont systemFontOfSize:note ? 12 : 13];
        label.textColor = note ? muted : ink;
        label.selectable = [kind isEqual:@"text"];
        if (@available(macOS 26.0, *)) {
            if (title || section) label.accessibilityRole = NSAccessibilityHeadingRole;
        }
        label.preferredMaxLayoutWidth = width;
        height = ceil([label.cell cellSizeForBounds:NSMakeRect(0, 0, width, CGFLOAT_MAX)].height);
        label.frame = NSMakeRect(0, 0, width, height);
        [root addSubview:label];
    } else {
        BOOL search = [kind isEqual:@"search"], button = [kind isEqual:@"button"];
        BOOL toggle = [kind isEqual:@"toggle"];
        if (text.length && !search && !button && !toggle) {
            FLLabel(root, text, NSMakeRect(0, 0, width, 17), 12, NSFontWeightMedium, ink);
            height = 22;
        }
        NSControl *control = nil;
        if ([kind isEqual:@"editor"]) {
            CGFloat size = extra.doubleValue;
            if (!(size > 0 && isfinite(size))) size = 130;
            NSScrollView *box = FLEditor(root, text, value, NSMakeRect(0, height, width, size),
                                       ink, accent, card);
            [(NSTextView *)box.documentView setEditable:!locked];
            [root addSubview:box];
            height += size;
        } else if (button) {
            NSButton *push = [NSButton buttonWithTitle:text target:root action:@selector(activate:)];
            push.bezelStyle = NSBezelStylePush;
            if ([extra isEqual:@"primary"]) push.bezelColor = accent;
            if ([extra isEqual:@"danger"]) push.bezelColor = NSColor.systemRedColor;
            root.clickValue = value;
            control = push;
        } else if (toggle) {
            NSButton *check = [NSButton checkboxWithTitle:text target:root action:@selector(toggle:)];
            check.state = [value isEqual:@"1"] ? NSControlStateValueOn : NSControlStateValueOff;
            control = check;
        } else if ([kind isEqual:@"select"]) {
            NSPopUpButton *menu = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
            [menu addItemsWithTitles:options];
            if (value.length) [menu selectItemWithTitle:value];
            else [menu selectItem:nil];
            menu.enabled = options.count > 0;
            menu.target = root;
            menu.action = @selector(selectItem:);
            control = menu;
        } else if ([kind isEqual:@"segment"]) {
            control = [FLChoice choiceWithLabels:options values:options selected:value
                                        target:root action:@selector(selectSegment:)];
        } else if (search) {
            NSSearchField *field = [[NSSearchField alloc] initWithFrame:NSZeroRect];
            field.sendsWholeSearchString = YES;
            field.placeholderString = extra;
            field.stringValue = value;
            field.target = root;
            field.action = @selector(search:);
            control = field;
        } else if ([kind isEqual:@"field"] || [kind isEqual:@"password"]) {
            NSTextField *field = [kind isEqual:@"password"] ? [NSSecureTextField new] : [NSTextField new];
            field.bezelStyle = NSTextFieldRoundedBezel;
            field.placeholderString = extra;
            field.stringValue = value;
            field.enabled = !locked;
            field.delegate = root;
            control = field;
        }
        if (control) {
            if (text.length) control.accessibilityLabel = text;
            [control sizeToFit];
            CGFloat size = MAX(24, NSHeight(control.frame));
            CGFloat length = button || toggle || [kind isEqual:@"segment"] ?
                MIN(width, ceil(NSWidth(control.frame)) + (button ? 12 : 0)) : width;
            if ([kind isEqual:@"segment"]) {
                size = MAX(28, size);
                length = MIN(width, MAX(length, MIN(3, options.count) * 100));
            }
            control.frame = NSMakeRect(0, height, length, size);
            [root addSubview:control];
            height += size;
        }
    }
    [root setFrameSize:NSMakeSize(width, height)];
    return root;
}
