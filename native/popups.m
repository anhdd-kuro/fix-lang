#import "segments.h"
#import "BloodPalette.h"
#import "FLSelect.h"

extern BOOL FLComboKey(BOOL enabled);
extern void FLAction(NSString *identifier, NSString *value);

static NSColor *FLColor(NSString *hex, NSColor *fallback) {
    if (![hex hasPrefix:@"#"] || hex.length != 7) return fallback;
    NSScanner *scanner = [NSScanner scannerWithString:[hex substringFromIndex:1]];
    scanner.charactersToBeSkipped = nil;
    unsigned rgb;
    if (![scanner scanHexInt:&rgb] || !scanner.isAtEnd) return fallback;
    return [NSColor colorWithSRGBRed:(rgb >> 16) / 255.0
                               green:((rgb >> 8) & 255) / 255.0
                                blue:(rgb & 255) / 255.0 alpha:1];
}

@interface FLPopupButton : NSButton
@property(nonatomic, strong) NSColor *fill;
@property(nonatomic, strong) NSColor *hover;
@property(nonatomic, strong) NSColor *ink;
@property(nonatomic, strong) NSColor *hoverInk;
@end

@implementation FLPopupButton
- (void)drawRect:(NSRect)dirtyRect {
    if (!self.imageHugsTitle || !self.title.length || !self.image) {
        [super drawRect:dirtyRect];
        return;
    }
    NSImage *icon = [self.image imageWithSymbolConfiguration:
        [NSImageSymbolConfiguration configurationWithPaletteColors:@[self.contentTintColor]]];
    NSAttributedString *title = self.attributedTitle;
    CGFloat gap = 7;
    CGFloat width = MIN(ceil(title.size.width), NSWidth(self.bounds) - 24 - icon.size.width - gap);
    CGFloat x = floor((NSWidth(self.bounds) - width - icon.size.width - gap) / 2);
    [icon drawInRect:NSMakeRect(x, floor(NSMidY(self.bounds) - icon.size.height / 2), icon.size.width, icon.size.height)
            fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
    CGFloat height = ceil(title.size.height);
    [title drawInRect:NSMakeRect(x + icon.size.width + gap, floor(NSMidY(self.bounds) - height / 2), width, height)];
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    for (NSTrackingArea *area in self.trackingAreas)
        if (area.owner == self) [self removeTrackingArea:area];
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingInVisibleRect | NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways
        owner:self userInfo:nil]];
}

- (void)paintHovered:(BOOL)hovered {
    NSColor *color = hovered ? self.hoverInk : self.ink;
    self.layer.backgroundColor = (hovered ? self.hover : self.fill).CGColor;
    self.contentTintColor = color;
    if (!self.title.length) return;
    NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
    style.alignment = self.alignment;
    style.lineBreakMode = NSLineBreakByTruncatingTail;
    self.attributedTitle = [[NSAttributedString alloc] initWithString:self.title attributes:@{
        NSFontAttributeName:self.font, NSForegroundColorAttributeName:color,
        NSParagraphStyleAttributeName:style
    }];
}

- (void)mouseEntered:(NSEvent *)event { if (self.enabled) [self paintHovered:YES]; }
- (void)mouseExited:(NSEvent *)event { [self paintHovered:NO]; }
@end

@interface FLContent : NSView
@property(nonatomic, strong) NSColor *background;
@property(nonatomic, strong) NSColor *ink;
@property(nonatomic, strong) NSColor *muted;
@property(nonatomic, strong) NSColor *primary;
@property(nonatomic, strong) NSColor *accent;
@property(nonatomic, strong) NSColor *card;
@property(nonatomic, strong) NSColor *fill;
@property(nonatomic, strong) NSColor *border;
@end

@implementation FLContent
- (BOOL)isFlipped { return YES; }
- (BOOL)mouseDownCanMoveWindow { return YES; }

- (instancetype)initWithData:(NSDictionary *)data width:(CGFloat)width height:(CGFloat)height {
    self = [super initWithFrame:NSMakeRect(0, 0, width, height)];
    if (self) {
        BOOL dark = [data[@"dark"] boolValue];
        self.appearance = [NSAppearance appearanceNamed:dark ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua];
        self.background = FLColor(data[@"background"], dark ? NSColor.blackColor : NSColor.whiteColor);
        self.ink = dark ? NSColor.whiteColor : FLColor(@"#181819", NSColor.labelColor);
        self.primary = FLColor(data[@"primary"], NSColor.controlAccentColor);
        self.accent = FLColor(data[@"accent"], NSColor.selectedTextBackgroundColor);
        BOOL blood = FLIsBlood(self.primary);
        self.muted = blood ? FLBloodOnSurface() : [self.background blendedColorWithFraction:0.70 ofColor:self.ink];
        self.card = blood ? FLBloodSurface()
                                                         : [self.background blendedColorWithFraction:0.045 ofColor:self.ink];
        self.fill = blood ? FLBloodContainer() : [self.background blendedColorWithFraction:0.095 ofColor:self.ink];
        self.border = blood ? FLBloodOutline() : [self.background blendedColorWithFraction:0.17 ofColor:self.ink];
        self.wantsLayer = YES;
        self.layer.backgroundColor = self.background.CGColor;
    }
    return self;
}

- (NSView *)surface:(NSRect)frame color:(NSColor *)color radius:(CGFloat)radius {
    NSView *surface = [[NSView alloc] initWithFrame:frame];
    surface.wantsLayer = YES;
    surface.layer.backgroundColor = color.CGColor;
    surface.layer.cornerRadius = radius;
    if (FLIsBlood(self.primary) && radius && [color isEqual:self.card]) FLBloodBorder(surface);
    [self addSubview:surface];
    return surface;
}

- (NSTextField *)label:(NSString *)text frame:(NSRect)frame {
    NSTextField *label = [NSTextField labelWithString:text];
    label.font = FLFont(13, NSFontWeightSemibold);
    label.textColor = self.ink;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    CGFloat height = MAX(NSHeight(frame), ceil(label.intrinsicContentSize.height));
    label.frame = NSMakeRect(NSMinX(frame), floor(NSMidY(frame) - height / 2), NSWidth(frame), height);
    if (label.intrinsicContentSize.width > NSWidth(frame)) label.toolTip = text;
    [self addSubview:label];
    return label;
}

- (NSTextField *)caption:(NSString *)text frame:(NSRect)frame {
    NSTextField *label = [self label:text frame:frame];
    label.font = FLFont(12, NSFontWeightMedium);
    label.textColor = self.muted;
    return label;
}

