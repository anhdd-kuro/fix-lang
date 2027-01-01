#import "FLSelect.h"
#import "segments.h"
#import "BloodPalette.h"

static const CGFloat rowHeight = 32;

NSArray<NSString *> *FLModelLabels(NSArray<NSString *> *values) {
    NSDictionary *names = @{@"openai":@"OpenAI", @"openrouter":@"OpenRouter", @"anthropic":@"Anthropic",
                            @"bedrock":@"AWS Bedrock", @"ollama":@"Ollama", @"lmstudio":@"LM Studio"};
    NSMutableArray *labels = [NSMutableArray arrayWithCapacity:values.count];
    for (NSString *value in values) {
        NSRange separator = [value rangeOfString:@"::"];
        NSString *provider = separator.location == NSNotFound ? nil : names[[value substringToIndex:separator.location]];
        [labels addObject:provider && NSMaxRange(separator) < value.length
            ? [NSString stringWithFormat:@"%@ · %@", provider, [value substringFromIndex:NSMaxRange(separator)]] : value];
    }
    return labels;
}

@interface FLSelectPanel : NSPanel
@end
@implementation FLSelectPanel
- (BOOL)canBecomeKeyWindow { return YES; }
@end

@interface FLSelectRow : NSTableRowView
@property(nonatomic, strong) NSColor *fill;
@property(nonatomic, strong) NSColor *ink;
@end

@implementation FLSelectRow
- (void)drawBackgroundInRect:(NSRect)dirtyRect {
    if (!self.fill) return;
    [self.fill setFill];
    [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:7 yRadius:7] fill];
}
- (void)drawSelectionInRect:(NSRect)dirtyRect {
    if (!self.fill) {
        [[self.ink colorWithAlphaComponent:0.09] setFill];
        [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:7 yRadius:7] fill];
    }
    [[self.ink colorWithAlphaComponent:0.65] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(4, 5, 2, NSHeight(self.bounds) - 10)
                                     xRadius:1 yRadius:1] fill];
}
- (NSBackgroundStyle)interiorBackgroundStyle { return NSBackgroundStyleNormal; }
@end

@interface FLSelectTable : NSTableView
@end
@implementation FLSelectTable
- (void)mouseMoved:(NSEvent *)event {
    NSInteger row = [self rowAtPoint:[self convertPoint:event.locationInWindow fromView:nil]];
    if (row >= 0 && row != self.selectedRow)
        [self selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
}
- (void)keyDown:(NSEvent *)event {
    if ([event.charactersIgnoringModifiers isEqual:@"\033"])
        [self.target cancelOperation:self];
    else if ([event.charactersIgnoringModifiers isEqual:@"\r"] || [event.charactersIgnoringModifiers isEqual:@" "])
        [self sendAction:self.action to:self.target];
    else [super keyDown:event];
}
@end

static NSString *normalized(NSString *text) {
    return [[text.lowercaseString componentsSeparatedByCharactersInSet:
        NSCharacterSet.alphanumericCharacterSet.invertedSet] componentsJoinedByString:@""];
}

@interface FLSelect () <NSWindowDelegate, NSTableViewDelegate, NSTableViewDataSource, NSTextFieldDelegate>
@property(nonatomic, copy) NSArray<NSString *> *labels, *values;
@property(nonatomic, strong) NSColor *background, *ink, *primary;
@property(nonatomic) BOOL japanese, hovered;
@property(nonatomic) NSUInteger selection;
@property(nonatomic, weak) id receiver;
@property(nonatomic) SEL change;
@property(nonatomic, strong) FLSelectPanel *popup;
@property(nonatomic, strong) FLSelectTable *table;
@property(nonatomic, strong) NSTextField *empty;
@property(nonatomic, copy) NSArray<NSNumber *> *matches;
@property(nonatomic, strong) id outsideClick;
@end

@implementation FLSelect
+ (BOOL)isPickerPanel:(NSWindow *)window { return [window isKindOfClass:FLSelectPanel.class]; }

+ (instancetype)selectWithLabels:(NSArray<NSString *> *)labels
                          values:(NSArray<NSString *> *)values
                        selected:(NSString *)selected
                      background:(NSColor *)background
                             ink:(NSColor *)ink
                          primary:(NSColor *)primary
                        japanese:(BOOL)japanese
                          target:(id)target
                          action:(SEL)action {
    NSParameterAssert(labels.count == values.count);
    FLSelect *button = [[self alloc] initWithFrame:NSMakeRect(0, 0, 200, rowHeight)];
    button.bordered = NO;
    button.title = @"";
    button.labels = labels;
    button.values = values;
    button.selection = [values indexOfObject:selected];
    button.enabled = labels.count > 0;
    button.font = FLFont(13, NSFontWeightRegular);
    button.ink = ink;
    button.background = background;
    button.primary = primary;
    button.japanese = japanese;
    button.placeholder = japanese ? @"選択" : @"Select";
    button.receiver = target;
    button.change = action;
    button.target = button;
    button.action = @selector(toggle:);
    button.accessibilityRole = NSAccessibilityPopUpButtonRole;
    [button addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingInVisibleRect | NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways
        owner:button userInfo:nil]];
    return button;
}

