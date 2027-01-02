#import "FLSelect.h"
#import "segments.h"
#import "BloodPalette.h"

static const CGFloat rowHeight = 32;
static const CGFloat rowGap = 4;
static const CGFloat menuPadding = 5;
static const CGFloat menuGap = 5;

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
@property(nonatomic, strong) NSColor *ink;
@end

@implementation FLSelectRow
- (void)drawSelectionInRect:(NSRect)dirtyRect {
    [[self.ink colorWithAlphaComponent:0.10] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 0, rowGap / 2)
                                     xRadius:8 yRadius:8] fill];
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
@property(nonatomic) BOOL japanese, hovered, showingSelection;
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
    if (button.selection != NSNotFound) button.toolTip = button.accessibilityValue;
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
    CGFloat line = self.popup ? 2 : 1;
    NSBezierPath *shape = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, line/2, line/2) xRadius:8 yRadius:8];
    shape.lineWidth = line;
    [self.background setFill];
    [shape fill];
    NSColor *outline = FLIsBlood(self.primary) ? (active ? self.ink : FLBloodOutline())
        : [self.background blendedColorWithFraction:active ? 0.52 : 0.17 ofColor:self.ink];
    [(self.popup ? self.primary : outline) setStroke];
    [shape stroke];

    NSColor *muted = [self.ink colorWithAlphaComponent:self.enabled ? 0.75 : 0.42];
    NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
    style.lineBreakMode = NSLineBreakByTruncatingMiddle;
    NSDictionary *attributes = @{NSFontAttributeName:self.font, NSParagraphStyleAttributeName:style,
        NSForegroundColorAttributeName:self.enabled && self.selection != NSNotFound ? self.ink : muted};
    NSString *title = self.accessibilityValue;
    CGFloat height = ceil([title sizeWithAttributes:attributes].height);
    if (!self.popup) {
        [title drawInRect:NSMakeRect(13, floor((NSHeight(self.bounds)-height)/2),
                                   MAX(0, NSWidth(self.bounds)-47), height) withAttributes:attributes];
    }

    CGFloat x = NSWidth(self.bounds) - 17, y = NSMidY(self.bounds);
    [[self.ink colorWithAlphaComponent:active ? 0.075 : 0.045] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x-11, y-11, 22, 22) xRadius:6 yRadius:6] fill];
    CGFloat dy = self.isFlipped ? 2 : -2;
    NSBezierPath *chevron = [NSBezierPath bezierPath];
    [chevron moveToPoint:NSMakePoint(x - 4, y - dy)];
    [chevron lineToPoint:NSMakePoint(x, y + dy)];
    [chevron lineToPoint:NSMakePoint(x + 4, y - dy)];
    chevron.lineWidth = 1.5;
    chevron.lineCapStyle = NSLineCapStyleRound;
    chevron.lineJoinStyle = NSLineJoinStyleRound;
    [muted setStroke];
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
- (void)dismiss { [self dismissRestoringFocus:NO]; }
- (void)dismissRestoringFocus:(BOOL)restore {
    if (!self.popup) return;
    [NSNotificationCenter.defaultCenter removeObserver:self name:NSApplicationWillResignActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter removeObserver:self name:NSWindowWillStartLiveResizeNotification object:self.window];
    if (self.outsideClick) [NSEvent removeMonitor:self.outsideClick];
    self.outsideClick = nil;
    NSWindow *parent = self.popup.parentWindow;
    BOOL restoreFocus = restore && self.popup.keyWindow && parent.visible;
    self.popup.delegate = nil;
    [self.popup.parentWindow removeChildWindow:self.popup];
    [self.popup orderOut:nil];
    self.popup = nil;
    if (restoreFocus) [parent makeKeyWindow];
    self.table = nil;
    self.matches = nil;
    self.empty = nil;
    self.needsDisplay = YES;
}