- (FLPopupButton *)button:(NSString *)title symbol:(NSString *)symbol frame:(NSRect)frame
                    target:(id)target action:(SEL)action {
    FLPopupButton *button = [[FLPopupButton alloc] initWithFrame:frame];
    button.title = title;
    button.target = target;
    button.action = action;
    button.bordered = NO;
    button.font = FLFont(13, NSFontWeightSemibold);
    if (symbol) {
        button.image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil];
        button.imagePosition = title.length ? NSImageLeading : NSImageOnly;
    }
    button.wantsLayer = YES;
    button.layer.cornerRadius = 8;
    button.fill = NSColor.clearColor;
    button.hover = [self.fill blendedColorWithFraction:0.04 ofColor:self.ink];
    button.ink = title.length ? self.ink : self.muted;
    button.hoverInk = self.ink;
    [button paintHovered:NO];
    [self addSubview:button];
    return button;
}
@end

@implementation FLEffortCell
- (void)drawBarInside:(NSRect)rect flipped:(BOOL)flipped {
    NSRect bar = NSMakeRect(NSMinX(rect), floor(NSMidY(rect)) - 2, NSWidth(rect), 4);
    [self.track setFill];
    [[NSBezierPath bezierPathWithRoundedRect:bar xRadius:2 yRadius:2] fill];
    bar.size.width *= self.doubleValue / self.maxValue;
    [self.tint setFill];
    [[NSBezierPath bezierPathWithRoundedRect:bar xRadius:2 yRadius:2] fill];
}

- (void)drawKnob:(NSRect)rect {
    NSRect thumb = NSMakeRect(round(NSMidX(rect)) - 6, round(NSMidY(rect)) - 6, 12, 12);
    NSBezierPath *circle = [NSBezierPath bezierPathWithOvalInRect:thumb];
    [self.background setFill];
    [circle fill];
    [self.tint setStroke];
    circle.lineWidth = 1.5;
    [circle stroke];
}

- (void)drawTickMarks {}
@end

@interface FLTrayPanel : NSPanel
@end

@implementation FLTrayPanel
- (BOOL)canBecomeKeyWindow { return YES; }
- (void)cancelOperation:(id)sender { [self close]; }
@end

@interface FLTrayController : NSObject <NSWindowDelegate>
@property(nonatomic, strong) NSStatusItem *item;
@property(nonatomic) BOOL enablingSuggestions;
@property(nonatomic, strong) FLTrayPanel *panel;
@property(nonatomic, strong) id outsideClick, globalClick;
@end

@implementation FLTrayController
- (instancetype)initWithStatusItem:(BOOL)install {
    self = [super init];
    if (self) {
        self.panel = [[FLTrayPanel alloc] initWithContentRect:NSMakeRect(0, 0, 336, 588)
            styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
            backing:NSBackingStoreBuffered defer:NO];
        self.panel.delegate = self;
        self.panel.releasedWhenClosed = NO;
        self.panel.hidesOnDeactivate = NO;
        self.panel.level = NSPopUpMenuWindowLevel;
        self.panel.opaque = NO;
        self.panel.backgroundColor = NSColor.clearColor;
        self.panel.hasShadow = YES;
        self.panel.movable = NO;
        self.panel.collectionBehavior = NSWindowCollectionBehaviorMoveToActiveSpace | NSWindowCollectionBehaviorFullScreenAuxiliary;
        if (!install) return self;
        self.item = [NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
        NSURL *url = [NSBundle.mainBundle URLForResource:@"tray" withExtension:@"png"];
        NSImage *icon = url ? [[NSImage alloc] initWithContentsOfURL:url] : nil;
        icon.size = NSMakeSize(20, 20);
        NSStatusBarButton *button = self.item.button;
        button.image = icon ?: [NSImage imageWithSystemSymbolName:@"textformat" accessibilityDescription:@"FixLang"];
        button.accessibilityLabel = @"FixLang";
        button.target = self;
        button.action = @selector(toggle:);
    }
    return self;
}

- (NSView *)trayContent {
    NSView *content = self.panel.contentView;
    return [content isKindOfClass:NSScrollView.class] ? [(NSScrollView *)content documentView] : content;
}

- (void)fitContent:(NSView *)view toHeight:(CGFloat)available {
    CGFloat height = MIN(available, NSHeight(view.frame));
    NSPoint offset = self.panel.visible ? self.trayContent.visibleRect.origin : NSZeroPoint;
    NSSize size = NSMakeSize(NSWidth(view.frame), height);
    if (height == NSHeight(view.frame)) {
        [self.panel setContentSize:size];
        self.panel.contentView = view;
        return;
    }
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, NSWidth(view.frame), height)];
    scroll.drawsBackground = NO;
    scroll.hasVerticalScroller = YES;
    scroll.scrollerStyle = NSScrollerStyleOverlay;
    scroll.wantsLayer = YES;
    scroll.layer.cornerRadius = 16;
    scroll.layer.masksToBounds = YES;
    self.panel.contentView = scroll;
    [self.panel setContentSize:size];
    scroll.documentView = view;
    [view scrollPoint:offset];
}

- (void)windowWillClose:(NSNotification *)notification {
    [NSNotificationCenter.defaultCenter removeObserver:self name:NSWindowDidResignKeyNotification object:nil];
    if (self.outsideClick) [NSEvent removeMonitor:self.outsideClick];
    self.outsideClick = nil;
    if (self.globalClick) [NSEvent removeMonitor:self.globalClick];
    self.globalClick = nil;
    for (NSView *item in self.trayContent.subviews)
        if ([item isKindOfClass:FLSelect.class]) [(FLSelect *)item cancelOperation:nil];
}

- (void)checkTrayFocus:(NSNotification *)notification {
    // Let AppKit finish switching between the tray and its search panel.
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.panel.visible || self.panel.keyWindow) return;
        for (NSWindow *child in self.panel.childWindows)
            if (child.keyWindow) return;
        [self.panel close];
    });
}

- (void)toggle:(NSButton *)sender {
    if (self.panel.visible) { [self.panel close]; return; }
    FLAction(@"tray-open", @"");
    NSRect anchor = [sender.window convertRectToScreen:[sender convertRect:sender.bounds toView:nil]];
    NSRect screen = NSInsetRect(sender.window.screen.visibleFrame, 4, 4);
    [self fitContent:self.trayContent toHeight:NSHeight(screen)];
    NSRect frame = self.panel.frame;
    CGFloat x = round(NSMidX(anchor) - NSWidth(frame) / 2);
    CGFloat y = MIN(NSMinY(anchor) - 4, NSMaxY(screen)) - NSHeight(frame);
    [self.panel setFrameOrigin:NSMakePoint(MAX(NSMinX(screen), MIN(x, NSMaxX(screen) - NSWidth(frame))),
                                          MAX(NSMinY(screen), y))];
    [self.panel makeKeyAndOrderFront:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(checkTrayFocus:)
        name:NSWindowDidResignKeyNotification object:nil];
    __weak FLTrayController *weakSelf = self;
    NSEventMask clicks = NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown | NSEventMaskOtherMouseDown;
    self.globalClick = [NSEvent addGlobalMonitorForEventsMatchingMask:clicks handler:^(NSEvent *event) {
        (void)event;
        [weakSelf.panel close];
    }];
    self.outsideClick = [NSEvent addLocalMonitorForEventsMatchingMask:clicks handler:^NSEvent *(NSEvent *event) {
        FLTrayController *tray = weakSelf;
        if (event.window != tray.panel && event.window.parentWindow != tray.panel && event.window != tray.item.button.window)
            [tray.panel close];
        return event;
    }];
}

