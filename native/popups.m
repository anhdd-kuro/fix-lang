#import "segments.h"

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

@interface FLContent : NSView
@property(nonatomic, strong) NSColor *ink;
@property(nonatomic, strong) NSColor *primary;
@property(nonatomic, strong) NSColor *accent;
@end

@implementation FLContent
- (BOOL)isFlipped { return YES; }

- (instancetype)initWithData:(NSDictionary *)data width:(CGFloat)width height:(CGFloat)height {
    self = [super initWithFrame:NSMakeRect(0, 0, width, height)];
    if (self) {
        BOOL dark = [data[@"dark"] boolValue];
        self.appearance = [NSAppearance appearanceNamed:dark ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua];
        self.ink = dark ? NSColor.whiteColor : FLColor(@"#181819", NSColor.labelColor);
        self.primary = FLColor(data[@"primary"], NSColor.controlAccentColor);
        self.accent = FLColor(data[@"accent"], NSColor.selectedTextBackgroundColor);
        self.wantsLayer = YES;
        [self.appearance performAsCurrentDrawingAppearance:^{
            self.layer.backgroundColor = FLColor(data[@"background"], NSColor.windowBackgroundColor).CGColor;
        }];
    }
    return self;
}

- (void)label:(NSString *)text frame:(NSRect)frame {
    NSTextField *label = [NSTextField labelWithString:text];
    label.font = [NSFont systemFontOfSize:12 weight:NSFontWeightSemibold];
    label.textColor = self.ink;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    label.frame = frame;
    [self addSubview:label];
}

- (NSButton *)button:(NSString *)title symbol:(NSString *)symbol frame:(NSRect)frame
              target:(id)target action:(SEL)action {
    NSButton *button = [NSButton buttonWithTitle:title target:target action:action];
    button.image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil];
    button.imagePosition = NSImageLeading;
    button.frame = frame;
    [self addSubview:button];
    return button;
}
@end

@interface FLTrayController : NSObject
@property(nonatomic, strong) NSStatusItem *item;
@property(nonatomic, strong) NSPopover *popover;
@end

