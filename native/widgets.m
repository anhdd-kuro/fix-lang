#import "segments.h"
#import "BloodPalette.h"
#import <QuartzCore/QuartzCore.h>

extern void FLAction(NSString *identifier, NSString *value);
extern void FLQueueEdit(NSString *identifier, NSString *value);

#import "FLSelect.h"
extern BOOL FLJapanese(void);
extern NSView *FLChart(NSDictionary *, CGFloat, NSColor *, NSColor *, NSColor *, NSColor *);

// AppKit uses this rectangle for both inactive text and the shared field editor.
static NSRect FLFieldRect(NSRect bounds, NSFont *font) {
    // Match FLSelect's 13-point inset including the field editor's 2-point padding.
    CGFloat inset = MIN(11, NSWidth(bounds) / 2);
    CGFloat height = ceil([@"Ag" sizeWithAttributes:@{NSFontAttributeName:font}].height);
    NSRect rect = NSInsetRect(bounds, inset, 0);
    rect.size.height = MIN(height, NSHeight(bounds));
    rect.origin.y = floor(NSMidY(bounds) - rect.size.height / 2);
    return rect;
}

@interface FLTextCell : NSTextFieldCell @end
@implementation FLTextCell
- (NSRect)drawingRectForBounds:(NSRect)bounds { return FLFieldRect(bounds, self.font); }
- (void)drawWithFrame:(NSRect)frame inView:(NSView *)view {
    if (view.layer.borderWidth > 0) [self drawInteriorWithFrame:frame inView:view];
    else [super drawWithFrame:frame inView:view];
}
@end

@interface FLSecureCell : NSSecureTextFieldCell @end
@implementation FLSecureCell
- (NSRect)drawingRectForBounds:(NSRect)bounds { return FLFieldRect(bounds, self.font); }
- (void)drawWithFrame:(NSRect)frame inView:(NSView *)view {
    if (view.layer.borderWidth > 0) [self drawInteriorWithFrame:frame inView:view];
    else [super drawWithFrame:frame inView:view];
}
@end

@interface FLTextField : NSTextField @end
@implementation FLTextField
+ (Class)cellClass { return FLTextCell.class; }
@end

@interface FLSecureField : NSSecureTextField @end
@implementation FLSecureField
+ (Class)cellClass { return FLSecureCell.class; }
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
- (void)deleteEntry:(NSButton *)sender {
    FLAction(@"dash/delete", [self.actionID substringFromIndex:@"dash/entry/".length]);
}
- (void)toggle:(NSButton *)sender {
    [self sendChoice:sender.state == NSControlStateValueOn ? @"1" : @"0"];
}
- (void)selectItem:(FLSelect *)sender { [self sendChoice:sender.selectedValue]; }
- (void)selectEffort:(NSControl *)sender {
    NSInteger index = [sender isKindOfClass:NSSlider.class] ? sender.integerValue : sender.tag;
    [self sendChoice:@[@"none", @"low", @"medium", @"high"][index]];
}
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
- (void)resetCursorRects {
    if (self.trackingAreas.count) [self addCursorRect:self.bounds cursor:NSCursor.pointingHandCursor];
}
@end

static NSTextField *FLLabel(NSView *parent, NSString *text, NSRect frame,
                            CGFloat size, NSFontWeight weight, NSColor *color) {
    NSTextField *label = [NSTextField labelWithString:text];
    label.font = FLFont(size, weight);
    label.textColor = color;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    frame.size.height = MAX(frame.size.height, ceil(label.intrinsicContentSize.height));
    label.frame = frame;
    label.autoresizingMask = NSViewWidthSizable;
    if (label.cell.cellSize.width > frame.size.width) label.toolTip = text;
    [parent addSubview:label];
    return label;
}

static CGFloat FLWrapLabel(NSTextField *label) {
    label.lineBreakMode = NSLineBreakByWordWrapping;
    label.maximumNumberOfLines = 0;
    label.toolTip = nil;
    CGFloat width = NSWidth(label.frame);
    CGFloat height = ceil([label.cell cellSizeForBounds:NSMakeRect(0, 0, width, CGFLOAT_MAX)].height);
    [label setFrameSize:NSMakeSize(width, MAX(height, NSHeight(label.frame)))];
    return NSMaxY(label.frame);
}

static void FLRoundCard(NSView *view, NSColor *color) {
    view.wantsLayer = YES;
    view.layer.cornerRadius = 12;
    view.layer.backgroundColor = color.CGColor;
}