- (void)navigate:(NSButton *)sender {
    [self.panel close];
    NSString *action = sender.identifier;
    if ([action isEqual:@"setup"]) {
        FLAction(@"setup", @"");
        action = @"settings";
    }
    if ([action isEqual:@"overview"] || [action isEqual:@"settings"] || [action isEqual:@"usage"]) FLAction(@"page", action);
    else FLAction(action, @"");
}

- (void)chooseModel:(FLSelect *)sender {
    if (sender.selectedValue.length) FLAction(sender.identifier, sender.selectedValue);
}

- (void)toggleSuggestions:(NSSwitch *)sender {
    BOOL enabling = sender.state == NSControlStateValueOn;
    self.enablingSuggestions = enabling;
    FLAction(enabling ? @"tray-inline-enable" : sender.identifier, enabling ? @"1" : @"0");
}

- (void)selectSegment:(FLChoice *)sender {
    NSInteger index = sender.selectedSegment;
    if (index >= 0) FLAction(sender.identifier, sender.values[index]);
}

- (void)segments:(NSString *)key title:(NSString *)title labels:(NSArray *)labels
          values:(NSArray *)values selected:(NSString *)selected in:(FLContent *)view y:(CGFloat)y {
    FLChoice *control = [FLChoice choiceWithLabels:labels values:values selected:selected
                                            target:self action:@selector(selectSegment:)];
    control.identifier = key;
    control.accessibilityLabel = title;
    [control arrangeForWidth:286 joined:YES compact:YES ink:view.ink muted:view.muted primary:view.primary surface:view.card];
    control.frame = NSMakeRect(25, y, 286, 32);
    [view addSubview:control];
}

- (void)changeEffort:(NSControl *)sender {
    NSInteger index = [sender isKindOfClass:NSSlider.class] ? sender.integerValue : sender.tag;
    FLAction(@"effort", @[@"none", @"low", @"medium", @"high"][index]);
}

- (void)effort:(NSString *)effort in:(FLContent *)view japanese:(BOOL)ja {
    NSString *title = ja ? @"既定の推論の深さ" : @"Global reasoning effort";
    NSArray *labels = ja ? @[@"なし", @"低", @"中", @"高"] : @[@"None", @"Low", @"Medium", @"High"];
    NSUInteger index = [@[@"none", @"low", @"medium", @"high"] indexOfObject:effort];
    if (index == NSNotFound) index = 2;
    [self heading:title in:view y:343 japanese:ja];
    NSSlider *slider = [[NSSlider alloc] initWithFrame:NSMakeRect(22, 364, 292, 24)];
    FLEffortCell *cell = [FLEffortCell new];
    cell.track = FLIsBlood(view.primary) ? view.accent : view.fill;
    cell.tint = view.primary;
    cell.background = view.background;
    slider.cell = cell;
    slider.minValue = 0;
    slider.maxValue = 3;
    slider.numberOfTickMarks = 4;
    slider.allowsTickMarkValuesOnly = YES;
    slider.integerValue = index;
    slider.continuous = NO;
    slider.target = self;
    slider.action = @selector(changeEffort:);
    slider.accessibilityLabel = title;
    slider.accessibilityValueDescription = labels[index];
    [view addSubview:slider];

    for (NSUInteger i = 0; i < labels.count; i++) {
        CGFloat center = NSMinX(slider.frame) + NSMidX([slider rectOfTickMarkAtIndex:i]);
        CGFloat width = i == 2 ? 67 : 57;
        CGFloat x = MAX(17, MIN(319 - width, round(center - width / 2)));
        FLPopupButton *label = [view button:labels[i] symbol:nil frame:NSMakeRect(x, 386, width, 24)
                                     target:self action:@selector(changeEffort:)];
        label.tag = i;
        label.font = FLFont(12, i == index ? NSFontWeightSemibold : NSFontWeightRegular);
        label.ink = i == index ? view.ink : view.muted;
        label.accessibilitySelected = i == index;
        [label paintHovered:NO];
    }
}

- (void)heading:(NSString *)title in:(FLContent *)view y:(CGFloat)y japanese:(BOOL)ja {
    NSTextField *heading = [view label:title frame:NSMakeRect(25, y, 286, 18)];
    NSString *help = ja ? @"このプロファイルの既定値です。設定でプリセットごとに変更できます。"
                        : @"You can override this profile default for each preset in Settings.";
    heading.accessibilityHelp = help;
    heading.toolTip = help;
    NSImageView *hint = [NSImageView imageViewWithImage:
        [NSImage imageWithSystemSymbolName:@"questionmark.circle" accessibilityDescription:help]];
    hint.frame = NSMakeRect(MIN(295, 29 + ceil(heading.intrinsicContentSize.width)), floor(NSMidY(heading.frame) - 8), 16, 16);
    hint.toolTip = help;
    hint.contentTintColor = view.muted;
    [view addSubview:hint];
}

- (void)model:(NSDictionary *)data in:(FLContent *)view japanese:(BOOL)ja {
    NSString *title = ja ? @"既定のモデル" : @"Global model";
    [self heading:title in:view y:268 japanese:ja];
    NSRect frame = NSMakeRect(25, 293, 250, 32);
    NSMutableArray *models = [NSMutableArray arrayWithArray:data[@"models"]];
    NSString *model = data[@"model"] ?: @"";
    if (model.length && ![models containsObject:model]) [models addObject:model];
    if (models.count) {
        FLSelect *picker = [FLSelect selectWithLabels:FLModelLabels(models) values:models selected:model
            background:view.background ink:view.ink primary:view.primary japanese:ja target:self action:@selector(chooseModel:)];
        picker.identifier = @"model";
        picker.frame = frame;
        picker.placeholder = ja ? @"モデルを選択" : @"Choose a model";
        picker.accessibilityLabel = title;
        if (!model.length) picker.toolTip = title;
        [view addSubview:picker];
    } else {
        NSView *field = [view surface:frame color:view.background radius:8];
        field.layer.borderColor = view.border.CGColor;
        field.layer.borderWidth = 1;
        FLPopupButton *connect = [view button:ja ? @"プロバイダーに接続" : @"Connect a provider"
            symbol:@"chevron.down" frame:NSInsetRect(field.frame, 8, 1) target:self action:@selector(navigate:)];
        connect.imagePosition = NSImageTrailing;
        connect.identifier = @"setup";
        connect.alignment = NSTextAlignmentLeft;
        connect.font = FLFont(13, NSFontWeightMedium);
        connect.ink = view.muted;
        [connect paintHovered:NO];
    }
    NSButton *refresh = [view button:@"" symbol:@"arrow.triangle.2.circlepath" frame:NSMakeRect(279, 293, 32, 32)
                                target:self action:@selector(navigate:)];
    refresh.identifier = @"connect/discover";
    refresh.toolTip = ja ? @"モデルを更新" : @"Refresh models";
    refresh.accessibilityLabel = refresh.toolTip;
}