@implementation FLTrayController
- (instancetype)initWithStatusItem:(BOOL)install {
    self = [super init];
    if (self) {
        self.popover = [NSPopover new];
        self.popover.behavior = NSPopoverBehaviorTransient;
        self.popover.contentViewController = [NSViewController new];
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

- (void)toggle:(NSButton *)sender {
    if (self.popover.shown) [self.popover performClose:nil];
    else [self.popover showRelativeToRect:sender.bounds ofView:sender preferredEdge:NSRectEdgeMinY];
}

- (void)navigate:(NSButton *)sender {
    [self.popover performClose:nil];
    NSString *action = sender.identifier;
    if ([action isEqual:@"overview"] || [action isEqual:@"settings"] || [action isEqual:@"usage"]) FLAction(@"page", action);
    else FLAction(action, @"");
}

- (void)chooseModel:(NSPopUpButton *)sender {
    if (sender.selectedItem) FLAction(@"model", sender.selectedItem.title);
}

- (void)selectSegment:(FLChoice *)sender {
    NSInteger index = sender.selectedSegment;
    if (index >= 0) FLAction(sender.identifier, sender.values[index]);
}

- (void)segments:(NSString *)key title:(NSString *)title labels:(NSArray *)labels
          values:(NSArray *)values selected:(NSString *)selected in:(FLContent *)view y:(CGFloat)y {
    [view label:title frame:NSMakeRect(16, y, 300, 17)];
    FLChoice *control = [FLChoice choiceWithLabels:labels values:values selected:selected
                                            target:self action:@selector(selectSegment:)];
    control.identifier = key;
    control.accessibilityLabel = title;
    control.frame = NSMakeRect(13, y + 19, 306, 28);
    [view addSubview:control];
}

- (void)update:(NSDictionary *)data {
    BOOL ja = [data[@"language"] isEqual:@"ja"];
    FLContent *view = [[FLContent alloc] initWithData:data width:332 height:378];
    [view label:@"FixLang" frame:NSMakeRect(16, 17, 73, 18)];
    NSButton *profile = [view button:data[@"profile"] ?: @""
                              symbol:@"arrow.triangle.2.circlepath" frame:NSMakeRect(90, 10, 229, 30)
                              target:self action:@selector(navigate:)];
    profile.identifier = @"switch";
    profile.cell.lineBreakMode = NSLineBreakByTruncatingTail;
    profile.toolTip = ja ? @"プロファイルを切り替え" : @"Switch profile";
    profile.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", profile.toolTip, profile.title];

    [self segments:@"language" title:ja ? @"言語" : @"Language" labels:@[@"English", @"日本語"]
            values:@[@"en", @"ja"] selected:data[@"language"] in:view y:50];
    [self segments:@"output" title:ja ? @"出力方法" : @"Output"
            labels:ja ? @[@"直接貼り付け", @"ポップアップ表示"] : @[@"Direct paste", @"Show popup"]
            values:@[@"direct", @"popup"] selected:data[@"output"] in:view y:108];

    NSString *modelLabel = ja ? @"既定のモデル" : @"Default model";
    [view label:modelLabel frame:NSMakeRect(16, 166, 300, 17)];
    NSPopUpButton *picker = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(13, 185, 306, 28) pullsDown:NO];
    [picker addItemsWithTitles:data[@"models"] ?: @[]];
    NSString *model = data[@"model"];
    if (model.length && ![picker itemWithTitle:model]) [picker addItemWithTitle:model];
    if (model.length) [picker selectItemWithTitle:model];
    else [picker selectItem:nil];
    picker.enabled = picker.numberOfItems > 0;
    if (!picker.enabled) [picker addItemWithTitle:ja ? @"モデルがありません" : @"No models available"];
    picker.accessibilityLabel = modelLabel;
    picker.target = self;
    picker.action = @selector(chooseModel:);
    [view addSubview:picker];

    [self segments:@"effort" title:ja ? @"推論の深さ" : @"Reasoning effort"
            labels:ja ? @[@"低", @"中", @"高"] : @[@"Low", @"Medium", @"High"]
            values:@[@"low", @"medium", @"high"] selected:data[@"effort"] in:view y:224];

    NSButton *usage = [view button:data[@"usage"] ?: (ja ? @"使用量" : @"Usage") symbol:@"chart.bar"
                              frame:NSMakeRect(13, 281, 306, 28) target:self action:@selector(navigate:)];
    usage.identifier = @"usage";
    usage.cell.lineBreakMode = NSLineBreakByTruncatingTail;
    NSBox *line = [[NSBox alloc] initWithFrame:NSMakeRect(16, 317, 300, 1)];
    line.boxType = NSBoxSeparator;
    [view addSubview:line];
    [view button:ja ? @"概要" : @"Dashboard" symbol:@"rectangle.grid.2x2"
           frame:NSMakeRect(13, 332, 119, 30) target:self action:@selector(navigate:)].identifier = @"overview";
    [view button:ja ? @"AIに質問" : @"Ask AI" symbol:@"sparkles"
           frame:NSMakeRect(136, 332, 94, 30) target:self action:@selector(navigate:)].identifier = @"ask";
    NSArray *labels = ja ? @[@"設定を開く", @"FixLang を終了"] : @[@"Open Settings", @"Quit FixLang"];
    for (NSInteger i = 0; i < 2; i++) {
        NSButton *button = [view button:@"" symbol:i ? @"power" : @"gearshape"
                                 frame:NSMakeRect(236 + i * 43, 332, 40, 30) target:self action:@selector(navigate:)];
        button.identifier = i ? @"quit" : @"settings";
        button.imagePosition = NSImageOnly;
        button.toolTip = labels[i];
        button.accessibilityLabel = labels[i];
    }
    self.popover.appearance = view.appearance;
    self.popover.contentViewController.view = view;
    self.popover.contentSize = view.frame.size;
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

@interface FLTextScrollView : NSScrollView
@property(nonatomic, strong) NSColor *tint;
@end

@implementation FLTextScrollView
- (void)drawRect:(NSRect)dirtyRect {
    [super drawRect:dirtyRect];
    NSBezierPath *surface = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 0.5, 0.5)
                                                          xRadius:8 yRadius:8];
    [[self.tint colorWithAlphaComponent:0.06] setFill];
    [surface fill];
    [[self.tint colorWithAlphaComponent:0.14] setStroke];
    [surface stroke];
}
@end