static CGFloat FLStats(FLWidgetView *root, NSString *text, NSString *value, NSString *extra,
                       NSColor *ink, NSColor *muted, NSColor *card) {
    NSArray<NSString *> *names = [text componentsSeparatedByString:@"|"];
    NSArray<NSString *> *numbers = [value componentsSeparatedByString:@"|"];
    NSArray<NSString *> *captions = [extra componentsSeparatedByString:@"|"];
    BOOL captionsVisible = [extra stringByReplacingOccurrencesOfString:@"|" withString:@""].length > 0;
    CGFloat metricY = 39, height = captionsVisible ? 104 : 84;
    NSArray *icons = captionsVisible ? @[@"bubble.left", @"circle.hexagongrid", @"dollarsign.circle"] :
                                       @[@"eye.slash", @"nosign", @"xmark.circle"];
    if ([root.actionID isEqual:@"overview/totals"]) icons = @[@"bubble.left", @"circle.hexagongrid", @"calendar"];
    if ([root.actionID isEqual:@"overview/activity"]) icons = @[@"flame", @"clock", @"cube"];
    CGFloat stride = (NSWidth(root.frame) + 12) / names.count;
    for (NSUInteger i = 0; i < names.count; i++) {
        CGFloat x = round(i * stride);
        CGFloat width = MAX(1, round((i + 1) * stride) - x - 12);
        CGFloat inset = MIN(16, floor(width / 8));
        CGFloat space = width - 2 * inset;
        FLWidgetView *tile = [[FLWidgetView alloc] initWithFrame:NSMakeRect(x, 0, width, height)];
        tile.autoresizingMask = NSViewMinXMargin | NSViewWidthSizable | NSViewMaxXMargin;
        FLRoundCard(tile, card);
        tile.layer.borderWidth = 0.5;
        tile.layer.borderColor = ([card isEqual:FLBloodSurface()] ? FLBloodOutline() : [ink colorWithAlphaComponent:0.08]).CGColor;
        [root addSubview:tile];
        NSTextField *title = FLLabel(tile, names[i], NSMakeRect(inset, 16, space, 18),
                                     13, NSFontWeightMedium, muted);
        if (i < icons.count && title.intrinsicContentSize.width + 28 <= space) {
            NSImage *icon = [NSImage imageWithSystemSymbolName:icons[i] accessibilityDescription:nil];
            NSImageView *image = [NSImageView imageViewWithImage:icon];
            image.contentTintColor = muted;
            image.frame = NSMakeRect(width - inset - 16, 16, 16, 18);
            image.autoresizingMask = NSViewMinXMargin;
            [tile addSubview:image];
        }
        metricY = MAX(metricY, FLWrapLabel(title) + 5);
    }
    for (NSUInteger i = 0; i < names.count; i++) {
        NSView *tile = root.subviews[i];
        NSRect title = tile.subviews.firstObject.frame;
        CGFloat inset = NSMinX(title), space = NSWidth(title);
        NSString *number = i < numbers.count ? numbers[i] : @"";
        NSTextField *metric = FLLabel(tile, number, NSMakeRect(inset, metricY, space, 28),
                                     21, NSFontWeightSemibold, ink);
        metric.font = [NSFont monospacedDigitSystemFontOfSize:21 weight:NSFontWeightSemibold];
        metric.toolTip = metric.cell.cellSize.width > space ? number : nil;
        if ([root.actionID isEqual:@"overview/activity"] && i == 2)
            metric.lineBreakMode = NSLineBreakByTruncatingMiddle;
        height = MAX(height, NSMaxY(metric.frame) + 17);
        if (i < captions.count && captions[i].length) {
            NSTextField *caption = FLLabel(tile, captions[i], NSMakeRect(inset, NSMaxY(metric.frame) + 4, space, 17),
                                           12, NSFontWeightRegular, muted);
            height = MAX(height, FLWrapLabel(caption) + 16);
        }
    }
    for (NSView *tile in root.subviews) [tile setFrameSize:NSMakeSize(NSWidth(tile.frame), height)];
    return height;
}

