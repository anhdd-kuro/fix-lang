#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>
#import <Security/Security.h>

extern NSDictionary *FLBind(NSDictionary *);
extern NSDictionary *FLSelection(void);
extern BOOL FLPaste(NSString *);
extern BOOL FLTrusted(void);
extern NSView *FLWidget(NSDictionary *, CGFloat, NSColor *, NSColor *, NSColor *, NSColor *, NSColor *, BOOL);
extern void FLFlushSettings(NSView *document);
extern void FLTray(NSDictionary *);
extern void FLPopup(NSDictionary *);
extern NSView *FLPreview(NSDictionary *, NSString *);

static NSWindow *window;
static NSScrollView *scroll;
static NSDictionary *screen;
static NSMutableArray *events;
static NSString *directory;
static BOOL testing;
static NSData *reply;

static NSData *bytes(NSString *s) { return [s dataUsingEncoding:NSUTF8StringEncoding]; }
static NSString *string(NSData *d) { return d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : nil; }
static NSString *json(id obj) { return string([NSJSONSerialization dataWithJSONObject:obj options:0 error:nil]); }
static id decode(NSString *s) { return [NSJSONSerialization JSONObjectWithData:bytes(s) options:0 error:nil]; }

static void enqueue(NSString *identifier, NSString *value) {
    if (!identifier.length) return;
    [events addObject:@{@"id":identifier, @"value":value ?: @""}];
    [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint
        modifierFlags:0 timestamp:0 windowNumber:0 context:nil subtype:0 data1:0 data2:0] atStart:NO];
}
void FLQueueEdit(NSString *identifier, NSString *value) {
    enqueue(identifier, value);
}
void FLAction(NSString *identifier, NSString *value) {
    FLFlushSettings(scroll.documentView);
    enqueue(identifier, value);
}
void FLPasteFailed(NSString *text) {
    if(testing) return;
    BOOL ja=[screen[@"language"] isEqual:@"ja"];
    FLPopup(@{@"kind":@"result", @"title":ja ? @"ペーストできませんでした" : @"Couldn’t paste",
              @"answer":text, @"language":screen[@"language"], @"background":screen[@"background"],
              @"primary":screen[@"primary"], @"accent":screen[@"accent"], @"dark":screen[@"dark"]});
}
void FLShortcut(NSString *identifier, NSString *appName, NSString *bundleID) {
    FLAction([@"key/" stringByAppendingString:identifier],
             json(@{@"app":appName ?: @"", @"bundle":bundleID ?: @""}));
}

static NSColor *color(NSString *hex) {
    unsigned n=0;
    NSScanner *scanner=[NSScanner scannerWithString:hex];
    [scanner scanString:@"#" intoString:nil];
    [scanner scanHexInt:&n];
    return [NSColor colorWithSRGBRed:((n>>16)&255)/255. green:((n>>8)&255)/255. blue:(n&255)/255. alpha:1];
}

@interface FLCanvas : NSView
@end
@implementation FLCanvas
- (BOOL)isFlipped { return YES; }
- (BOOL)mouseDownCanMoveWindow { return YES; }
@end

@interface FLRailItem : NSButton
@property NSColor *hover;
@property BOOL chosen;
@property NSString *targetPage;
@end
@implementation FLRailItem
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    for (NSTrackingArea *area in self.trackingAreas) if (area.owner==self) [self removeTrackingArea:area];
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingInVisibleRect|NSTrackingMouseEnteredAndExited|NSTrackingActiveInActiveApp
        owner:self userInfo:nil]];
}
- (void)mouseEntered:(NSEvent *)e { if (!self.chosen) self.layer.backgroundColor=self.hover.CGColor; }
- (void)mouseExited:(NSEvent *)e { if (!self.chosen) self.layer.backgroundColor=nil; }
- (NSView *)hitTest:(NSPoint)point { return [super hitTest:point] ? self : nil; }
- (void)pick:(id)sender { [self.window makeFirstResponder:nil]; FLAction(@"page",self.targetPage); }
@end