- (NSString *)selectedValue { return self.selection == NSNotFound ? @"" : self.values[self.selection]; }
- (NSString *)accessibilityValue { return self.selection == NSNotFound ? self.placeholder : self.labels[self.selection]; }
- (BOOL)isAccessibilityExpanded { return self.popup != nil; }
- (BOOL)accessibilityPerformShowMenu { if (self.enabled && !self.popup) [self toggle:self]; return self.enabled; }
- (void)sizeToFit { [self setFrameSize:NSMakeSize(NSWidth(self.frame), rowHeight)]; }
- (void)resetCursorRects { if (self.enabled) [self addCursorRect:self.bounds cursor:NSCursor.pointingHandCursor]; }
- (void)mouseEntered:(NSEvent *)event { self.hovered = YES; self.needsDisplay = YES; }
- (void)mouseExited:(NSEvent *)event { self.hovered = NO; self.needsDisplay = YES; }

- (void)drawRect:(NSRect)rect {
    BOOL active = self.enabled && (self.hovered || self.popup || self.highlighted);
    NSBezierPath *shape = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 0.5, 0.5) xRadius:8 yRadius:8];
    [self.background setFill];
    [shape fill];
    NSColor *outline = FLIsBlood(self.primary) ? (active ? self.ink : FLBloodOutline())
        : [self.background blendedColorWithFraction:active ? 0.52 : 0.17 ofColor:self.ink];
    [(self.popup ? self.primary : outline) setStroke];
    [shape stroke];

    NSColor *muted = [self.ink colorWithAlphaComponent:self.enabled ? 0.65 : 0.42];
    NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
    style.lineBreakMode = NSLineBreakByTruncatingTail;
    NSDictionary *attributes = @{NSFontAttributeName:self.font, NSParagraphStyleAttributeName:style,
        NSForegroundColorAttributeName:self.enabled && self.selection != NSNotFound ? self.ink : muted};
    NSString *title = self.accessibilityValue;
    CGFloat height = ceil([title sizeWithAttributes:attributes].height);
    [title drawInRect:NSMakeRect(12, floor((NSHeight(self.bounds)-height)/2), MAX(0, NSWidth(self.bounds)-42), height)
        withAttributes:attributes];

    CGFloat x = NSWidth(self.bounds) - 16, y = NSMidY(self.bounds);
    CGFloat dy = self.isFlipped ? 2 : -2;
    NSBezierPath *chevron = [NSBezierPath bezierPath];
    [chevron moveToPoint:NSMakePoint(x - 4, y - dy)];
    [chevron lineToPoint:NSMakePoint(x, y + dy)];
    [chevron lineToPoint:NSMakePoint(x + 4, y - dy)];
    chevron.lineWidth = 1.5;
    chevron.lineCapStyle = NSLineCapStyleRound;
    chevron.lineJoinStyle = NSLineJoinStyleRound;
    [(active ? self.ink : muted) setStroke];
    [chevron stroke];
}

- (void)keyDown:(NSEvent *)event {
    NSString *key = event.charactersIgnoringModifiers;
    if ([key isEqual:@"\r"] || [key isEqual:@"\uF700"] || [key isEqual:@"\uF701"]) [self toggle:self];
    else [super keyDown:event];
}

- (void)viewWillMoveToWindow:(NSWindow *)window {
    if (!window) [self dismiss];
    [super viewWillMoveToWindow:window];
}
- (void)windowDidResignKey:(NSNotification *)note { [self dismiss]; }
- (void)dismiss {
    if (!self.popup) return;
    [NSNotificationCenter.defaultCenter removeObserver:self name:NSApplicationWillResignActiveNotification object:nil];
    if (self.outsideClick) [NSEvent removeMonitor:self.outsideClick];
    self.outsideClick = nil;
    self.popup.delegate = nil;
    [self.popup.parentWindow removeChildWindow:self.popup];
    [self.popup orderOut:nil];
    self.popup = nil;
    self.table = nil;
    self.matches = nil;
    self.empty = nil;
    self.needsDisplay = YES;
}