static CGFloat FLRow(FLWidgetView *root, NSString *text, NSString *value, NSString *extra, NSArray *options,
                     NSColor *ink, NSColor *muted, NSColor *card, NSColor *primary, NSColor *accent) {
    CGFloat width = NSWidth(root.frame);
    BOOL history = [root.actionID hasPrefix:@"dash/entry/"];
    BOOL chosen = history && [options.lastObject isEqual:@"1"];
    CGFloat height = history ? 90 : (value.length ? 56 : 40);
    FLRowButton *row = [[FLRowButton alloc] initWithFrame:NSMakeRect(0, 0, width, height)];
    row.autoresizingMask = NSViewWidthSizable;
    row.title = @"";
    row.bordered = NO;
    row.target = root;
    row.action = @selector(activate:);
    // Bright theme accents need a lighter tint to keep selected text readable on hover.
    CGFloat tint = FLIsBlood(primary) ? 0.36 : 0.16;
    row.restingColor = chosen ? [card blendedColorWithFraction:tint ofColor:primary] : card;
    row.hoverColor = history ? [row.restingColor blendedColorWithFraction:0.05 ofColor:ink] : accent;
    if (root.actionID.length) muted = [muted blendedColorWithFraction:0.65 ofColor:ink];
    FLRoundCard(row, row.restingColor);
    if (chosen) {
        row.layer.borderWidth = 1;
        row.layer.borderColor = [ink colorWithAlphaComponent:0.12].CGColor;
        row.accessibilitySelected = YES;
    }
    row.layer.cornerRadius = 8;
    if (root.actionID.length) [row addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseEnteredAndExited | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect
        owner:row userInfo:nil]];
    [root addSubview:row];
    CGFloat space = MAX(1, width - 24);
    if (history) {
        static NSISO8601DateFormatter *iso;
        if (!iso) {
            iso = [NSISO8601DateFormatter new];
            iso.formatOptions = NSISO8601DateFormatWithInternetDateTime | NSISO8601DateFormatWithFractionalSeconds;
        }
        NSDate *date = [iso dateFromString:extra];
        if (!date) {
            static NSISO8601DateFormatter *seconds;
            if (!seconds) seconds = [NSISO8601DateFormatter new];
            date = [seconds dateFromString:extra];
        }
        if (date) extra = [NSDateFormatter localizedStringFromDate:date dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle];
        CGFloat available = space - 22;
        NSTextField *stamp = FLLabel(row, extra, NSMakeRect(8, 10, floor(available * 0.61), 18),
                                     12, NSFontWeightMedium, muted);
        CGFloat dateWidth = MIN(NSWidth(stamp.frame), ceil(stamp.cell.cellSize.width));
        [stamp setFrameSize:NSMakeSize(dateWidth, NSHeight(stamp.frame))];
        NSTextField *preset = FLLabel(row, text, NSMakeRect(12 + dateWidth, 10, available - dateWidth, 18),
                                     12, NSFontWeightSemibold, ink);
        preset.alignment = NSTextAlignmentRight;
        preset.autoresizingMask = NSViewMinXMargin;
        CGFloat top = MAX(NSMaxY(stamp.frame), NSMaxY(preset.frame));
        if (options.count >= 4) {
            NSImage *trash = [NSImage imageWithSystemSymbolName:@"trash" accessibilityDescription:options[2]];
            NSButton *remove = [NSButton buttonWithImage:trash target:root action:@selector(deleteEntry:)];
            remove.frame = NSMakeRect(width - 29, 5, 24, 25);
            remove.autoresizingMask = NSViewMinXMargin;
            remove.bordered = NO;
            remove.contentTintColor = [NSColor.systemRedColor blendedColorWithFraction:0.25 ofColor:ink];
            remove.toolTip = options[2];
            remove.accessibilityLabel = [NSString stringWithFormat:@"%@ · %@ · %@", options[2], text, extra];
            [root addSubview:remove];
        }
        NSImageView *eye = [NSImageView imageViewWithImage:[NSImage imageWithSystemSymbolName:@"eye" accessibilityDescription:nil]];
        eye.contentTintColor = muted;
        NSTextField *summary = FLLabel(row, value, NSMakeRect(30, top + 7, width - 40, 19),
                                       13, NSFontWeightRegular, ink);
        eye.frame = NSMakeRect(10, floor(NSMidY(summary.frame) - 8.5), 15, 17);
        [row addSubview:eye];
        CGFloat bottom = NSMaxY(summary.frame) + 7;
        if (options.count >= 2) {
            NSTextField *cost = FLLabel(row, options[1], NSMakeRect(0, bottom, floor(space / 2), 18),
                                        12, NSFontWeightMedium, muted);
            CGFloat right = MIN(NSWidth(cost.frame), ceil(cost.cell.cellSize.width));
            cost.frame = NSMakeRect(width - 12 - right, bottom, right, NSHeight(cost.frame));
            NSTextField *model = FLLabel(row, options[0], NSMakeRect(8, bottom, space - right, 18),
                                         12, NSFontWeightMedium, ink);
            model.lineBreakMode = NSLineBreakByTruncatingMiddle;
            height = MAX(height, MAX(NSMaxY(model.frame), NSMaxY(cost.frame)) + 11);
            cost.alignment = NSTextAlignmentRight;
            cost.autoresizingMask = NSViewMinXMargin;
        }
    } else {
        NSTextField *detail = nil;
        // Fold rows leave room for the disclosure chevron.
        CGFloat lead = [root.actionID hasPrefix:@"preset/pick/"] ? 32 : 12;
        space = MAX(1, space - (lead - 12));
        if (extra.length) {
            detail = FLLabel(row, extra, NSMakeRect(0, 0, space * 0.4, 16),
                             12, NSFontWeightMedium, muted);
            CGFloat right = MIN(ceil(detail.intrinsicContentSize.width) + 8, floor(space * 0.4));
            detail.frame = NSMakeRect(width - 12 - right, 0, right, NSHeight(detail.frame));
            detail.alignment = NSTextAlignmentRight;
            detail.autoresizingMask = NSViewMinXMargin;
            space = MAX(1, space - right - 12);
        }
        NSTextField *title = FLLabel(row, text, NSMakeRect(lead, value.length ? 9 : 11, space, 18),
                                     13, NSFontWeightMedium, ink);
        CGFloat end = root.actionID.length ? FLWrapLabel(title) : NSMaxY(title.frame);
        if (value.length) {
            NSTextField *subtitle = FLLabel(row, value, NSMakeRect(12, end + 3, space, 17),
                                            12, NSFontWeightRegular, muted);
            end = root.actionID.length ? FLWrapLabel(subtitle) : NSMaxY(subtitle.frame);
        }
        height = MAX(end + NSMinY(title.frame), NSHeight(detail.frame) + 8);
        [detail setFrameOrigin:NSMakePoint(NSMinX(detail.frame), floor((height - NSHeight(detail.frame)) / 2))];
    }
    [row setFrameSize:NSMakeSize(width, height)];
    row.accessibilityLabel = text;
    row.accessibilityValue = value.length && extra.length ?
        [@[value, extra] componentsJoinedByString:@", "] : (value.length ? value : extra);
    row.accessibilityChildren = @[];
    return height;
}

@interface FLHistoryTextView : NSTextView
@end

@implementation FLHistoryTextView
- (void)scrollWheel:(NSEvent *)event {
    NSScrollView *box = self.enclosingScrollView;
    NSRect visible = box.documentVisibleRect;
    CGFloat delta = event.scrollingDeltaY;
    if ((delta > 0 && NSMinY(visible) <= NSMinY(self.bounds)) ||
        (delta < 0 && NSMaxY(visible) >= NSMaxY(self.bounds))) {
        [box.nextResponder scrollWheel:event];
        return;
    }
    [super scrollWheel:event];
}
@end