- (void)choose:(id)sender {
    NSInteger row = self.table.selectedRow;
    if (row < 0 || row >= (NSInteger)self.matches.count) return;
    self.selection = self.matches[row].unsignedIntegerValue;
    self.toolTip = self.accessibilityValue;
    [self dismissRestoringFocus:YES];
    [self sendAction:self.change to:self.receiver];
}
- (void)cancelOperation:(id)sender { [self dismissRestoringFocus:![sender isKindOfClass:NSNotification.class] && sender != nil]; }

- (NSInteger)numberOfRowsInTableView:(NSTableView *)table { return self.matches.count; }
- (NSTableRowView *)tableView:(NSTableView *)table rowViewForRow:(NSInteger)row {
    FLSelectRow *view = [FLSelectRow new];
    view.ink = self.ink;
    return view;
}

- (NSView *)tableView:(NSTableView *)table viewForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    NSUInteger index = self.matches[row].unsignedIntegerValue;
    CGFloat width = column.width;
    CGFloat height = table.rowHeight;
    NSTableCellView *cell = [[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, width, height)];
    BOOL checked = index == self.selection;
    NSImageView *box = [[NSImageView alloc] initWithFrame:NSMakeRect(8, (height-16)/2, 16, 16)];
    box.wantsLayer = YES;
    box.layer.cornerRadius = 4;
    if (checked) {
        box.layer.backgroundColor = self.primary.CGColor;
        box.imageScaling = NSImageScaleNone;
        box.image = [[NSImage imageWithSystemSymbolName:@"checkmark" accessibilityDescription:nil]
            imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:10 weight:NSFontWeightBold]];
        box.contentTintColor = FLContrastInk(self.primary);
    } else {
        box.layer.borderWidth = 1;
        box.layer.borderColor = [self.ink colorWithAlphaComponent:0.50].CGColor;
    }
    cell.imageView = box;
    [cell addSubview:box];
    NSTextField *title = [NSTextField labelWithString:self.labels[index]];
    title.font = self.font;
    title.textColor = self.ink;
    title.maximumNumberOfLines = 1;
    title.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [title sizeToFit];
    title.frame = NSMakeRect(34, floor((height - NSHeight(title.frame))/2), MAX(0, width - 42), NSHeight(title.frame));
    cell.textField = title;
    cell.toolTip = self.labels[index];
    title.toolTip = self.labels[index];
    title.accessibilityLabel = self.labels[index];
    [cell addSubview:title];
    return cell;
}