static void paint(NSView *v, NSColor *c) {
    v.wantsLayer=YES;
    v.layer.backgroundColor=c.CGColor;
}
static void render(NSDictionary *d) {
    CGFloat offset=[screen[@"route"] isEqual:d[@"route"]] ? scroll.contentView.bounds.origin.y : 0;
    screen=d;
    BOOL dark=[d[@"dark"] boolValue];
    window.appearance=[NSAppearance appearanceNamed:dark?NSAppearanceNameDarkAqua:NSAppearanceNameAqua];
    NSColor *bg=color(d[@"background"]), *primary=color(d[@"primary"]), *selected=color(d[@"accent"]);
    NSColor *ink=dark?NSColor.whiteColor:color(@"#181819");
    NSColor *muted=[bg blendedColorWithFraction:0.68 ofColor:ink];
    NSColor *card=[d[@"accent"] isEqual:@"#5A2236"] ? color(@"#141414") : [bg blendedColorWithFraction:0.044 ofColor:ink];
    window.backgroundColor=bg;
    NSSize size=window.contentView.bounds.size;
    CGFloat w=size.width,h=size.height,rail=82;
    FLCanvas *root=[[FLCanvas alloc] initWithFrame:NSMakeRect(0,0,w,h)];
    window.contentView=root;
    paint(root,bg);
    NSView *sidebar=[[FLCanvas alloc] initWithFrame:NSMakeRect(0,0,rail,h)];
    [root addSubview:sidebar];
    paint(sidebar,card);
    CGFloat pitch=MIN(72, (h-54)/8);
    NSInteger i=0;
    for (NSDictionary *item in d[@"rail"]) {
        CGFloat top=i==7 ? h-pitch-5 : 41+i*pitch;
        FLRailItem *b=[[FLRailItem alloc] initWithFrame:NSMakeRect(4,top,rail-8,pitch-7)];
        b.title=@"";
        b.targetPage=item[@"id"];
        b.chosen=[b.targetPage isEqual:d[@"page"]];
        b.bordered=NO;
        b.target=b;
        b.action=@selector(pick:);
        b.hover=[bg blendedColorWithFraction:0.115 ofColor:ink];
        b.wantsLayer=YES;
        b.layer.cornerRadius=10;
        if(b.chosen) paint(b,selected);
        [b setAccessibilityLabel:item[@"text"]];
        [b setAccessibilitySelected:b.chosen];
        NSImage *icon=[NSImage imageWithSystemSymbolName:item[@"value"] accessibilityDescription:nil];
        NSImageView *iv=[NSImageView imageViewWithImage:icon];
        CGFloat y=(pitch-7-39)/2;
        iv.frame=NSMakeRect(27,y,20,19);
        iv.contentTintColor=b.chosen?ink:muted;
        [b addSubview:iv];
        NSTextField *label=[NSTextField labelWithString:item[@"text"]];
        label.alignment=NSTextAlignmentCenter;
        label.textColor=ink;
        label.font=[NSFont systemFontOfSize:11 weight:b.chosen?NSFontWeightSemibold:NSFontWeightRegular];
        label.frame=NSMakeRect(0,y+25,rail-8,14);
        [b addSubview:label];
        [sidebar addSubview:b];
        i++;
    }
    CGFloat left=rail+24, inner=w-left-24;
    NSTextField *heading=[NSTextField labelWithString:d[@"title"]];
    heading.font=[NSFont systemFontOfSize:19 weight:NSFontWeightSemibold];
    heading.textColor=ink;
    heading.frame=NSMakeRect(left,16,inner,27);
    [root addSubview:heading];
    scroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(rail,56,w-rail,h-56)];
    scroll.hasVerticalScroller=YES;
    scroll.drawsBackground=NO;
    scroll.scrollerStyle=NSScrollerStyleOverlay;
    FLCanvas *doc=[[FLCanvas alloc] initWithFrame:NSMakeRect(0,0,w-rail,1)];
    CGFloat y=4;
    for(NSDictionary *spec in d[@"widgets"]){
        NSView *view=FLWidget(spec,inner,ink,muted,primary,card,selected,[d[@"locked"] boolValue]);
        if(!view) continue;
        view.identifier=spec[@"id"];
        if([spec[@"kind"] isEqual:@"section"] && y>4) y+=8;
        [view setFrameOrigin:NSMakePoint(24,y)];
        [doc addSubview:view];
        y+=NSHeight(view.frame)+10;
    }
    [doc setFrameSize:NSMakeSize(w-rail,MAX(h-56,y+16))];
    scroll.documentView=doc;
    [root addSubview:scroll];
    [doc scrollPoint:NSMakePoint(0,offset)];
    [window displayIfNeeded];
}