static void FLConfigureEditor(NSScrollView *scroll, NSString *name, NSString *value,
                              NSRect frame, NSColor *ink, NSColor *primary, NSColor *card) {
    scroll.frame = frame;
    scroll.autoresizingMask = NSViewWidthSizable;
    scroll.borderType = NSNoBorder;
    scroll.autohidesScrollers = YES;
    scroll.backgroundColor = card;
    FLRoundCard(scroll, card);
    scroll.layer.masksToBounds = YES;
    scroll.layer.cornerRadius = 8;
    scroll.layer.borderColor = (FLIsBlood(primary) ? FLBloodOutline() : [ink colorWithAlphaComponent:0.20]).CGColor;
    scroll.layer.borderWidth = 1;
    NSTextView *editor = scroll.documentView;
    editor.richText = NO;
    editor.importsGraphics = NO;
    editor.allowsUndo = YES;
    editor.automaticQuoteSubstitutionEnabled = NO;
    editor.automaticDashSubstitutionEnabled = NO;
    editor.automaticTextReplacementEnabled = NO;
    editor.textContainerInset = NSMakeSize(6, 9);
    editor.font = FLFont(13, NSFontWeightRegular);
    editor.backgroundColor = card;
    editor.textColor = ink;
    editor.insertionPointColor = primary;
    editor.string = value;
    editor.accessibilityLabel = name;
}