static NSTextView *FLText(FLContent *view, NSRect frame, NSString *name, NSString *text, BOOL editable) {
    FLTextScrollView *scroll = [[FLTextScrollView alloc] initWithFrame:frame];
    scroll.tint = view.ink;
    scroll.hasVerticalScroller = YES;
    scroll.autohidesScrollers = YES;
    scroll.drawsBackground = NO;
    NSSize size = scroll.contentSize;
    NSTextView *body = [[(editable ? FLQuestionView.class : NSTextView.class) alloc]
                        initWithFrame:NSMakeRect(0, 0, size.width, size.height)];
    body.minSize = size;
    body.maxSize = NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX);
    body.verticallyResizable = YES;
    body.horizontallyResizable = NO;
    body.autoresizingMask = NSViewWidthSizable;
    body.textContainer.containerSize = NSMakeSize(size.width, CGFLOAT_MAX);
    body.textContainer.widthTracksTextView = YES;
    body.textContainerInset = NSMakeSize(6, 9);
    body.richText = NO;
    body.editable = editable;
    body.selectable = YES;
    body.allowsUndo = editable;
    body.drawsBackground = NO;
    body.font = [NSFont systemFontOfSize:editable ? 15 : 13];
    body.textColor = view.ink;
    body.insertionPointColor = view.primary;
    body.selectedTextAttributes = @{NSBackgroundColorAttributeName:view.accent,
                                    NSForegroundColorAttributeName:view.ink};
    body.accessibilityLabel = name;
    body.string = text ?: @"";
    scroll.documentView = body;
    [view addSubview:scroll];
    return body;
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
@property(nonatomic, strong) NSScrollView *details;
@property(nonatomic, strong) NSTimer *debounce;
@property(nonatomic) BOOL autocomplete;
@property(nonatomic, strong) NSMutableArray<FLPanel *> *results;
@property(nonatomic, strong) NSPanel *busy;
@end