@interface FLApp : NSObject <NSApplicationDelegate, NSWindowDelegate>
@end
@implementation FLApp
- (void)windowDidResignKey:(NSNotification *)notification {
    FLFlushSettings(scroll.documentView);
}
- (void)quit:(id)sender {
    FLAction(@"quit",@"");
}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)shown {
    [window makeKeyAndOrderFront:nil]; return YES;
}
- (void)windowDidEndLiveResize:(NSNotification *)note {
    [window makeFirstResponder:nil];
    FLAction(@"layout",@"");
}
@end
static FLApp *delegate;
static NSString *start(NSString *testPath) {
    testing=testPath.length>0;
    events=[NSMutableArray array];
    [NSApplication sharedApplication];
    delegate=[FLApp new];
    NSApp.delegate=delegate;
    NSString *base=[NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory,NSUserDomainMask,YES) firstObject];
    directory=testing ? testPath : [base stringByAppendingPathComponent:@"FixLang Blood"];
    if(![NSFileManager.defaultManager createDirectoryAtPath:directory withIntermediateDirectories:YES
        attributes:@{NSFilePosixPermissions:@0700} error:nil]) return @"";
    // macOS temporary paths use /var, a symlink. Keep SQLite NOFOLLOW on the file.
    char resolved[PATH_MAX];
    if(!realpath(directory.fileSystemRepresentation,resolved)) return @"";
    directory=[NSFileManager.defaultManager stringWithFileSystemRepresentation:resolved length:strlen(resolved)];
    if(testing) {
        NSArray *items=[NSFileManager.defaultManager contentsOfDirectoryAtPath:directory error:nil];
        if(!items || items.count) return @"";
    }
    if(!testing && NSBundle.mainBundle.bundleIdentifier && [NSRunningApplication runningApplicationsWithBundleIdentifier:NSBundle.mainBundle.bundleIdentifier].count>1) {
        for(NSRunningApplication *app in [NSRunningApplication runningApplicationsWithBundleIdentifier:NSBundle.mainBundle.bundleIdentifier])
            if(app.processIdentifier!=NSProcessInfo.processInfo.processIdentifier) [app activateWithOptions:0];
        return @"";
    }
    [NSApp setActivationPolicy:testing ? NSApplicationActivationPolicyAccessory : NSApplicationActivationPolicyRegular];
    NSMenu *menu=[NSMenu new];
    NSMenu *appMenu=[NSMenu new];
    [menu addItemWithTitle:@"FixLang" action:nil keyEquivalent:@""].submenu=appMenu;
    [appMenu addItemWithTitle:@"Hide FixLang" action:@selector(hide:) keyEquivalent:@"h"];
    [appMenu addItemWithTitle:@"Close Window" action:@selector(performClose:) keyEquivalent:@"w"];
    [appMenu addItemWithTitle:@"Quit FixLang" action:@selector(quit:) keyEquivalent:@"q"].target=delegate;
    NSMenu *edit=[[NSMenu alloc] initWithTitle:@"Edit"];
    [menu addItemWithTitle:@"Edit" action:nil keyEquivalent:@""].submenu=edit;
    [edit addItemWithTitle:@"Undo" action:@selector(undo:) keyEquivalent:@"z"];
    [edit addItemWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"];
    [edit addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
    [edit addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];
    [edit addItemWithTitle:@"Select All" action:@selector(selectAll:) keyEquivalent:@"a"];
    NSApp.mainMenu=menu;
    [NSApp finishLaunching];
    window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,1020,720)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable|NSWindowStyleMaskFullSizeContentView
        backing:NSBackingStoreBuffered defer:NO];
    window.title=@"FixLang Blood";
    window.titlebarAppearsTransparent=YES;
    window.titleVisibility=NSWindowTitleHidden;
    window.movableByWindowBackground=YES;
    window.releasedWhenClosed=NO;
    window.delegate=delegate;
    window.minSize=NSMakeSize(760,540);
    [window center];
    if(!testing){[window makeKeyAndOrderFront:nil];[NSApp activateIgnoringOtherApps:YES];}
    return directory;
}