NSView *FLWidget(NSDictionary *w, CGFloat width, NSColor *ink, NSColor *muted,
                 NSColor *primary, NSColor *card, NSColor *accent, BOOL locked) {
    NSString *kind = w[@"kind"], *text = w[@"text"], *value = w[@"value"], *extra = w[@"extra"];
    NSArray<NSString *> *options = w[@"options"];
    FLWidgetView *root = [[FLWidgetView alloc] initWithFrame:NSMakeRect(0, 0, width, 0)];
    root.actionID = w[@"id"];
    root.identifier = root.actionID;
    root.autoresizingMask = NSViewWidthSizable;
    CGFloat height = 0;
    BOOL blood = FLIsBlood(primary);
    if ([kind isEqual:@"chart"]) {
        NSColor *canvas = blood ? FLBloodContainer() : card;
        CGFloat inset = blood ? 12 : 0;
        NSView *chart = FLChart(w, width - 2 * inset, ink, muted, primary, canvas);
        if (blood) {
            FLRoundCard(root, canvas);
            [chart setFrameOrigin:NSMakePoint(inset, inset)];
        }
        height = NSHeight(chart.frame) + 2 * inset;
        [root addSubview:chart];
    } else if ([kind isEqual:@"effort"]) {
        NSUInteger index = [@[@"none", @"low", @"medium", @"high"] indexOfObject:value];
        if (index == NSNotFound) index = 0;
        NSSlider *slider = [[NSSlider alloc] initWithFrame:NSMakeRect(-2, 0, width + 4, 24)];
        FLEffortCell *cell = [FLEffortCell new];
        cell.track = blood ? accent : [card blendedColorWithFraction:0.12 ofColor:ink];
        cell.tint = primary;
        cell.background = card;
        slider.cell = cell;
        slider.minValue = 0;
        slider.maxValue = 3;
        slider.numberOfTickMarks = 4;
        slider.allowsTickMarkValuesOnly = YES;
        slider.integerValue = index;
        slider.continuous = NO;
        slider.target = root;
        slider.action = @selector(selectEffort:);
        slider.accessibilityLabel = text;
        slider.accessibilityValueDescription = options[index];
        slider.enabled = !locked;
        slider.autoresizingMask = NSViewWidthSizable;
        [root addSubview:slider];
        for (NSUInteger i=0; i<4; i++) {
            NSButton *label = [NSButton buttonWithTitle:options[i] target:root action:@selector(selectEffort:)];
            label.enabled = !locked;
            label.tag = i;
            label.bordered = NO;
            label.attributedTitle = [[NSAttributedString alloc] initWithString:options[i] attributes:@{
                NSFontAttributeName:FLFont(12,i==index ? NSFontWeightSemibold : NSFontWeightRegular),
                NSForegroundColorAttributeName:i==index ? ink : muted
            }];
            label.accessibilitySelected = i==index;
            [label sizeToFit];
            CGFloat length = NSWidth(label.frame)+8;
            CGFloat x = MIN(width-length, MAX(0, round(width*i/3-length/2)));
            label.frame = NSMakeRect(x, 24, length, 24);
            [root addSubview:label];
        }
        height = 48;
    } else if ([kind isEqual:@"stat"]) {
        height = FLStats(root, text, value, extra, ink, muted, card);
    } else if ([kind isEqual:@"row"]) {
        root.clickValue = value;
        if ([root.actionID hasPrefix:@"dash/entry/"]) root.clickValue = @"";
        height = FLRow(root, text, value, extra, options, ink, muted, card, primary, accent);
    } else if ([kind isEqual:@"fold"]) {
        BOOL open = [value isEqual:@"1"];
        root.clickValue = @"";
        height = FLRow(root, text, @"", extra, @[], ink, muted, open ? accent : card, primary, accent);
        FLRowButton *row = (FLRowButton *)root.subviews.lastObject;
        NSImageView *chevron = [NSImageView imageViewWithImage:
            [NSImage imageWithSystemSymbolName:open ? @"chevron.down" : @"chevron.right" accessibilityDescription:nil]];
        chevron.contentTintColor = muted;
        chevron.frame = NSMakeRect(11, floor((height - 14) / 2), 14, 14);
        [row addSubview:chevron];
        row.accessibilityChildren = @[];
        row.accessibilityExpanded = open;
    } else if ([kind isEqual:@"history-body"]) {
        height = 140;
        NSScrollView *box = [FLHistoryTextView scrollableTextView];
        FLConfigureEditor(box, text, value, NSMakeRect(0, 0, width, height), ink, primary,
                          blood ? FLBloodSurface() : [card blendedColorWithFraction:0.03 ofColor:ink]);
        [(NSTextView *)box.documentView setEditable:NO];
        [root addSubview:box];
    } else if ([kind isEqual:@"title"] || [kind isEqual:@"section"] ||
               [kind isEqual:@"note"] || [kind isEqual:@"text"]) {
        BOOL title = [kind isEqual:@"title"], section = [kind isEqual:@"section"];
        BOOL note = [kind isEqual:@"note"];
        NSTextField *label = [NSTextField wrappingLabelWithString:text];
        label.font = title ? FLFont(19, NSFontWeightSemibold) :
                     section ? FLFont(15, NSFontWeightSemibold) : FLFont(13, NSFontWeightRegular);
        label.textColor = note || (blood && !title && !section) ? muted : ink;
        label.selectable = [kind isEqual:@"text"];
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 260000
        if (@available(macOS 26.0, *)) {
            if (title || section) label.accessibilityRole = NSAccessibilityHeadingRole;
        }
#endif
        label.autoresizingMask = NSViewWidthSizable;
        label.preferredMaxLayoutWidth = width;
        height = ceil([label.cell cellSizeForBounds:NSMakeRect(0, 0, width, CGFLOAT_MAX)].height);
        label.frame = NSMakeRect(0, 0, width, height);
        [root addSubview:label];
    } else {
        BOOL search = [kind isEqual:@"search"], button = [kind isEqual:@"button"];
        BOOL toggle = [kind isEqual:@"toggle"], editor = [kind isEqual:@"editor"];
        CGFloat fieldX = 0, labelHeight = 0;
        NSTextField *label = nil;
        if (text.length && !search && !button && !toggle) {
            BOOL inlineLabel = !editor && width >= 520;
            fieldX = inlineLabel ? 196 : 0;
            CGFloat labelWidth = inlineLabel ? fieldX - 16 : width;
            label = [NSTextField wrappingLabelWithString:text];
            label.font = FLFont(13, NSFontWeightMedium);
            label.textColor = ink;
            labelHeight = ceil([label.cell cellSizeForBounds:NSMakeRect(0, 0, labelWidth, CGFLOAT_MAX)].height);
            label.frame = NSMakeRect(0, 0, labelWidth, labelHeight);
            [root addSubview:label];
            if (!inlineLabel) height = labelHeight + 8;
        }
        NSControl *control = nil;
        if (editor) {
            CGFloat size = extra.doubleValue;
            if (!(size > 0 && isfinite(size))) size = 130;
            NSScrollView *box = [NSTextView scrollableTextView];
            FLConfigureEditor(box, text, value, NSMakeRect(0, height, width, size),
                              ink, primary, blood ? FLBloodContainer() : [card blendedColorWithFraction:0.04 ofColor:ink]);
            NSTextView *body = box.documentView;
            body.delegate = root;
            body.editable = !locked;
            [root addSubview:box];
            height += size;
        } else if (button) {
            FLRowButton *push = [[FLRowButton alloc] initWithFrame:NSZeroRect];
            push.bordered = NO;
            push.target = root;
            push.action = @selector(activate:);
            BOOL danger = [extra isEqual:@"danger"], prominent = [extra isEqual:@"primary"];
            NSColor *red = [NSColor colorWithSRGBRed:0.88 green:0.17 blue:0.20 alpha:1];
            NSColor *titleColor = danger ? [red blendedColorWithFraction:0.38 ofColor:ink] : prominent ? FLContrastInk(primary) : ink;
            push.attributedTitle = [[NSAttributedString alloc] initWithString:text attributes:@{
                NSFontAttributeName:FLFont(13, NSFontWeightSemibold),
                NSForegroundColorAttributeName:titleColor
            }];
            push.restingColor = prominent ? primary : blood && !danger ? card :
                [card blendedColorWithFraction:danger ? 0.11 : 0.025 ofColor:danger ? red : ink];
            NSColor *hoverInk = prominent ? FLContrastInk(titleColor) : ink;
            push.hoverColor = [push.restingColor blendedColorWithFraction:0.10 ofColor:hoverInk];
            FLRoundCard(push, push.restingColor);
            push.layer.cornerRadius = 7;
            if (!prominent && !danger) {
                push.layer.borderColor = (blood ? FLBloodOutline() : [ink colorWithAlphaComponent:0.17]).CGColor;
                push.layer.borderWidth = 1;
            }
            [push addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
                options:NSTrackingMouseEnteredAndExited | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect
                owner:push userInfo:nil]];
            root.clickValue = value;
            control = push;
        } else if (toggle) {
            NSButton *check = [NSButton checkboxWithTitle:text target:root action:@selector(toggle:)];
            check.state = [value isEqual:@"1"] ? NSControlStateValueOn : NSControlStateValueOff;
            if ([extra isEqual:@"disabled"]) check.enabled = NO;
            control = check;
        } else if ([kind isEqual:@"select"]) {
            BOOL model = [root.actionID isEqual:@"model"] || [root.actionID hasSuffix:@"/model"];
            NSArray *labels = model ? FLModelLabels(options) : options;
            FLSelect *menu = [FLSelect selectWithLabels:labels values:options selected:value
                background:blood ? FLBloodSurface() : [card blendedColorWithFraction:0.025 ofColor:ink] ink:ink primary:primary
                japanese:FLJapanese() target:root action:@selector(selectItem:)];
            if (model) menu.placeholder = extra.length ? extra : (FLJapanese() ? @"モデルを選択" : @"Choose a model");
            if (!text.length) menu.accessibilityLabel = FLJapanese() ? @"プリセット" : @"Preset";
            control = menu;
        } else if ([kind isEqual:@"segment"]) {
            FLChoice *choice = [FLChoice choiceWithLabels:options values:options selected:value
                                                target:root action:@selector(selectSegment:)];
            choice.identifier = root.actionID;
            if (!text.length) {
                BOOL ja = FLJapanese();
                if ([root.actionID isEqual:@"language"]) choice.accessibilityLabel = ja ? @"言語" : @"Language";
                else if ([root.actionID isEqual:@"output"]) choice.accessibilityLabel = ja ? @"変換結果の表示" : @"Transform output";
                else if ([root.actionID isEqual:@"tabs"]) choice.accessibilityLabel = ja ? @"設定" : @"Settings";
                else if ([root.actionID isEqual:@"dash/range"]) choice.accessibilityLabel = ja ? @"期間" : @"Date range";
                else choice.accessibilityLabel = value;
            }
            control = choice;
        } else if (search) {
            NSSearchField *field = [[NSSearchField alloc] initWithFrame:NSZeroRect];
            field.sendsWholeSearchString = YES;
            field.usesSingleLineMode = YES;
            field.lineBreakMode = NSLineBreakByTruncatingTail;
            field.placeholderString = extra;
            field.stringValue = value;
            field.target = root;
            field.action = @selector(search:);
            control = field;
        } else if ([kind isEqual:@"field"] || [kind isEqual:@"password"]) {
            NSTextField *field = [kind isEqual:@"password"] ? [FLSecureField new] : [FLTextField new];
            // Borderless cells bypass drawingRectForBounds when editing. Keep bezel
            // layout in both themes and let Blood supply its own background.
            field.bezelStyle = NSTextFieldRoundedBezel;
            field.usesSingleLineMode = YES;
            if (blood) {
                field.wantsLayer = YES;
                field.layer.backgroundColor = FLBloodSurface().CGColor;
                field.textColor = ink;
                field.layer.cornerRadius = 6;
                FLBloodBorder(field);
            }
            field.placeholderString = extra;
            field.stringValue = value;
            field.enabled = !locked;
            field.delegate = root;
            control = field;
        }
        if (control) {
            if (locked && ![root.actionID isEqual:@"tabs"] && ![root.actionID hasPrefix:@"dash/"]) control.enabled = NO;
            if (text.length) control.accessibilityLabel = text;
            BOOL input = [control isKindOfClass:NSTextField.class];
            if (input || toggle || [kind isEqual:@"select"]) control.font = FLFont(13, NSFontWeightRegular);
            if (![control isKindOfClass:FLChoice.class]) [control sizeToFit];
            CGFloat size = MAX(input ? 32 : 30, NSHeight(control.frame));
            CGFloat length = width - fieldX;
            if (button || toggle) {
                length = MIN(width, ceil(NSWidth(control.frame)) + (button ? 24 : 0));
                if (toggle) {
                    // On macOS 15 a checkbox cell can report a single line even when wrapping.
                    NSDictionary *attributes = @{NSFontAttributeName:control.font};
                    CGFloat titleWidth = ceil([text sizeWithAttributes:attributes].width);
                    CGFloat inset = MAX(28, ceil(NSWidth(control.frame)) - titleWidth);
                    length = MIN(width, titleWidth + inset);
                    if (titleWidth + inset > width) {
                        control.cell.usesSingleLineMode = NO;
                        control.cell.wraps = YES;
                        control.cell.lineBreakMode = NSLineBreakByWordWrapping;
                        NSRect bounds = [text boundingRectWithSize:NSMakeSize(MAX(1, width - inset), CGFLOAT_MAX)
                            options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                            attributes:attributes];
                        size = MAX(size, ceil(NSHeight(bounds)) + 4);
                    }
                }
                if (button) {
                    width = length;
                    root.autoresizingMask = NSViewNotSizable;
                }
            } else {
                control.autoresizingMask = NSViewWidthSizable;
                if ([kind isEqual:@"segment"]) {
                    BOOL toolbar = [root.actionID isEqual:@"dash/range"] || ([root.actionID isEqual:@"language"] && !text.length && width < 200);
                    BOOL joined = [root.actionID isEqual:@"language"] || [root.actionID isEqual:@"output"] ||
                                  [root.actionID hasPrefix:@"preset/output/"];
                    NSSize fit = [(FLChoice *)control arrangeForWidth:length joined:joined compact:toolbar
                        ink:ink muted:muted primary:primary surface:card];
                    size = fit.height;
                    length = fit.width;
                    if (toolbar) width = length;
                    control.autoresizingMask = NSViewNotSizable;
                }
            }
            CGFloat rowHeight = MAX(32, MAX(labelHeight, size));
            if (!fieldX) rowHeight = size;
            else [label setFrameOrigin:NSMakePoint(0, floor((rowHeight - labelHeight) / 2))];
            control.frame = NSMakeRect(fieldX, height + floor((rowHeight - size) / 2), length, size);
            if (search && extra.length) {
                NSSearchField *field = (NSSearchField *)control;
                NSRect area = [field.cell drawingRectForBounds:field.bounds];
                if ([extra sizeWithAttributes:@{NSFontAttributeName:field.font}].width > NSWidth(area) - 4) {
                    field.placeholderAttributedString = [[NSAttributedString alloc] initWithString:extra attributes:@{
                        NSFontAttributeName:FLFont(12, NSFontWeightRegular),
                        NSForegroundColorAttributeName:NSColor.placeholderTextColor
                    }];
                    field.toolTip = extra;
                }
            }
            [root addSubview:control];
            height += rowHeight;
        }
    }
    [root setFrameSize:NSMakeSize(width, height)];
    return root;
}