- (void)suggestions:(NSDictionary *)data in:(FLContent *)view japanese:(BOOL)ja {
    [view surface:NSMakeRect(13, 436, 310, 89) color:view.card radius:12];
    NSString *title = ja ? @"ほかのアプリでの入力補完" : @"Suggestions in other apps";
    NSString *setup = data[@"inlineSetup"];
    if (self.enablingSuggestions && setup.length) [self.panel close];
    self.enablingSuggestions = NO;
    NSSwitch *toggle = [NSSwitch new];
    toggle.identifier = @"preset/inline/enabled";
    toggle.accessibilityLabel = title;
    if (setup.length) toggle.accessibilityHelp = setup;
    toggle.target = self;
    toggle.action = @selector(toggleSuggestions:);
    toggle.state = [data[@"inlineEnabled"] boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
    [toggle sizeToFit];
    [toggle setFrameOrigin:NSMakePoint(311 - NSWidth(toggle.frame), 459 - floor(NSHeight(toggle.frame)/2))];
    [view addSubview:toggle];
    NSString *notice = setup.length ? setup : title;
    NSTextField *status = [view label:notice frame:NSMakeRect(25, 449, NSMinX(toggle.frame) - 33, 20)];
    status.accessibilityLabel = notice;
    if (setup.length) status.toolTip = setup;
    CGFloat pickerY = 479;
    if (status.intrinsicContentSize.width > NSWidth(status.frame)) {
        CGFloat lineHeight = ceil(status.intrinsicContentSize.height);
        status.maximumNumberOfLines = 2;
        status.lineBreakMode = NSLineBreakByWordWrapping;
        status.cell.truncatesLastVisibleLine = YES;
        status.frame = NSMakeRect(25, 461 - lineHeight, NSWidth(status.frame), 2 * lineHeight);
        pickerY = 485;
    }

    NSArray *options = data[@"inlineModels"] ?: @[];
    FLSelect *picker = [FLSelect selectWithLabels:FLModelLabels(options) values:options
        selected:data[@"inlineModel"] ?: @"" background:view.background ink:view.ink primary:view.primary
        japanese:ja target:self action:@selector(chooseModel:)];
    picker.identifier = @"preset/inline/model";
    picker.accessibilityLabel = ja ? @"入力補完モデル" : @"Suggestion model";
    picker.placeholder = options.count ? (ja ? @"モデルを選択" : @"Choose a model") :
        (ja ? @"利用可能なモデルなし" : @"No models available");
    picker.frame = NSMakeRect(25, pickerY, 250, 32);
    [view addSubview:picker];
    NSButton *settings = [view button:@"" symbol:setup.length ? @"exclamationmark.circle" : @"slider.horizontal.3" frame:NSMakeRect(279, pickerY, 32, 32)
                                 target:self action:@selector(navigate:)];
    settings.identifier = @"inline-settings";
    settings.toolTip = setup.length ? setup : (ja ? @"アプリとモデルを設定" : @"Manage apps and models");
    settings.accessibilityLabel = settings.toolTip;
}

- (void)update:(NSDictionary *)data {
    BOOL ja = [data[@"language"] isEqual:@"ja"];
    FLContent *view = [[FLContent alloc] initWithData:data width:336 height:588];
    NSButton *overview = [view button:ja ? @"概要" : @"Overview" symbol:@"square.grid.2x2"
                                 frame:NSMakeRect(13, 15, 104, 32)
                                 target:self action:@selector(navigate:)];
    overview.identifier = @"overview";
    overview.imageHugsTitle = YES;
    CGFloat width = ceil(overview.attributedTitle.size.width + overview.image.size.width) + 31;
    [overview setFrameSize:NSMakeSize(MIN(width, 166), 32)];
    NSArray *actions = @[@"updates", @"settings", @"ask", @"quit"];
    NSArray *symbols = @[@"arrow.down.to.line", @"gearshape", @"sparkles", @"power"];
    NSArray *labels = ja ? @[@"アップデートを確認", @"設定を開く", @"AIに質問", @"FixLang を終了"]
                         : @[@"Check for updates", @"Open Settings", @"Ask AI", @"Quit FixLang"];
    for (NSInteger i = 0; i < 4; i++) {
        NSButton *button = [view button:@"" symbol:symbols[i] frame:NSMakeRect(183 + i * 36, 15, 32, 32)
                                 target:self action:@selector(navigate:)];
        button.identifier = actions[i];
        button.toolTip = labels[i];
        button.accessibilityLabel = labels[i];
    }

    [view surface:NSMakeRect(13, 62, 310, 71) color:view.card radius:12];
    [view label:ja ? @"プロバイダー" : @"Providers" frame:NSMakeRect(25, 76, 286, 18)];
    NSString *summary = data[@"usage"];
    if (!summary.length || [summary isEqual:@"Usage"] || [summary isEqual:@"使用量"])
        summary = ja ? @"OpenAI または OpenRouter の使用量を表示" : @"View OpenAI or OpenRouter usage";
    FLPopupButton *usage = [view button:summary symbol:nil frame:NSMakeRect(25, 97, 286, 29)
                                 target:self action:@selector(navigate:)];
    usage.identifier = @"usage";
    usage.ink = view.muted;
    usage.font = FLFont(13, NSFontWeightMedium);
    usage.alignment = NSTextAlignmentLeft;
    usage.toolTip = summary;
    [usage paintHovered:NO];

    [view surface:NSMakeRect(13, 145, 310, 96) color:view.card radius:12];
    [self segments:@"language" title:ja ? @"言語" : @"Language" labels:@[@"English", @"日本語"]
            values:@[@"en", @"ja"] selected:data[@"language"] in:view y:157];
    [self segments:@"output" title:ja ? @"出力方法" : @"Output"
            labels:ja ? @[@"直接ペースト", @"ポップアップ表示"] : @[@"Direct paste", @"Show popup"]
            values:@[@"direct", @"popup"] selected:data[@"output"] in:view y:197];

    [view surface:NSMakeRect(13, 253, 310, 171) color:view.card radius:12];
    [self model:data in:view japanese:ja];
    [self effort:data[@"effort"] in:view japanese:ja];

    [self suggestions:data in:view japanese:ja];
    [view surface:NSMakeRect(13, 537, 310, 38) color:view.card radius:12];
    NSButton *profile = [view button:data[@"profile"] ?: @"" symbol:@"person.crop.circle"
                               frame:NSMakeRect(13, 537, 310, 38) target:self action:@selector(navigate:)];
    profile.imageHugsTitle = YES;
    profile.layer.cornerRadius = 12;
    profile.identifier = @"switch";
    NSString *switchProfile = ja ? @"プロファイルを切り替え" : @"Switch profile";
    profile.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", switchProfile, profile.title];
    profile.toolTip = profile.accessibilityLabel;
    view.layer.cornerRadius = 16;
    view.layer.masksToBounds = YES;
    view.layer.borderWidth = 1;
    view.layer.borderColor = view.border.CGColor;
    self.panel.appearance = view.appearance;
    NSView *previous = self.panel.visible ? self.trayContent : nil;
    NSResponder *focus = previous.window.firstResponder;
    [self fitContent:view toHeight:previous ? NSHeight(self.panel.frame) : NSHeight(view.frame)];
    [FLChoice restoreFrom:previous to:view focus:focus];
}
@end

void FLTray(NSDictionary *data) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ FLTray(data); });
        return;
    }
    static FLTrayController *controller;
    if (!controller) controller = [[FLTrayController alloc] initWithStatusItem:YES];
    [controller update:data];
}