@implementation FLPopupController
- (FLPanel *)panelWithView:(FLContent *)view title:(NSString *)title {
    FLPanel *panel = [[FLPanel alloc] initWithContentRect:view.bounds
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
        backing:NSBackingStoreBuffered defer:NO];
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
    self.details = nil;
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

- (void)toggleDetails:(NSButton *)sender {
    BOOL expand = self.details.hidden;
    CGFloat offset = NSHeight(self.details.frame) + 10;
    if (!expand) offset = -offset;
    NSRect frame = self.ask.frame;
    frame.size.height += offset;
    frame.origin.y -= offset;
    [self.ask setFrame:[self.ask constrainFrameRect:frame toScreen:self.ask.screen] display:NO];
    for (NSView *view in @[self.question.enclosingScrollView, self.send]) {
        [view setFrameOrigin:NSMakePoint(NSMinX(view.frame), NSMinY(view.frame) + offset)];
    }
    sender.image = [NSImage imageWithSystemSymbolName:expand ? @"chevron.down" : @"chevron.right"
                            accessibilityDescription:nil];
    sender.accessibilityExpanded = expand;
    self.details.hidden = !expand;
    [self.ask display];
}

- (void)showAsk:(NSDictionary *)data {
    // A replacement request already owns its context. Don't dismiss it with the old panel.
    [self closeAskSilently];
    BOOL ja = [data[@"language"] isEqual:@"ja"];
    NSString *title = ja ? @"AIに質問" : @"Ask AI";
    BOOL hasText = [data[@"text"] length] > 0;
    CGFloat y = hasText ? 123 : 12;
    FLContent *view = [[FLContent alloc] initWithData:data width:520 height:y + 180];
    if (hasText) {
        NSString *name = [data[@"source"] isEqual:@"clipboard"]
            ? (ja ? @"クリップボードから" : @"From clipboard") : (ja ? @"選択したテキスト" : @"Selected text");
        [view label:name frame:NSMakeRect(16, 13, 488, 18)];
        FLText(view, NSMakeRect(16, 35, 488, 78), name, data[@"text"], NO);
    }
    NSString *disclosure = ja ? @"送信される内容" : @"Request details";
    NSButton *toggle = [view button:disclosure symbol:@"chevron.right" frame:NSMakeRect(12, y, 190, 26)
                              target:self action:@selector(toggleDetails:)];
    toggle.bordered = NO;
    toggle.alignment = NSTextAlignmentLeft;
    toggle.accessibilityExpanded = NO;
    NSString *details = [NSString stringWithFormat:@"%@\n%@\n\n%@\n%@",
        ja ? @"システムプロンプト" : @"System prompt", data[@"system"] ?: @"",
        ja ? @"リクエストのコンテキスト" : @"Request context", data[@"metadata"] ?: @""];
    y += 33;
    self.details = FLText(view, NSMakeRect(16, y, 488, 180), disclosure, details, NO).enclosingScrollView;
    self.details.hidden = YES;
    self.question = (FLQuestionView *)FLText(view, NSMakeRect(16, y, 488, 85),
                                            ja ? @"質問" : @"Question", data[@"question"], YES);
    self.question.placeholder = ja ? @"何でも聞いてください…" : @"Ask anything…";
    self.question.delegate = self;
    self.question.selectedRange = NSMakeRange(self.question.string.length, 0);
    self.autocomplete = [data[@"autocomplete"] isEqual:@"1"];
    self.send = [view button:ja ? @"送信" : @"Send" symbol:@"arrow.up.circle.fill"
                       frame:NSMakeRect(402, y + 97, 105, 32) target:self action:@selector(submit:)];
    self.send.bezelColor = view.primary;
    self.send.enabled = [self.question.string stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length > 0;
    self.ask = [self panelWithView:view title:[data[@"title"] length] ? data[@"title"] : title];
    self.ask.initialFirstResponder = self.question;
    if (self.offscreen) return;
    [NSApp activate];
    [self.ask makeKeyAndOrderFront:nil];
    [self.ask makeFirstResponder:self.question];
}

- (void)setSuggestion:(NSString *)value {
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

- (void)copyAnswer:(NSButton *)sender {
    FLPanel *panel = (FLPanel *)sender.window;
    NSPasteboard *pasteboard = NSPasteboard.generalPasteboard;
    [pasteboard clearContents];
    if ([pasteboard setString:panel.answer forType:NSPasteboardTypeString]) {
        sender.image = [NSImage imageWithSystemSymbolName:@"checkmark" accessibilityDescription:nil];
    }
}

- (void)showResult:(NSDictionary *)data {
    if (!self.results) self.results = [NSMutableArray array];
    if (self.results.count == 5) [self.results.firstObject close];
    BOOL ja = [data[@"language"] isEqual:@"ja"];
    NSString *answer = [data[@"answer"] length] ? data[@"answer"] : data[@"text"] ?: @"";
    NSString *title = [data[@"title"] length] ? data[@"title"] : @"FixLang";
    FLContent *view = [[FLContent alloc] initWithData:data width:520 height:405];
    CGFloat y = 16;
    BOOL ask = [data[@"question"] length] > 0;
    if (ask && [data[@"text"] length]) {
        BOOL clipboard = [data[@"source"] isEqual:@"clipboard"];
        NSString *label = clipboard ? (ja ? @"クリップボードから" : @"From clipboard")
                                    : (ja ? @"選択したテキスト" : @"Selected text");
        [view label:label frame:NSMakeRect(16,y,488,18)];
        FLText(view, NSMakeRect(16, y + 22, 488, 55), label, data[@"text"], NO);
        y += 87;
    }
    if (ask) {
        FLText(view, NSMakeRect(16, y, 488, 63), ja ? @"質問" : @"Question", data[@"question"], NO);
        y += 74;
    }
    NSTextView *result = FLText(view, NSMakeRect(16, y, 488, 345 - y), ja ? @"回答" : @"Answer", answer, NO);
    if (ask) FLMarkdown(result, answer);
    FLPanel *panel = [self panelWithView:view title:title];
    [view button:ja ? @"閉じる" : @"Close" symbol:@"xmark"
           frame:NSMakeRect(294, 357, 103, 32) target:panel action:@selector(performClose:)];
    [view button:ja ? @"コピー" : @"Copy" symbol:@"doc.on.doc"
           frame:NSMakeRect(402, 357, 105, 32) target:self action:@selector(copyAnswer:)];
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
        return tray.popover.contentViewController.view;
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