CGFloat FLLayoutWidgets(NSView *, NSArray<NSDictionary *> *, NSColor *, NSColor *, NSColor *, NSColor *, NSColor *, BOOL);

static NSScrollView *FLHistoryPane(NSView *parent, NSRect frame, BOOL flexible) {
    NSScrollView *pane = [[NSScrollView alloc] initWithFrame:frame];
    pane.drawsBackground = NO;
    pane.hasVerticalScroller = YES;
    pane.scrollerStyle = NSScrollerStyleOverlay;
    pane.autoresizingMask = NSViewHeightSizable | (flexible ? NSViewWidthSizable : 0);
    [parent addSubview:pane];
    FLWidgetView *body = [[FLWidgetView alloc] initWithFrame:NSMakeRect(0, 0, pane.contentSize.width, frame.size.height)];
    // A style change can resize the clip view after layout. Use the pane's
    // final width so the list never moves trailing controls past its edge.
    body.autoresizingMask = NSViewNotSizable;
    body.frame = NSMakeRect(0, 0, frame.size.width, frame.size.height);
    pane.documentView = body;
    return pane;
}

static CGFloat FLHistoryLayout(NSView *document, NSArray<NSDictionary *> *specs,
                               NSColor *ink, NSColor *muted, NSColor *primary, NSColor *card, NSColor *accent, BOOL locked) {
    CGFloat height = NSHeight(document.bounds) - 16;
    CGFloat left = MIN(330, MAX(270, floor(NSWidth(document.bounds) * 0.36)));
    CGFloat width = left - 24;
    FLWidgetView *panel = [[FLWidgetView alloc] initWithFrame:NSMakeRect(16, 0, left, height)];
    panel.autoresizingMask = NSViewHeightSizable;
    FLRoundCard(panel, card);
    if (FLIsBlood(primary)) FLBloodBorder(panel);
    [document addSubview:panel];

    NSMutableArray *right = [NSMutableArray array];
    NSUInteger i = 0;
    while (i < specs.count && ![specs[i][@"kind"] isEqual:@"history-list"]) [right addObject:specs[i++]];
    i++;
    CGFloat y = 12;
    while (i < specs.count && ([specs[i][@"kind"] isEqual:@"search"] || [specs[i][@"id"] isEqual:@"dash/preset"])) {
        NSDictionary *spec = specs[i++];
        NSArray *filters = spec[@"options"];
        if (filters.count && filters.count <= 6) {
            NSMutableArray *labels = filters.mutableCopy;
            if ([spec[@"extra"] length]) labels[0] = spec[@"extra"];
            FLWidgetView *row = [[FLWidgetView alloc] initWithFrame:NSZeroRect];
            row.actionID = @"dash/preset";
            FLChoice *chips = [FLChoice choiceWithLabels:labels values:filters selected:spec[@"value"]
                                                  target:row action:@selector(selectSegment:)];
            chips.identifier = row.actionID;
            chips.accessibilityLabel = FLJapanese() ? @"プリセット" : @"Preset";
            NSSize fit = [chips arrangeForWidth:width joined:NO compact:YES ink:ink muted:muted primary:primary surface:card];
            row.frame = NSMakeRect(12, y, width, fit.height);
            chips.frame = NSMakeRect(0, 0, fit.width, fit.height);
            [row addSubview:chips];
            [panel addSubview:row];
            y += fit.height + 10;
        } else {
            NSView *widget = FLWidget(spec, width, ink, muted, primary, card, accent, locked);
            if (filters.count) widget.subviews.firstObject.accessibilityLabel = filters.firstObject;
            [widget setFrameOrigin:NSMakePoint(12, y)];
            [panel addSubview:widget];
            y += NSHeight(widget.frame) + 10;
        }
    }

    NSScrollView *list = FLHistoryPane(panel, NSMakeRect(12, y, width, MAX(72, height - y - 10)), NO);
    y = 0;
    NSView *current = nil;
    while (i < specs.count && ![specs[i][@"kind"] isEqual:@"history-preview"]) {
        NSDictionary *spec = specs[i++];
        NSView *widget = FLWidget(spec, width - 10, ink, muted, primary, card, accent, locked);
        [widget setFrameOrigin:NSMakePoint(0, y)];
        [list.documentView addSubview:widget];
        if ([[spec[@"options"] lastObject] isEqual:@"1"]) current = widget;
        y += NSHeight(widget.frame) + 5;
    }
    [list.documentView setFrameSize:NSMakeSize(width, MAX(list.contentSize.height, y))];
    if (current) [current scrollRectToVisible:current.bounds];

    CGFloat x = left + 32, room = NSWidth(document.bounds) - x - 16;
    CGFloat previewY = 36;
    if (i < specs.count) {
        NSTextField *title = FLLabel(document, specs[i++][@"text"], NSMakeRect(x, 1, room, 25), 18, NSFontWeightSemibold, ink);
        previewY = MAX(previewY, NSMaxY(title.frame) + 10);
    }
    while (i < specs.count) [right addObject:specs[i++]];
    NSScrollView *preview = FLHistoryPane(document, NSMakeRect(x - 16, previewY, room + 32, height - previewY), YES);
    CGFloat bottom = FLLayoutWidgets(preview.documentView, right, ink, muted, primary, card, accent, locked);
    [preview.documentView setFrameSize:NSMakeSize(room + 32, MAX(bottom, preview.contentSize.height))];
    return height;
}