@interface FLQuestionView : NSTextView
@property(nonatomic, copy) NSString *ghost;
@property(nonatomic, copy) NSString *placeholder;
@end

@implementation FLQuestionView
- (BOOL)atEnd {
    NSRange range = self.selectedRange;
    return !self.hasMarkedText && !range.length && range.location == self.string.length;
}

// Paint the suggestion outside text storage so Return, copy and undo only see accepted text.
- (void)drawRect:(NSRect)dirtyRect {
    [super drawRect:dirtyRect];
    if (!self.string.length && !self.hasMarkedText) {
        NSPoint origin = self.textContainerOrigin;
        origin.x += self.textContainer.lineFragmentPadding;
        [self.placeholder drawAtPoint:origin withAttributes:@{
            NSFontAttributeName: self.font,
            NSForegroundColorAttributeName: [self.textColor colorWithAlphaComponent:0.62]
        }];
        return;
    }
    if (!self.ghost.length || !self.atEnd) return;
    NSRect caret = [self firstRectForCharacterRange:self.selectedRange actualRange:NULL];
    NSRect rect = [self convertRect:[self.window convertRectFromScreen:caret] fromView:nil];
    rect.size.width = NSWidth(self.bounds) - NSMinX(rect) - self.textContainerInset.width;
    if (rect.size.width <= 0) return;
    NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
    style.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.ghost drawInRect:rect withAttributes:@{
        NSFontAttributeName: self.font,
        NSForegroundColorAttributeName: [self.textColor colorWithAlphaComponent:0.55],
        NSParagraphStyleAttributeName: style
    }];
}
@end

static NSTextView *FLText(FLContent *view, NSRect frame, NSString *name, NSString *text, BOOL editable) {
    NSTextView *body = [[(editable ? FLQuestionView.class : NSTextView.class) alloc] initWithFrame:frame];
    body.textContainer.lineFragmentPadding = 0;
    body.textContainer.widthTracksTextView = YES;
    body.horizontallyResizable = NO;
    body.verticallyResizable = editable;
    body.maxSize = NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX);
    body.textContainer.containerSize = NSMakeSize(NSWidth(frame), CGFLOAT_MAX);
    body.richText = NO;
    body.editable = editable;
    body.selectable = YES;
    body.allowsUndo = editable;
    body.drawsBackground = NO;
    body.font = FLFont(15, NSFontWeightRegular);
    body.textColor = view.ink;
    body.insertionPointColor = view.primary;
    body.selectedTextAttributes = @{NSBackgroundColorAttributeName:view.accent,
                                    NSForegroundColorAttributeName:view.ink};
    body.accessibilityLabel = name;
    body.string = text ?: @"";
    return body;
}

static CGFloat FLFitText(NSTextView *body) {
    [body.layoutManager ensureLayoutForTextContainer:body.textContainer];
    CGFloat height = ceil(NSHeight([body.layoutManager usedRectForTextContainer:body.textContainer])) + 3;
    [body setFrameSize:NSMakeSize(NSWidth(body.frame), height)];
    return height;
}

// Apply only text styles. Keep provider-supplied links and attachments inert.
static void FLMarkdown(NSTextView *body, NSString *answer) {
    NSAttributedStringMarkdownParsingOptions *options = [NSAttributedStringMarkdownParsingOptions new];
    options.interpretedSyntax = NSAttributedStringMarkdownInterpretedSyntaxInlineOnlyPreservingWhitespace;
    NSAttributedString *source = [[NSAttributedString alloc] initWithMarkdownString:answer
                                                   options:options baseURL:nil error:nil];
    if (!source.length) return;
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:source.string
        attributes:@{ NSFontAttributeName:body.font, NSForegroundColorAttributeName:body.textColor }];
    [source enumerateAttribute:NSInlinePresentationIntentAttributeName inRange:NSMakeRange(0, source.length)
        options:0 usingBlock:^(NSNumber *number, NSRange range, BOOL *stop) {
        (void)stop;
        NSInteger flags = number.integerValue;
        if (!flags) return;
        NSFont *font = flags & NSInlinePresentationIntentCode ?
            [NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightRegular] : body.font;
        if (flags & NSInlinePresentationIntentStronglyEmphasized)
            font = [NSFontManager.sharedFontManager convertFont:font toHaveTrait:NSBoldFontMask];
        if (flags & NSInlinePresentationIntentEmphasized)
            font = [NSFontManager.sharedFontManager convertFont:font toHaveTrait:NSItalicFontMask];
        [text addAttribute:NSFontAttributeName value:font range:range];
        if (flags & NSInlinePresentationIntentStrikethrough)
            [text addAttribute:NSStrikethroughStyleAttributeName value:@1 range:range];
    }];
    [body.textStorage setAttributedString:text];
}

// One scroll area for the transcript keeps the editor and footer reachable with long prompts.
@interface FLTranscript : FLContent
@property(nonatomic, weak) NSView *editor;
@end

@implementation FLTranscript
- (NSImage *)arrowExpanded:(BOOL)expanded {
    NSImage *arrow = [NSImage imageWithSystemSymbolName:expanded ? @"arrowtriangle.down.fill" : @"arrowtriangle.right.fill"
                              accessibilityDescription:nil];
    return [arrow imageWithSymbolConfiguration:
        [NSImageSymbolConfiguration configurationWithPointSize:9 weight:NSFontWeightMedium]];
}

+ (instancetype)inView:(FLContent *)view data:(NSDictionary *)data height:(CGFloat)height {
    NSRect frame = NSMakeRect(16, 48, NSWidth(view.bounds) - 32, height);
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:frame];
    scroll.drawsBackground = NO;
    scroll.hasVerticalScroller = YES;
    FLTranscript *transcript = [[self alloc] initWithData:data width:scroll.contentSize.width height:0];
    scroll.documentView = transcript;
    [view addSubview:scroll];
    return transcript;
}