- (void)choose:(id)sender {
    NSInteger row = self.table.selectedRow;
    if (row < 0 || row >= (NSInteger)self.matches.count) return;
    self.selection = self.matches[row].unsignedIntegerValue;
    [self dismiss];
    [self sendAction:self.change to:self.receiver];
}
- (void)cancelOperation:(id)sender { [self dismiss]; }

- (NSInteger)numberOfRowsInTableView:(NSTableView *)table { return self.matches.count; }
- (NSTableRowView *)tableView:(NSTableView *)table rowViewForRow:(NSInteger)row {
    FLSelectRow *view = [FLSelectRow new];
    view.ink = self.ink;
    if (self.matches[row].unsignedIntegerValue == self.selection) view.fill = self.primary;
    if (view.fill) view.ink = FLContrastInk(view.fill);
    return view;
}

- (NSView *)tableView:(NSTableView *)table viewForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    NSUInteger index = self.matches[row].unsignedIntegerValue;
    CGFloat width = column.width;
    NSTableCellView *cell = [[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, width, rowHeight)];
    NSTextField *title = [NSTextField labelWithString:self.labels[index]];
    title.font = self.font;
    title.textColor = index == self.selection ? FLContrastInk(self.primary) : self.ink;
    title.lineBreakMode = NSLineBreakByTruncatingTail;
    [title sizeToFit];
    title.frame = NSMakeRect(10, floor((rowHeight - NSHeight(title.frame))/2), width - 40, NSHeight(title.frame));
    cell.textField = title;
    cell.toolTip = self.labels[index];
    [cell addSubview:title];
    if (index == self.selection) {
        NSImageView *check = [NSImageView imageViewWithImage:
            [NSImage imageWithSystemSymbolName:@"checkmark" accessibilityDescription:nil]];
        check.contentTintColor = title.textColor;
        check.frame = NSMakeRect(width - 24, 8, 16, 16);
        [cell addSubview:check];
    }
    return cell;
}