- (void)filter:(NSString *)query {
    NSMutableArray *matches = [NSMutableArray array];
    NSMutableArray *secondary = [NSMutableArray array];
    NSString *needle = normalized(query);
    for (NSUInteger i = 0; i < self.labels.count; i++) {
        NSString *label = normalized(self.labels[i]);
        NSString *value = normalized(self.values[i]);
        // A provider match should precede a reseller carrying the same model.
        if (!needle.length || [label hasPrefix:needle] || [value hasPrefix:needle])
            [matches addObject:@(i)];
        else if ([label containsString:needle] || [value containsString:needle])
            [secondary addObject:@(i)];
    }
    [matches addObjectsFromArray:secondary];
    self.matches = matches;
    self.empty.hidden = matches.count > 0;
    [self.table reloadData];
    if (!matches.count) return;
    NSUInteger row = needle.length ? 0 : [matches indexOfObject:@(self.selection)];
    if (row == NSNotFound) row = 0;
    [self.table selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
    [self.table scrollRowToVisible:row];
}

- (BOOL)control:(NSControl *)control textShouldBeginEditing:(NSText *)editor {
    self.showingSelection = self.selection != NSNotFound &&
        NSEqualRanges(editor.selectedRange, NSMakeRange(self.labels[self.selection].length, 0));
    return YES;
}

- (void)controlTextDidChange:(NSNotification *)note {
    NSTextField *field = note.object;
    NSTextView *editor = (NSTextView *)field.currentEditor;
    if (editor.hasMarkedText) return;
    NSString *query = field.stringValue;
    NSString *summary = self.showingSelection ? self.labels[self.selection] : nil;
    if (summary.length && [query hasPrefix:summary]) {
        query = [query substringFromIndex:summary.length];
        field.stringValue = query;
        editor.selectedRange = NSMakeRange(query.length, 0);
    }
    self.showingSelection = NO;
    [self filter:query];
}
- (BOOL)control:(NSControl *)control textView:(NSTextView *)editor doCommandBySelector:(SEL)command {
    if (command == @selector(cancelOperation:)) [self dismissRestoringFocus:YES];
    else if (command == @selector(insertTab:) || command == @selector(insertBacktab:)) {
        [self dismissRestoringFocus:YES];
        if (command == @selector(insertTab:)) [self.window selectNextKeyView:self];
        else [self.window selectPreviousKeyView:self];
    } else if (command == @selector(insertNewline:)) [self choose:control];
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
    if (!self.window || !self.enabled || !self.labels.count) return;
    NSRect anchor = [self.window convertRectToScreen:[self convertRect:self.bounds toView:nil]];
    NSRect screen = self.window.screen.visibleFrame;
    // The editor covers the trigger in the same key panel as the list. This
    // keeps typing and arrow navigation together, including in the tray.
    // The list can grow to the left near a screen edge. Keep the editor and
    // chevron hit target in the trigger's coordinates inside the wider panel.
    CGFloat width = NSWidth(anchor);
    NSDictionary *attributes = @{NSFontAttributeName:self.font};
    for (NSString *label in self.labels) {
        CGFloat needed = ceil([label sizeWithAttributes:attributes].width) + 2 * menuPadding + 48;
        width = MAX(width, needed);
        if (width >= NSWidth(screen)) break;
    }
    width = MIN(width, NSWidth(screen));
    CGFloat left = MAX(NSMinX(screen), MIN(NSMinX(anchor), NSMaxX(screen) - width));
    CGFloat inputX = NSMinX(anchor) - left;
    CGFloat height = MIN(7, self.labels.count) * (rowHeight + rowGap) + 2 * menuPadding - rowGap;
    CGFloat belowSpace = NSMinY(anchor) - NSMinY(screen) - menuGap;
    CGFloat aboveSpace = NSMaxY(screen) - NSMaxY(anchor) - menuGap;
    BOOL above = height > belowSpace && aboveSpace > belowSpace;
    height = MIN(height, MAX(rowHeight + 2 * menuPadding, above ? aboveSpace : belowSpace));
    CGFloat bottom = above ? NSMinY(anchor) : NSMinY(anchor) - menuGap - height;
    CGFloat inputY = above ? 0 : height + menuGap;
    CGFloat menuY = above ? NSHeight(anchor) + menuGap : 0;
    NSRect frame = NSMakeRect(left, bottom, width, height + menuGap + NSHeight(anchor));
    self.popup = [[FLSelectPanel alloc] initWithContentRect:frame
        styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
    self.popup.delegate = self;
    self.popup.appearance = self.effectiveAppearance;
    self.popup.backgroundColor = NSColor.clearColor;
    self.popup.opaque = NO;
    self.popup.hasShadow = YES;
    self.popup.acceptsMouseMovedEvents = YES;
    NSView *menu = [[NSView alloc] initWithFrame:NSMakeRect(0, menuY, width, height)];
    menu.wantsLayer = YES;
    menu.layer.backgroundColor = (FLIsBlood(self.primary) ? FLBloodContainer() :
        [self.background blendedColorWithFraction:0.02 ofColor:self.ink]).CGColor;
    menu.layer.cornerRadius = 12;
    menu.layer.borderColor = (FLIsBlood(self.primary) ? FLBloodOutline() : [self.ink colorWithAlphaComponent:0.14]).CGColor;
    menu.layer.borderWidth = 1;
    menu.layer.masksToBounds = YES;
    [self.popup.contentView addSubview:menu];

    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSInsetRect(menu.bounds, menuPadding, menuPadding-rowGap/2)];
    scroll.drawsBackground = NO;
    scroll.hasVerticalScroller = YES;
    scroll.autohidesScrollers = YES;
    scroll.scrollerStyle = NSScrollerStyleOverlay;
    self.table = [[FLSelectTable alloc] initWithFrame:scroll.contentView.bounds];
    self.table.headerView = nil;
    self.table.style = NSTableViewStylePlain;
    self.table.backgroundColor = NSColor.clearColor;
    self.table.rowHeight = rowHeight + rowGap;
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
    [menu addSubview:scroll];
    self.empty = [NSTextField labelWithString:self.japanese ? @"該当なし" : @"No matches"];
    self.empty.font = self.font;
    self.empty.textColor = [self.ink colorWithAlphaComponent:0.7];
    self.empty.alignment = NSTextAlignmentCenter;
    self.empty.frame = NSMakeRect(8, height-31, width-16, 20);
    [menu addSubview:self.empty];

    NSTextField *search = [NSTextField new];
    search.bordered = NO;
    search.drawsBackground = NO;
    search.focusRingType = NSFocusRingTypeNone;
    search.usesSingleLineMode = YES;
    search.maximumNumberOfLines = 1;
    search.lineBreakMode = NSLineBreakByClipping;
    search.cell.wraps = NO;
    search.cell.scrollable = YES;
    search.font = self.font;
    search.textColor = self.ink;
    search.placeholderString = self.japanese ? @"検索" : @"Search";
    search.accessibilityLabel = self.accessibilityLabel ?: search.placeholderString;
    search.delegate = self;
    if (self.selection != NSNotFound) search.stringValue = self.accessibilityValue;
    CGFloat fieldHeight = ceil(search.intrinsicContentSize.height);
    search.frame = NSMakeRect(inputX + 11, inputY + floor((NSHeight(anchor)-fieldHeight)/2), MAX(0, NSWidth(anchor)-45), fieldHeight);
    [self.popup.contentView addSubview:search];
    [self filter:@""];
    [self.window addChildWindow:self.popup ordered:NSWindowAbove];
    [self.popup makeKeyAndOrderFront:nil];
    [self.popup makeFirstResponder:search];
    NSTextView *editor = (NSTextView *)search.currentEditor;
    editor.horizontallyResizable = YES;
    editor.textContainer.widthTracksTextView = NO;
    editor.textContainer.containerSize = NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX);
    editor.insertionPointColor = self.ink;
    editor.selectedRange = NSMakeRange(search.stringValue.length, 0);
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(cancelOperation:)
        name:NSApplicationWillResignActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(cancelOperation:)
        name:NSWindowWillStartLiveResizeNotification object:self.window];
    // Dismiss on parent scroll or a second press of the trigger, before AppKit
    // transfers key status and would otherwise reopen the same panel.
    __weak FLSelect *weakSelf = self;
    self.outsideClick = [NSEvent addLocalMonitorForEventsMatchingMask:
        NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown | NSEventMaskScrollWheel handler:^NSEvent *(NSEvent *event) {
        FLSelect *button = weakSelf;
        if (!button) return event;
        if (event.window == button.popup) {
            if (event.type == NSEventTypeLeftMouseDown && NSPointInRect(event.locationInWindow,
                    NSMakeRect(inputX + NSWidth(anchor) - 32, inputY, 32, NSHeight(anchor)))) {
                [button dismissRestoringFocus:YES];
                return nil;
            }
            return event;
        }
        BOOL trigger = event.type == NSEventTypeLeftMouseDown && event.window == button.window &&
            NSPointInRect([button convertPoint:event.locationInWindow fromView:nil], button.bounds);
        [button dismiss];
        return trigger ? nil : event;
    }];
    self.needsDisplay = YES;
}
@end