- (void)arrange {
    CGFloat y = 0;
    for (NSView *row in self.subviews) {
        if (y) y += 8;
        [row setFrameOrigin:NSMakePoint(NSMinX(row.frame), y)];
        y += NSHeight(row.frame);
    }
    [self setFrameSize:NSMakeSize(NSWidth(self.bounds), y)];
    if (self.editor) {
        NSScrollView *scroll = self.enclosingScrollView;
        CGFloat height = MIN(y, 172);
        [scroll setFrameSize:NSMakeSize(NSWidth(scroll.frame), height)];
        CGFloat top = NSMaxY(scroll.frame) + (height ? 8 : 0);
        self.editor.frame = NSMakeRect(16, top, NSWidth(scroll.frame), 340 - top);
    }
}

- (void)toggle:(NSButton *)sender {
    NSView *row = sender.superview;
    NSTextView *text = row.subviews.lastObject;
    BOOL expand = text.hidden;
    text.hidden = !expand;
    sender.image = [self arrowExpanded:expand];
    sender.accessibilityExpanded = expand;
    [row setFrameSize:NSMakeSize(NSWidth(row.frame), expand ? 48 + FLFitText(text) : 36)];
    [self arrange];
    [sender scrollRectToVisible:sender.bounds];
}

- (void)fold:(NSString *)name text:(NSString *)text {
    if (!text.length) return;
    CGFloat width = NSWidth(self.bounds);
    FLContent *row = [[FLContent alloc] initWithFrame:NSMakeRect(0, 0, width, 36)];
    row.wantsLayer = YES;
    row.layer.cornerRadius = 8;
    row.layer.backgroundColor = self.card.CGColor;
    FLPopupButton *button = [self button:[name stringByAppendingString:@" …"] symbol:nil
        frame:NSMakeRect(11, 0, width - 22, 36) target:self action:@selector(toggle:)];
    button.alignment = NSTextAlignmentLeft;
    button.image = [self arrowExpanded:NO];
    button.imagePosition = NSImageLeading;
    button.accessibilityExpanded = NO;
    button.accessibilityLabel = name;
    [button paintHovered:NO];
    [row addSubview:button];
    NSTextView *body = FLText(self, NSMakeRect(12, 36, width - 24, 1), name, text, NO);
    body.font = [NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightRegular];
    body.hidden = YES;
    [row addSubview:body];
    [self addSubview:row];
}

- (void)question:(NSString *)question name:(NSString *)name {
    CGFloat width = NSWidth(self.bounds);
    NSFont *font = FLFont(15, NSFontWeightRegular);
    CGFloat bubbleWidth = MIN(floor(0.8 * width), MAX(100, 26 + ceil([question sizeWithAttributes:@{NSFontAttributeName:font}].width)));
    FLContent *bubble = [[FLContent alloc] initWithFrame:NSMakeRect(width - bubbleWidth, 0, bubbleWidth, 68)];
    bubble.wantsLayer = YES;
    bubble.layer.cornerRadius = 12;
    bubble.layer.backgroundColor = self.fill.CGColor;
    bubble.muted = self.muted;
    [bubble caption:name frame:NSMakeRect(12, 12, bubbleWidth - 24, 16)];
    NSTextView *text = FLText(self, NSMakeRect(12, 32, bubbleWidth - 24, 24), name, question, NO);
    [bubble setFrameSize:NSMakeSize(bubbleWidth, 44 + MAX(24, FLFitText(text)))];
    [bubble addSubview:text];
    [self addSubview:bubble];
}

- (void)answer:(NSString *)answer name:(NSString *)name ask:(BOOL)ask data:(NSDictionary *)data {
    CGFloat width = NSWidth(self.bounds);
    if (ask) [self caption:name frame:NSMakeRect(0, 0, width, 16)];
    NSTextView *body = FLText(self, NSMakeRect(0, 0, width, 24), name, answer, NO);
    if (ask && ![data[@"markdown"] isEqual:@"0"]) FLMarkdown(body, answer);
    FLFitText(body);
    [self addSubview:body];
    [self arrange];
}
@end

@interface FLPanel : NSPanel
@property(nonatomic, copy) NSString *answer;
@end

@implementation FLPanel
- (void)cancelOperation:(id)sender {
    [self close];
}
@end

@interface FLPopupController : NSObject <NSTextViewDelegate, NSWindowDelegate>
@property(nonatomic) BOOL offscreen;
@property(nonatomic, strong) FLPanel *ask;
@property(nonatomic, strong) FLQuestionView *question;
@property(nonatomic, strong) NSButton *send;
@property(nonatomic, weak) NSTextField *hints;
@property(nonatomic, copy) NSString *defaultHints;
@property(nonatomic, copy) NSString *suggestionHints;
@property(nonatomic, strong) NSTimer *debounce;
@property(nonatomic) BOOL autocomplete;
@property(nonatomic, strong) NSMutableArray<FLPanel *> *results;
@property(nonatomic, strong) NSPanel *busy;
@end

@implementation FLPopupController
- (FLPanel *)panelWithView:(FLContent *)view title:(NSString *)title {
    FLPanel *panel = [[FLPanel alloc] initWithContentRect:view.bounds
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskFullSizeContentView
        backing:NSBackingStoreBuffered defer:NO];
    panel.titlebarAppearsTransparent = YES;
    panel.titleVisibility = NSWindowTitleHidden;
    panel.titlebarSeparatorStyle = NSTitlebarSeparatorStyleNone;
    panel.movableByWindowBackground = YES;
    panel.backgroundColor = view.background;
    NSTextField *header = [view label:title frame:NSMakeRect(96, 12, NSWidth(view.bounds) - 192, 18)];
    header.alignment = NSTextAlignmentCenter;
    header.toolTip = title;
    panel.releasedWhenClosed = NO;
    panel.hidesOnDeactivate = NO;
    panel.level = NSFloatingWindowLevel;
    panel.collectionBehavior = NSWindowCollectionBehaviorMoveToActiveSpace | NSWindowCollectionBehaviorFullScreenAuxiliary;
    panel.appearance = view.appearance;
    panel.title = title;
    panel.contentView = view;
    panel.delegate = self;
    [panel center];
    return panel;
}

- (void)windowWillClose:(NSNotification *)notification {
    FLPanel *panel = notification.object;
    if (panel != self.ask) {
        [self.results removeObject:panel];
        return;
    }
    [self clearAsk];
    FLAction(@"dismiss", @"");
}

- (void)clearAsk {
    [self.debounce invalidate];
    self.debounce = nil;
    self.question.delegate = nil;
    self.question = nil;
    self.send = nil;
    self.hints = nil;
    self.ask = nil;
    self.autocomplete = NO;
}