- (void)filter:(NSString *)query {
    NSMutableArray *matches = [NSMutableArray array];
    NSString *needle = normalized(query);
    for (NSUInteger i = 0; i < self.labels.count; i++) {
        if (!needle.length || [normalized(self.labels[i]) containsString:needle] ||
            [normalized(self.values[i]) containsString:needle]) [matches addObject:@(i)];
    }
    self.matches = matches;
    self.empty.hidden = matches.count > 0;
    [self.table reloadData];
    if (!matches.count) return;
    NSUInteger row = [matches indexOfObject:@(self.selection)];
    if (row == NSNotFound) row = 0;
    [self.table selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
    [self.table scrollRowToVisible:row];
}

- (void)controlTextDidChange:(NSNotification *)note { [self filter:[note.object stringValue]]; }
- (BOOL)control:(NSControl *)control textView:(NSTextView *)editor doCommandBySelector:(SEL)command {
    if (command == @selector(cancelOperation:)) [self dismiss];
    else if (command == @selector(insertNewline:)) [self choose:control];
    else if (command == @selector(moveUp:) || command == @selector(moveDown:)) {
        NSInteger row = self.table.selectedRow + (command == @selector(moveDown:) ? 1 : -1);
        if (row >= 0 && row < (NSInteger)self.matches.count) {
            [self.table selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
            [self.table scrollRowToVisible:row];
        }
    } else return NO;
    return YES;
}

- (void)toggle:(id)sender {
    if (self.popup) { [self dismiss]; return; }
    if (!self.window || !self.enabled) return;
    NSRect anchor = [self.window convertRectToScreen:[self convertRect:self.bounds toView:nil]];
    NSRect screen = self.window.screen.visibleFrame;
    CGFloat searchHeight = self.labels.count > 7 ? 36 : 0;
    CGFloat width = MIN(MAX(180, NSWidth(anchor)), NSWidth(screen));
    CGFloat height = MIN(7, self.labels.count) * rowHeight + 8 + searchHeight;
    CGFloat x = MAX(NSMinX(screen), MIN(NSMinX(anchor), NSMaxX(screen) - width));
    CGFloat y = NSMinY(anchor) - height - 6;
    if (y < NSMinY(screen)) y = MIN(NSMaxY(anchor) + 6, NSMaxY(screen) - height);
    self.popup = [[FLSelectPanel alloc] initWithContentRect:NSMakeRect(x, y, width, height)
        styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
    self.popup.delegate = self;
    self.popup.appearance = self.effectiveAppearance;
    self.popup.backgroundColor = NSColor.clearColor;
    self.popup.opaque = NO;
    self.popup.hasShadow = YES;
    self.popup.acceptsMouseMovedEvents = YES;
    NSView *content = self.popup.contentView;
    content.wantsLayer = YES;
    content.layer.backgroundColor = (FLIsBlood(self.primary) ? FLBloodContainer() : [self.background blendedColorWithFraction:0.045 ofColor:self.ink]).CGColor;
    content.layer.cornerRadius = 12;
    content.layer.borderColor = (FLIsBlood(self.primary) ? FLBloodOutline() : [self.ink colorWithAlphaComponent:0.17]).CGColor;
    content.layer.borderWidth = 1;

    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(4, 4, width-8, height-8-searchHeight)];
    scroll.drawsBackground = NO;
    scroll.hasVerticalScroller = YES;
    scroll.autohidesScrollers = YES;
    scroll.scrollerStyle = NSScrollerStyleOverlay;
    self.table = [[FLSelectTable alloc] initWithFrame:scroll.contentView.bounds];
    self.table.headerView = nil;
    self.table.style = NSTableViewStylePlain;
    self.table.backgroundColor = NSColor.clearColor;
    self.table.rowHeight = rowHeight;
    self.table.intercellSpacing = NSZeroSize;
    self.table.focusRingType = NSFocusRingTypeNone;
    [self.table addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingInVisibleRect | NSTrackingMouseMoved | NSTrackingActiveInKeyWindow
        owner:self.table userInfo:nil]];
    self.table.delegate = self;
    self.table.dataSource = self;
    self.table.target = self;
    self.table.action = @selector(choose:);
    self.table.accessibilityLabel = self.accessibilityLabel;
    NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"items"];
    column.width = NSWidth(scroll.contentView.bounds);
    [self.table addTableColumn:column];
    scroll.documentView = self.table;
    [content addSubview:scroll];
    NSTextField *search = nil;
    if (searchHeight) {
        search = [[NSTextField alloc] initWithFrame:NSMakeRect(12, height-31, width-24, 22)];
        search.bordered = NO;
        search.drawsBackground = NO;
        search.font = self.font;
        search.textColor = self.ink;
        search.placeholderString = self.japanese ? @"検索" : @"Search";
        search.accessibilityLabel = search.placeholderString;
        search.delegate = self;
        [content addSubview:search];
        NSView *separator = [[NSView alloc] initWithFrame:NSMakeRect(8, height-searchHeight, width-16, 1)];
        separator.wantsLayer = YES;
        separator.layer.backgroundColor = [self.ink colorWithAlphaComponent:0.16].CGColor;
        [content addSubview:separator];
        self.empty = [NSTextField labelWithString:self.japanese ? @"該当なし" : @"No matches"];
        self.empty.font = self.font;
        self.empty.textColor = [self.ink colorWithAlphaComponent:0.7];
        self.empty.alignment = NSTextAlignmentCenter;
        self.empty.frame = NSMakeRect(8, height-searchHeight-32, width-16, 22);
        [content addSubview:self.empty];
    }
    [self filter:@""];
    [self.window addChildWindow:self.popup ordered:NSWindowAbove];
    [self.popup makeKeyAndOrderFront:nil];
    [self.popup makeFirstResponder:search ?: self.table];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(cancelOperation:)
        name:NSApplicationWillResignActiveNotification object:nil];
    // Dismiss on parent scroll or a second press of the trigger, before AppKit
    // transfers key status and would otherwise reopen the same panel.
    __weak FLSelect *weakSelf = self;
    self.outsideClick = [NSEvent addLocalMonitorForEventsMatchingMask:
        NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown | NSEventMaskScrollWheel handler:^NSEvent *(NSEvent *event) {
        FLSelect *button = weakSelf;
        if (!button || event.window == button.popup) return event;
        BOOL trigger = event.type == NSEventTypeLeftMouseDown && event.window == button.window &&
            NSPointInRect([button convertPoint:event.locationInWindow fromView:nil], button.bounds);
        [button dismiss];
        return trigger ? nil : event;
    }];
    self.needsDisplay = YES;
}
@end