static NSString *keychain(NSString *op, NSString *account, NSString *value) {
    if (testing || !account.length) return @"";
    NSDictionary *q=@{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService:@"com.fixlang.blood.providers",(__bridge id)kSecAttrAccount:account};
    if ([op isEqual:@"secret"]) {
        NSMutableDictionary *read=[q mutableCopy];
        read[(__bridge id)kSecReturnData]=@YES;
        CFTypeRef data=NULL;
        if(SecItemCopyMatching((__bridge CFDictionaryRef)read,&data)!=errSecSuccess) return @"";
        return string(CFBridgingRelease(data));
    }
    OSStatus result;
    if(!value.length) {
        result=SecItemDelete((__bridge CFDictionaryRef)q);
        return result==errSecSuccess||result==errSecItemNotFound?@"1":@"";
    }
    NSDictionary *update=@{(__bridge id)kSecValueData:bytes(value)};
    result=SecItemUpdate((__bridge CFDictionaryRef)q,(__bridge CFDictionaryRef)update);
    if(result==errSecItemNotFound){
        NSMutableDictionary *insert=[q mutableCopy];
        [insert addEntriesFromDictionary:update];
        result=SecItemAdd((__bridge CFDictionaryRef)insert,NULL);
    }
    return result==errSecSuccess?@"1":@"";
}

static NSTask *activeWorker;
static void worker(NSString *identifier, NSString *payload) {
    NSTask *task=[NSTask new];
    task.executableURL=NSBundle.mainBundle.executableURL;
    task.arguments=@[@"--worker"];
    NSPipe *inPipe=[NSPipe pipe], *outPipe=[NSPipe pipe];
    task.standardInput=inPipe;
    task.standardOutput=outPipe;
    task.standardError=[NSFileHandle fileHandleWithNullDevice];
    if (![task launchAndReturnError:nil]) { FLAction(identifier,@""); return; }
    activeWorker=task;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        @autoreleasepool {
            [inPipe.fileHandleForWriting writeData:bytes(payload) error:nil];
            [inPipe.fileHandleForWriting closeFile];
            NSData *result=[outPipe.fileHandleForReading readDataToEndOfFileAndReturnError:nil];
            [task waitUntilExit];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (task != activeWorker) return;
                activeWorker=nil;
                FLAction(identifier,task.terminationStatus==0 ? string(result) : @"");
            });
        }
    });
}