- (void)closeAskSilently {
    self.ask.delegate = nil;
    [self.ask close];
    [self clearAsk];
}

- (void)submit:(id)sender {
    NSString *question = self.question.string.copy;
    if (![question stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length) return;
    [self closeAskSilently];
    FLAction(@"submit", question);
}

- (void)showAsk:(NSDictionary *)data {
    // A replacement request already owns its context. Don't dismiss it with the old panel.
    [self closeAskSilently];
    BOOL ja = [data[@"language"] isEqual:@"ja"];
    NSString *title = [data[@"title"] length] ? data[@"title"] : (ja ? @"AIに質問" : @"Ask AI");
    FLContent *view = [[FLContent alloc] initWithData:data width:620 height:380];
    FLTranscript *transcript = [FLTranscript inView:view data:data height:172];
    BOOL clipboard = [data[@"source"] isEqual:@"clipboard"];
    [transcript fold:clipboard ? (ja ? @"クリップボードから" : @"From clipboard")
                               : (ja ? @"選択したテキスト" : @"Selected text") text:data[@"text"]];
    [transcript fold:ja ? @"システムプロンプト" : @"System prompt" text:data[@"system"]];
    [transcript fold:ja ? @"リクエストのコンテキスト" : @"Context directives" text:data[@"metadata"]];

    FLContent *editor = [[FLContent alloc] initWithData:data width:588 height:112];
    editor.layer.cornerRadius = 12;
    editor.layer.backgroundColor = (FLIsBlood(view.primary) ? view.background : view.fill).CGColor;
    editor.layer.borderColor = view.primary.CGColor;
    editor.layer.borderWidth = 2;
    [view addSubview:editor];
    transcript.editor = editor;
    [transcript arrange];
    NSString *name = ja ? @"質問内容" : @"Question";
    [editor label:name frame:NSMakeRect(12, 12, 450, 18)];
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(12, 40, 564, NSHeight(editor.bounds) - 52)];
    scroll.hasVerticalScroller = YES;
    scroll.autohidesScrollers = YES;
    scroll.drawsBackground = NO;
    scroll.autoresizingMask = NSViewHeightSizable;
    [editor addSubview:scroll];
    NSSize size = scroll.contentSize;
    self.question = (FLQuestionView *)FLText(view, NSMakeRect(0, 0, size.width, size.height), name, data[@"question"], YES);
    self.question.autoresizingMask = NSViewWidthSizable;
    self.question.placeholder = ja ? @"何でも聞いてください…" : @"Ask anything…";
    self.question.delegate = self;
    scroll.documentView = self.question;
    self.question.selectedRange = NSMakeRange(self.question.string.length, 0);
    self.autocomplete = [data[@"autocomplete"] isEqual:@"1"];
    self.send = [editor button:@"" symbol:@"arrow.up.circle.fill" frame:NSMakeRect(548, 5, 32, 32)
                         target:self action:@selector(submit:)];
    self.send.toolTip = ja ? @"送信" : @"Send";
    self.send.accessibilityLabel = self.send.toolTip;
    self.send.enabled = [self.question.string stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length > 0;

    self.hints = [view caption:ja ? @"Enterで送信、Shift+Enterで改行    Escで閉じる"
                                  : @"Enter to send, Shift+Enter for a new line    Esc to close"
                        frame:NSMakeRect(16, 352, 390, 17)];
    self.defaultHints = self.hints.stringValue;
    self.suggestionHints = ja ? @"Enterで送信    Tabで確定    Escで候補を閉じる"
                              : @"Enter to send    Tab to accept    Esc to dismiss suggestion";
    NSUInteger count = [data[@"text"] length];
    if (count) {
        NSString *number = [NSNumberFormatter localizedStringFromNumber:@(count) numberStyle:NSNumberFormatterDecimalStyle];
        NSString *summary = ja ? [NSString stringWithFormat:@"コンテキストを添付 · %@ 文字", number]
                               : [NSString stringWithFormat:@"Context attached · %@ %@", number, count == 1 ? @"char" : @"chars"];
        [view caption:summary frame:NSMakeRect(407, 352, 197, 17)].alignment = NSTextAlignmentRight;
    }
    self.ask = [self panelWithView:view title:title];
    self.ask.initialFirstResponder = self.question;
    if (self.offscreen) return;
    [NSApp activate];
    [self.ask makeKeyAndOrderFront:nil];
    [self.ask makeFirstResponder:self.question];
}

- (void)setSuggestion:(NSString *)value {
    self.hints.stringValue = value.length ? self.suggestionHints : self.defaultHints;
    self.question.ghost = value;
    self.question.needsDisplay = YES;
}

- (void)textDidChange:(NSNotification *)notification {
    [self setSuggestion:nil];
    [self.debounce invalidate];
    NSString *question = self.question.string.copy;
    self.send.enabled = [question stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length > 0;
    if (!self.autocomplete || !self.send.enabled || !self.question.atEnd) return;
    self.debounce = [NSTimer scheduledTimerWithTimeInterval:0.3 repeats:NO block:^(NSTimer *timer) {
        if (timer != self.debounce) return;
        self.debounce = nil;
        if (self.question.atEnd && [self.question.string isEqual:question]) FLAction(@"typing", question);
    }];
}

- (void)textViewDidChangeSelection:(NSNotification *)notification {
    if (!self.question.atEnd) [self setSuggestion:nil];
}

- (BOOL)textView:(NSTextView *)view doCommandBySelector:(SEL)command {
    if (view.hasMarkedText) return NO;
    if (command == @selector(insertNewline:)) {
        if (NSEvent.modifierFlags & NSEventModifierFlagShift) [view insertNewlineIgnoringFieldEditor:self];
        else [self submit:view];
    } else if (command == @selector(cancelOperation:)) {
        if (self.question.ghost.length) [self setSuggestion:nil];
        else [self.ask close];
    } else if (command == @selector(insertTab:)) {
        if (self.question.ghost.length && self.question.atEnd)
            [view insertText:self.question.ghost replacementRange:view.selectedRange];
        else [self.ask selectNextKeyView:view];
    } else return NO;
    return YES;
}

- (void)copyAnswer:(FLPopupButton *)sender {
    FLPanel *panel = (FLPanel *)sender.window;
    NSPasteboard *pasteboard = NSPasteboard.generalPasteboard;
    [pasteboard clearContents];
    if ([pasteboard setString:panel.answer forType:NSPasteboardTypeString]) {
        sender.image = [NSImage imageWithSystemSymbolName:@"checkmark" accessibilityDescription:nil];
        sender.imagePosition = NSImageOnly;
        sender.accessibilityLabel = [sender.title isEqual:@"コピー"] ? @"コピーしました" : @"Copied";
    }
}

- (void)showResult:(NSDictionary *)data {
    if (!self.results) self.results = [NSMutableArray array];
    if (self.results.count == 5) [self.results.firstObject close];
    BOOL ja = [data[@"language"] isEqual:@"ja"];
    BOOL ask = [data[@"question"] length] > 0;
    NSString *answer = [data[@"answer"] length] ? data[@"answer"] : data[@"text"] ?: @"";
    NSString *title = [data[@"title"] length] ? data[@"title"] : @"FixLang";
    // Paste failures carry their own title, without a transform payload.
    if (!ask && data[@"kind"] && data[@"source"])
        title = [title stringByAppendingString:ja ? @"の結果" : @" result"];
    CGFloat height = ask ? 420 : 400;
    FLContent *view = [[FLContent alloc] initWithData:data width:560 height:height];
    FLTranscript *transcript = [FLTranscript inView:view data:data height:height - 113];
    if (ask) {
        BOOL clipboard = [data[@"source"] isEqual:@"clipboard"];
        [transcript fold:clipboard ? (ja ? @"クリップボードから" : @"From clipboard") : (ja ? @"入力" : @"Input")
                    text:data[@"text"]];
        [transcript question:data[@"question"] name:ja ? @"質問内容" : @"Question"];
    }
    [transcript answer:answer name:ja ? @"回答" : @"Answer" ask:ask data:data];

    FLPanel *panel = [self panelWithView:view title:title];
    [view surface:NSMakeRect(0, height - 57, 560, 1) color:view.border radius:0];
    if (!ask) {
        [view caption:ja ? @"元のテキストは変更されていません。" : @"Result only — the source text was not changed."
                frame:NSMakeRect(16, height - 36, 372, 17)];
    }
    CGFloat copyWidth = ja ? 68 : 57;
    FLPopupButton *close = [view button:ja ? @"閉じる" : @"Close" symbol:nil
        frame:NSMakeRect(476 - copyWidth, height - 44, 60, 32) target:panel action:@selector(performClose:)];
    close.layer.borderColor = view.border.CGColor;
    close.layer.borderWidth = 1;
    close.fill = view.card;
    [close paintHovered:NO];
    FLPopupButton *copy = [view button:ja ? @"コピー" : @"Copy" symbol:nil
        frame:NSMakeRect(544 - copyWidth, height - 44, copyWidth, 32) target:self action:@selector(copyAnswer:)];
    copy.fill = view.primary;
    copy.ink = FLContrastInk(view.primary);
    copy.hoverInk = copy.ink;
    copy.hover = [view.primary blendedColorWithFraction:0.12 ofColor:
                  [copy.ink isEqual:NSColor.whiteColor] ? NSColor.blackColor : NSColor.whiteColor];
    [copy paintHovered:NO];
    panel.answer = answer;
    NSRect frame = panel.frame;
    for (NSUInteger i = 0; i < 5; i++) {
        NSRect candidate = NSOffsetRect(frame, (CGFloat)i * 24 - 48, 48 - (CGFloat)i * 24);
        candidate = [panel constrainFrameRect:candidate toScreen:panel.screen];
        BOOL occupied = NO;
        for (NSPanel *other in self.results) {
            if (NSEqualPoints(other.frame.origin, candidate.origin)) occupied = YES;
        }
        if (!occupied) {
            [panel setFrame:candidate display:NO];
            break;
        }
    }
    [self.results addObject:panel];
    if (self.offscreen) return;
    [NSApp activate];
    [panel makeKeyAndOrderFront:nil];
}

- (void)cancelCombo:(id)sender {
    FLAction(@"key/cancel", @"");
}

- (void)showBusy:(NSDictionary *)data {
    [self.busy orderOut:nil];
    NSString *progress = data[@"progress"];
    BOOL combo = progress.length > 0;
    BOOL shortcut = FLComboKey(combo);
    FLContent *view = [[FLContent alloc] initWithData:data width:combo ? 234 : 54 height:54];
    if (combo) {
        [view label:progress frame:NSMakeRect(52, 19, 48, 18)];
        NSString *title = [data[@"language"] isEqual:@"ja"] ? @"中止" : @"Cancel";
        if (shortcut) title = [title stringByAppendingString:@"  ⌃⎋"];
        [view button:title symbol:@"xmark" frame:NSMakeRect(98, 11, 126, 32) target:self action:@selector(cancelCombo:)];
    }
    view.layer.cornerRadius = 14;
    NSProgressIndicator *indicator = [[NSProgressIndicator alloc] initWithFrame:NSMakeRect(11, 11, 32, 32)];
    indicator.style = NSProgressIndicatorStyleSpinning;
    indicator.indeterminate = YES;
    indicator.accessibilityLabel = [data[@"language"] isEqual:@"ja"] ? @"処理中" : @"Working";
    [view addSubview:indicator];
    NSPanel *panel = [[NSPanel alloc] initWithContentRect:view.bounds
        styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
        backing:NSBackingStoreBuffered defer:NO];
    panel.hidesOnDeactivate = NO;
    panel.ignoresMouseEvents = !combo;
    panel.level = NSFloatingWindowLevel;
    panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
    panel.opaque = NO;
    panel.backgroundColor = NSColor.clearColor;
    panel.contentView = view;
    NSRect visible = NSScreen.mainScreen.visibleFrame;
    [panel setFrameOrigin:NSMakePoint(NSMidX(visible) - NSWidth(view.bounds) / 2, NSMinY(visible) + 48)];
    self.busy = panel;
    [panel orderFrontRegardless];
    [indicator startAnimation:nil];
}

- (void)update:(NSDictionary *)data {
    NSString *kind = data[@"kind"];
    if ([kind isEqual:@"busy"]) [self showBusy:data];
    else if ([kind isEqual:@"idle"]) {
        [self.busy orderOut:nil];
        self.busy = nil;
        FLComboKey(NO);
    } else if ([kind isEqual:@"ask"]) [self showAsk:data];
    else if ([kind isEqual:@"result"]) [self showResult:data];
    else if ([kind isEqual:@"ghost"] && self.autocomplete && self.question.atEnd &&
             [self.question.string isEqual:data[@"question"]]) {
        [self setSuggestion:data[@"answer"]];
    }
}
@end

void FLPopup(NSDictionary *data) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ FLPopup(data); });
        return;
    }
    static FLPopupController *controller;
    if (!controller) controller = [FLPopupController new];
    [controller update:data];
}

// Render the actual controls with no status item, activation or pasteboard access.
NSView *FLPreview(NSDictionary *data, NSString *kind) {
    if ([kind isEqual:@"tray"]) {
        FLTrayController *tray = [[FLTrayController alloc] initWithStatusItem:NO];
        [tray update:data];
        return tray.panel.contentView;
    }
    FLPopupController *popup = [FLPopupController new];
    popup.offscreen = YES;
    if ([kind isEqual:@"ask"]) {
        [popup showAsk:data];
        return popup.ask.contentView;
    }
    [popup showResult:data];
    return popup.results.lastObject.contentView;
}