// Panels are backgrounds. Keep editable widgets as direct document children for FLFlushSettings.
CGFloat FLLayoutWidgets(NSView *document, NSArray<NSDictionary *> *specs, NSColor *ink,
                        NSColor *muted, NSColor *primary, NSColor *card, NSColor *accent, BOOL locked) {
    for (NSDictionary *spec in specs) {
        if ([spec[@"kind"] isEqual:@"history-list"]) return FLHistoryLayout(document, specs, ink, muted, primary, card, accent, locked);
    }
    CGFloat width = NSWidth(document.bounds) - 32, content = width - 32;
    NSView *(^makeWidget)(NSDictionary *, CGFloat) = ^NSView *(NSDictionary *spec, CGFloat length) {
        return FLWidget(spec, length, ink, muted, primary, card, accent, locked);
    };
    CGFloat y = 0;
    NSDictionary *heading = nil;
    for (NSUInteger i = 0; i < specs.count;) {
        NSDictionary *first = specs[i];
        NSString *kind = first[@"kind"];
        BOOL tabs = [first[@"id"] isEqual:@"tabs"];
        if (tabs || [kind isEqual:@"stat"] || [kind isEqual:@"note"]) {
            NSView *widget = makeWidget(first, width);
            [widget setFrameOrigin:NSMakePoint(16, y)];
            [document addSubview:widget];
            y += NSHeight(widget.frame) + 16;
            if (tabs && i+1<specs.count && ![specs[i+1][@"kind"] isEqual:@"section"])
                heading = @{@"kind":@"section", @"text":first[@"value"]};
            i++;
            continue;
        }
        // The create button sits above the preset cards; the selected tab already names the page.
        if ([first[@"id"] isEqual:@"preset/new"]) {
            NSView *widget = makeWidget(first, width);
            [widget setFrameOrigin:NSMakePoint(16, y)];
            [document addSubview:widget];
            y += NSHeight(widget.frame) + 12;
            heading = nil;
            i++;
            continue;
        }
        if ([kind isEqual:@"section"] || [kind isEqual:@"title"]) {
            heading = first;
            i++;
        }
        NSView *panel = [[NSView alloc] initWithFrame:NSMakeRect(16, y, width, 0)];
        panel.autoresizingMask = NSViewWidthSizable;
        FLRoundCard(panel, card);
        if (FLIsBlood(primary)) FLBloodBorder(panel);
        panel.layer.masksToBounds = YES;
        [document addSubview:panel];
        CGFloat headerHeight = 0;
        if (heading) {
            NSView *title = makeWidget(heading, content);
            [title setFrameOrigin:NSMakePoint(32, y + 12)];
            [document addSubview:title];
            headerHeight = NSHeight(title.frame) + 24;
            y += headerHeight;
            heading = nil;
        }
        // Each fold is its own card, with its settings inside when open.
        BOOL card_fold = [specs[i][@"kind"] isEqual:@"fold"];
        y += card_fold ? 4 : 12;
        CGFloat nextButtonX = 0;
        NSString *previous = nil;
        for (; i < specs.count; i++) {
            NSDictionary *spec = specs[i];
            NSString *type = spec[@"kind"];
            if ([type isEqual:@"section"] || [type isEqual:@"title"] || [type isEqual:@"stat"] ||
                [spec[@"id"] isEqual:@"tabs"] || ([type isEqual:@"fold"] && previous)) break;
            BOOL button = [type isEqual:@"button"], row = [type isEqual:@"row"], fold = [type isEqual:@"fold"];
            NSView *widget = makeWidget(spec, fold ? width - 8 : row ? content + 16 : content);
            CGFloat height = NSHeight(widget.frame);
            CGFloat x = fold ? 20 : row ? 24 : 32;
            if (button && nextButtonX && nextButtonX + NSWidth(widget.frame) <= 32 + content) {
                x = nextButtonX;
                y -= height;
            } else if (previous) {
                y += row && [previous isEqual:@"row"] ? 2 : 10;
            }
            [widget setFrameOrigin:NSMakePoint(x, y)];
            [document addSubview:widget];
            nextButtonX = button ? NSMaxX(widget.frame) + 8 : 0;
            y += height;
            previous = type;
        }
        y += card_fold && [previous isEqual:@"fold"] ? 4 : 12;
        [panel setFrameSize:NSMakeSize(width, y - NSMinY(panel.frame))];
        if (headerHeight) {
            NSView *band = [[NSView alloc] initWithFrame:NSMakeRect(0, NSHeight(panel.frame) - headerHeight,
                                                                   width, headerHeight)];
            band.autoresizingMask = NSViewWidthSizable;
            band.wantsLayer = YES;
            band.layer.backgroundColor = (FLIsBlood(primary) ? FLBloodContainer() : [ink colorWithAlphaComponent:0.055]).CGColor;
            [panel addSubview:band];
        }
        y += card_fold ? 8 : 16;
    }
    return y;
}