static NSString *command(NSString *op, NSString *key, NSString *v) {
    if([op isEqual:@"init"]) return start(v);
    if([op isEqual:@"next"]){
        while(!events.count) @autoreleasepool {
            NSEvent *e=[NSApp nextEventMatchingMask:NSEventMaskAny untilDate:NSDate.distantFuture inMode:NSDefaultRunLoopMode dequeue:YES];
            if(e) [NSApp sendEvent:e];
            [NSApp updateWindows];
        }
        NSString *event=json(events.firstObject);
        [events removeObjectAtIndex:0];
        return event;
    }
    if([op isEqual:@"render"]){ render(decode(v)); return @""; }
    if([op isEqual:@"show"]){ [window makeKeyAndOrderFront:nil]; [NSApp activateIgnoringOtherApps:YES]; return @""; }
    if([op isEqual:@"popup"]){ if(!testing) FLPopup(decode(v)); return @""; }
    if([op isEqual:@"tray"]){ if(!testing) FLTray(decode(v)); return @""; }
    if([op isEqual:@"bind"]) return testing?@"{}":json(FLBind(decode(v)));
    if([op isEqual:@"selection"]) return testing?@"{}":json(FLSelection());
    if([op isEqual:@"paste"]) return !testing && FLPaste(v)?@"1":@"";
    if([op isEqual:@"trusted"]) return !testing && FLTrusted()?@"1":@"";
    if([op isEqual:@"cancel"]){
        if(activeWorker.running) [activeWorker terminate];
        activeWorker=nil;
        return @"";
    }
    if([op isEqual:@"worker"]){ worker(key,v); return @""; }
    if([op isEqual:@"secret"] || [op isEqual:@"store"]) return keychain(op,key,v);
    if([op isEqual:@"uuid"]) return NSUUID.UUID.UUIDString;
    if([op isEqual:@"now"]) return [NSString stringWithFormat:@"%lld",(long long)NSDate.date.timeIntervalSince1970];
    if([op isEqual:@"version"]) return [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"dev";
    if([op isEqual:@"locale"]) return NSLocale.preferredLanguages.firstObject;
    if([op isEqual:@"environment"]){
        TISInputSourceRef source=TISCopyCurrentKeyboardInputSource();
        NSString *keyboard=source?(__bridge NSString *)TISGetInputSourceProperty(source,kTISPropertyLocalizedName):@"";
        NSString *result=[NSString stringWithFormat:@"System language: %@\nKeyboard: %@\nLocal time: %@",NSLocale.preferredLanguages.firstObject,keyboard?:@"",[NSDate.date descriptionWithLocale:NSLocale.currentLocale]];
        if(source) CFRelease(source);
        return result;
    }
    if([op isEqual:@"load"]||[op isEqual:@"save"]){
        NSString *file=[directory stringByAppendingPathComponent:@"profiles.json"];
        if ([op isEqual:@"load"]) return [NSFileManager.defaultManager fileExistsAtPath:file] ? (string([NSData dataWithContentsOfFile:file]) ?: @"!") : @"";
        return [bytes(v) writeToFile:file options:NSDataWritingAtomic error:nil]?@"1":@"";
    }
    if([op isEqual:@"test-field"] && testing){
        for(NSView *row in scroll.documentView.subviews) {
            if(![row.identifier isEqual:key]) continue;
            NSControl *field=(NSControl *)row.subviews.lastObject;
            if([field isKindOfClass:NSTextField.class]) return field.enabled ? @"enabled" : @"locked";
        }
        return @"";
    }
    if([op isEqual:@"preview"] && testing){
        NSDictionary *data=decode(v);
        for(NSString *kind in @[@"tray",@"ask",@"result"]){
            NSView *view=FLPreview(data,kind);
            if(!view) return @"";
            NSWindow *host=[[NSWindow alloc] initWithContentRect:view.bounds styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
            host.contentView=view;
            [host displayIfNeeded];
            NSRect area=[kind isEqual:@"tray"] ? NSMakeRect(6,44,320,230) : NSMakeRect(8,7,504,252);
            NSBitmapImageRep *rep=[view bitmapImageRepForCachingDisplayInRect:area];
            [view cacheDisplayInRect:area toBitmapImageRep:rep];
            NSString *name=[NSString stringWithFormat:@"%@-%@.png",kind,key];
            if(![[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:[directory stringByAppendingPathComponent:name] atomically:YES]) return @"";
        }
        return @"1";
    }
    if([op isEqual:@"snapshot"] && testing){
        NSView *view=window.contentView;
        NSRect area=key.length?NSRectFromString(key):NSInsetRect(view.bounds,1,1);
        NSBitmapImageRep *rep=[view bitmapImageRepForCachingDisplayInRect:area];
        [view cacheDisplayInRect:area toBitmapImageRep:rep];
        return [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:[directory stringByAppendingPathComponent:v] atomically:YES]?@"1":@"";
    }
    if(testing) return @"";
    if([op isEqual:@"legacy"]){
        NSString *base=[directory stringByDeletingLastPathComponent];
        NSString *file=[base stringByAppendingPathComponent:@"fix-lang/history.sqlite"];
        if(![NSFileManager.defaultManager isReadableFileAtPath:file]) return @"";
        return [[NSURL fileURLWithPath:file].absoluteString stringByAppendingString:@"?mode=ro"];
    }
    if([op isEqual:@"copy"]){
        [NSPasteboard.generalPasteboard clearContents];
        return [NSPasteboard.generalPasteboard setString:v forType:NSPasteboardTypeString]?@"1":@"";
    }
    if([op isEqual:@"releases"]){
        NSString *version=[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
        NSString *base=@"https://github.com/anhdd-kuro/fix-lang/releases";
        NSString *url=version ? [base stringByAppendingFormat:@"/tag/blood-v%@",version] : base;
        [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:url]];
    }
    if([op isEqual:@"settings"]) [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"]];
    if([op isEqual:@"savefile"]){
        NSSavePanel *p=[NSSavePanel savePanel];
        p.nameFieldStringValue=key;
        if([p runModal]==NSModalResponseOK && [bytes(v) writeToURL:p.URL atomically:YES]) return @"1";
    }
    if([op isEqual:@"openfile"]){
        NSOpenPanel *p=[NSOpenPanel openPanel];
        if([p runModal]==NSModalResponseOK) return string([NSData dataWithContentsOfURL:p.URL]);
    }
    if([op isEqual:@"confirm"]||[op isEqual:@"input"]||[op isEqual:@"alert"]){
        NSAlert *alert=[NSAlert new];
        alert.messageText=key;
        NSTextField *field=nil;
        if([op isEqual:@"input"]){
            field=[[NSTextField alloc] initWithFrame:NSMakeRect(0,0,280,24)];
            field.stringValue=v;
            alert.accessoryView=field;
            alert.window.initialFirstResponder=field;
        } else {alert.informativeText=v;}
        [alert addButtonWithTitle:@"OK"];
        if(![op isEqual:@"alert"]){
            NSButton *cancel=[alert addButtonWithTitle:[NSLocale.preferredLanguages.firstObject hasPrefix:@"ja"]?@"キャンセル":@"Cancel"];
            cancel.keyEquivalent=@"\e";
            if([op isEqual:@"confirm"]){ alert.buttons.firstObject.keyEquivalent=@""; cancel.keyEquivalent=@"\r"; }
        }
        [NSApp activateIgnoringOtherApps:YES];
        if([alert runModal]==NSAlertFirstButtonReturn) return field?field.stringValue:@"1";
    }
    return @"";
}
static NSString *utf8(const uint8_t *p,size_t n){
    return [[NSString alloc] initWithBytes:p length:n encoding:NSUTF8StringEncoding] ?: @"";
}
uint64_t fl_call(const uint8_t *op,size_t a,const uint8_t *key,size_t b,const uint8_t *v,size_t c){
    @autoreleasepool {
        reply=bytes(command(utf8(op,a),utf8(key,b),utf8(v,c)) ?: @"");
        return reply.length;
    }
}
void fl_read(uint8_t *out,size_t n){
    if(n==reply.length && n) memcpy(out,reply.bytes,n);
    reply=nil;
}
