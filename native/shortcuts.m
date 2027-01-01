#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>

extern void FLShortcut(NSString *identifier, NSString *appName, NSString *bundleID);
extern void FLPasteFailed(NSString *text);

// Carbon registrations and the target of the last press belong to the main thread.
static NSMutableDictionary<NSNumber *, NSString *> *shortcutIDs;
static NSRunningApplication *lastApplication;
static EventHotKeyRef cancelKey;
BOOL FLComboKey(BOOL enabled) {
    if (!enabled && cancelKey) {
        UnregisterEventHotKey(cancelKey);
        cancelKey = NULL;
    }
    if (enabled && !cancelKey) {
        EventHotKeyID hotKey = { 'FxLg', 0 };
        RegisterEventHotKey(kVK_Escape, controlKey, hotKey, GetApplicationEventTarget(),
                            kEventHotKeyExclusive, &cancelKey);
    }
    return cancelKey != NULL;
}
static const OSType shortcutSignature = 'FxLg';

static NSString *shortcutMessage(NSString *english, NSString *japanese) {
    return [NSLocale.preferredLanguages.firstObject hasPrefix:@"ja"] ? japanese : english;
}

static NSNumber *keyCode(NSString *key) {
    static NSDictionary<NSString *, NSNumber *> *codes;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
#define ANSI(k) @#k: @(kVK_ANSI_##k)
#define FUNCTION(k) @#k: @(kVK_##k)
        codes = @{
            ANSI(A), ANSI(B), ANSI(C), ANSI(D), ANSI(E), ANSI(F), ANSI(G),
            ANSI(H), ANSI(I), ANSI(J), ANSI(K), ANSI(L), ANSI(M), ANSI(N),
            ANSI(O), ANSI(P), ANSI(Q), ANSI(R), ANSI(S), ANSI(T), ANSI(U),
            ANSI(V), ANSI(W), ANSI(X), ANSI(Y), ANSI(Z),
            ANSI(0), ANSI(1), ANSI(2), ANSI(3), ANSI(4),
            ANSI(5), ANSI(6), ANSI(7), ANSI(8), ANSI(9),
            FUNCTION(F1), FUNCTION(F2), FUNCTION(F3), FUNCTION(F4), FUNCTION(F5),
            FUNCTION(F6), FUNCTION(F7), FUNCTION(F8), FUNCTION(F9), FUNCTION(F10),
            FUNCTION(F11), FUNCTION(F12), FUNCTION(F13), FUNCTION(F14), FUNCTION(F15),
            FUNCTION(F16), FUNCTION(F17), FUNCTION(F18), FUNCTION(F19), FUNCTION(F20),
            @"-": @(kVK_ANSI_Minus), @"=": @(kVK_ANSI_Equal),
            @"[": @(kVK_ANSI_LeftBracket), @"]": @(kVK_ANSI_RightBracket),
            @"\\": @(kVK_ANSI_Backslash), @";": @(kVK_ANSI_Semicolon),
            @"'": @(kVK_ANSI_Quote), @"`": @(kVK_ANSI_Grave),
            @",": @(kVK_ANSI_Comma), @".": @(kVK_ANSI_Period), @"/": @(kVK_ANSI_Slash),
            @"SPACE": @(kVK_Space), @"TAB": @(kVK_Tab),
            @"RETURN": @(kVK_Return), @"ENTER": @(kVK_Return),
            @"ESC": @(kVK_Escape), @"ESCAPE": @(kVK_Escape),
            @"BACKSPACE": @(kVK_Delete), @"DELETE": @(kVK_ForwardDelete),
            @"HOME": @(kVK_Home), @"END": @(kVK_End),
            @"PAGEUP": @(kVK_PageUp), @"PAGEDOWN": @(kVK_PageDown),
            @"UP": @(kVK_UpArrow), @"ARROWUP": @(kVK_UpArrow),
            @"DOWN": @(kVK_DownArrow), @"ARROWDOWN": @(kVK_DownArrow),
            @"LEFT": @(kVK_LeftArrow), @"ARROWLEFT": @(kVK_LeftArrow),
            @"RIGHT": @(kVK_RightArrow), @"ARROWRIGHT": @(kVK_RightArrow)
        };
#undef FUNCTION
#undef ANSI
    });
    return codes[key];
}

// Use the physical key and modifier mask for conflict detection, including aliases.
static NSArray<NSNumber *> *parseShortcut(NSString *shortcut) {
    NSDictionary *modifiers = @{
        @"CONTROL": @(controlKey), @"CTRL": @(controlKey),
        @"COMMAND": @(cmdKey), @"CMD": @(cmdKey), @"META": @(cmdKey),
        @"CMDORCTRL": @(cmdKey), @"COMMANDORCONTROL": @(cmdKey),
        @"OPTION": @(optionKey), @"ALT": @(optionKey), @"SHIFT": @(shiftKey)
    };
    NSCharacterSet *spaces = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    NSArray<NSString *> *parts = [shortcut.uppercaseString componentsSeparatedByString:@"+"];
    UInt32 mask = 0;
    for (NSUInteger i = 0; i + 1 < parts.count; i++) {
        UInt32 flag = [modifiers[[parts[i] stringByTrimmingCharactersInSet:spaces]] unsignedIntValue];
        if (!flag || (mask & flag)) return nil;
        mask |= flag;
    }
    NSString *key = [parts.lastObject stringByTrimmingCharactersInSet:spaces];
    NSNumber *code = keyCode(key);
    if (!code || (!(mask & (cmdKey | controlKey | optionKey)) &&
                  !([key hasPrefix:@"F"] && key.length > 1))) return nil;
    return @[code, @(mask)];
}

static OSStatus shortcutPressed(EventHandlerCallRef next, EventRef event, void *context) {
    (void)next;
    (void)context;
    EventHotKeyID hotKey;
    if (GetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID, NULL,
                          sizeof(hotKey), NULL, &hotKey) != noErr ||
        hotKey.signature != shortcutSignature) return eventNotHandledErr;
    if (hotKey.id == 0 && cancelKey) {
        FLShortcut(@"cancel", @"", @"");
        return noErr;
    }
    NSString *identifier = shortcutIDs[@(hotKey.id)];
    if (!identifier) return eventNotHandledErr;

    NSRunningApplication *app = NSWorkspace.sharedWorkspace.frontmostApplication;
    if (!app || [app isEqual:NSRunningApplication.currentApplication]) return noErr;
    lastApplication = app;
    FLShortcut(identifier, app.localizedName ?: @"", app.bundleIdentifier ?: @"");
    return noErr;
}

NSDictionary *FLBind(NSDictionary<NSString *, NSString *> *bindings) {
    if (!NSThread.isMainThread) {
        __block NSDictionary *result;
        dispatch_sync(dispatch_get_main_queue(), ^{ result = FLBind(bindings); });
        return result;
    }
    static EventHandlerRef handler;
    static UInt32 serial;
    static NSMutableArray<NSValue *> *registrations;
    for (NSValue *registration in registrations) UnregisterEventHotKey(registration.pointerValue);
    registrations = [NSMutableArray array];
    shortcutIDs = [NSMutableDictionary dictionary];

    NSMutableDictionary *failures = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSArray *, NSString *> *owners = [NSMutableDictionary dictionary];
    for (NSString *identifier in bindings) {
        NSString *value = bindings[identifier];
        if ([value isKindOfClass:NSString.class] && !value.length) continue;
        NSArray *chord = [value isKindOfClass:NSString.class] ? parseShortcut(value) : nil;
        if (!chord || !identifier.length) {
            failures[identifier] = shortcutMessage(@"Invalid shortcut.", @"無効なショートカットです。");
        } else if ([chord isEqual:@[@(kVK_Escape), @(controlKey)]]) {
            failures[identifier] = shortcutMessage(@"Reserved for cancelling combos.", @"コンボのキャンセル用です。");
        } else if (owners[chord]) {
            failures[identifier] = failures[owners[chord]] =
                shortcutMessage(@"Another action uses this shortcut.", @"別の操作がこのショートカットを使っています。");
        } else {
            owners[chord] = identifier;
        }
    }
    if (!handler) {
        EventTypeSpec pressed = { kEventClassKeyboard, kEventHotKeyPressed };
        InstallApplicationEventHandler(shortcutPressed, 1, &pressed, NULL, &handler);
    }
    for (NSArray<NSNumber *> *chord in owners) {
        NSString *identifier = owners[chord];
        if (failures[identifier]) continue;
        EventHotKeyID hotKey = { shortcutSignature, ++serial };
        EventHotKeyRef registration = NULL;
        if (!handler || RegisterEventHotKey(chord[0].unsignedIntValue, chord[1].unsignedIntValue,
                hotKey, GetApplicationEventTarget(), kEventHotKeyExclusive, &registration) != noErr) {
            failures[identifier] = shortcutMessage(@"Shortcut unavailable on this Mac.",
                                                   @"このMacではこのショートカットを使えません。");
            continue;
        }
        [registrations addObject:[NSValue valueWithPointer:registration]];
        shortcutIDs[@(hotKey.id)] = identifier;
    }
    return failures;
}

BOOL FLTrusted(void) {
    return AXIsProcessTrusted();
}

static BOOL pastePending;
static NSRunningApplication *selectionOwner;

static BOOL isFrontmost(NSRunningApplication *app) {
    return app && !app.terminated && [app isEqual:NSWorkspace.sharedWorkspace.frontmostApplication];
}

static BOOL sendCommand(NSRunningApplication *app, CGKeyCode key) {
    CGEventRef down = CGEventCreateKeyboardEvent(NULL, key, true);
    CGEventRef up = CGEventCreateKeyboardEvent(NULL, key, false);
    BOOL ready = down && up && isFrontmost(app);
    if (ready) {
        CGEventSetFlags(down, kCGEventFlagMaskCommand);
        CGEventSetFlags(up, kCGEventFlagMaskCommand);
        // Target the recorded PID even if focus changes between the two events.
        CGEventPostToPid(app.processIdentifier, down);
        CGEventPostToPid(app.processIdentifier, up);
    }
    if (down) CFRelease(down);
    if (up) CFRelease(up);
    return ready;
}

// Pasteboard items can be lazy and become invalid once the owner changes.
static NSArray<NSPasteboardItem *> *snapshotClipboard(NSPasteboard *board, NSInteger version) {
    NSArray<NSPasteboardItem *> *items = board.pasteboardItems;
    if (!items && board.types.count) return nil;
    NSMutableArray *snapshot = [NSMutableArray array];
    for (NSPasteboardItem *item in items) {
        NSPasteboardItem *copy = [NSPasteboardItem new];
        for (NSPasteboardType type in item.types) {
            NSData *data = [item dataForType:type];
            if (!data || ![copy setData:data forType:type]) return nil;
        }
        [snapshot addObject:copy];
    }
    return board.changeCount == version ? snapshot : nil;
}

static void restoreClipboard(NSPasteboard *board, NSArray *snapshot, NSInteger version) {
    // A later user copy always wins.
    if (board.changeCount != version) return;
    [board clearContents];
    if (snapshot.count) [board writeObjects:snapshot];
}

static id axAttribute(AXUIElementRef element, CFStringRef attribute) {
    CFTypeRef value = NULL;
    if (AXUIElementCopyAttributeValue(element, attribute, &value) != kAXErrorSuccess) return nil;
    return CFBridgingRelease(value);
}

static NSDictionary *selectionResult(NSString *text, NSString *source, NSString *error) {
    return @{@"text": text ?: @"", @"source": text.length ? source : @"none", @"error": error ?: @""};
}

NSDictionary *FLSelection(void) {
    if (!NSThread.isMainThread) {
        __block NSDictionary *result;
        dispatch_sync(dispatch_get_main_queue(), ^{ result = FLSelection(); });
        return result;
    }
    NSRunningApplication *app = lastApplication;
    selectionOwner = app;
    NSString *focusError = shortcutMessage(@"The original app is no longer active.",
                                           @"元のアプリがアクティブではありません。");
    NSString *clipboardError = shortcutMessage(@"The clipboard is busy. Try again.",
                                               @"クリップボードを使用中です。もう一度お試しください。");
    if (!isFrontmost(app)) return selectionResult(nil, nil, focusError);
    if (!FLTrusted()) {
        return selectionResult(nil, nil, shortcutMessage(@"FixLang needs Accessibility access.",
                                 @"FixLangにアクセシビリティへのアクセスを許可してください。"));
    }
    AXUIElementRef application = AXUIElementCreateApplication(app.processIdentifier);
    if (!application) return selectionResult(nil, nil, focusError);
    AXUIElementSetMessagingTimeout(application, 0.25);
    id focused = axAttribute(application, kAXFocusedUIElementAttribute);
    CFRelease(application);
    BOOL emptySelection = NO;
    if (focused && CFGetTypeID((__bridge CFTypeRef)focused) == AXUIElementGetTypeID()) {
        AXUIElementRef element = (__bridge AXUIElementRef)focused;
        AXUIElementSetMessagingTimeout(element, 0.25);
        if ([axAttribute(element, kAXSubroleAttribute) isEqual:(__bridge NSString *)kAXSecureTextFieldSubrole]) {
            return selectionResult(nil, nil, shortcutMessage(@"Cannot read a secure text field.",
                                    @"保護されたテキスト欄は読み取れません。"));
        }
        id selected = axAttribute(element, kAXSelectedTextAttribute);
        if ([selected isKindOfClass:NSString.class]) {
            if ([selected length]) return selectionResult(selected, @"selection", nil);
            emptySelection = YES;
        }
    }

    if (pastePending) return selectionResult(nil, nil, clipboardError);
    if (!isFrontmost(app)) return selectionResult(nil, nil, focusError);
    NSPasteboard *board = NSPasteboard.generalPasteboard;
    NSInteger original = board.changeCount;
    NSString *previous = [board stringForType:NSPasteboardTypeString];
    // Some editors copy the entire line on Cmd+C with an empty selection.
    if (emptySelection) return selectionResult(previous, @"clipboard", nil);
    NSArray *snapshot = snapshotClipboard(board, original);
    if (!snapshot) return selectionResult(nil, nil, clipboardError);
    if (!sendCommand(app, kVK_ANSI_C)) return selectionResult(nil, nil, focusError);

    // changeCount also detects a fresh copy identical to the previous text.
    // Leave the clipboard intact when Cmd+C does nothing.
    for (int attempt = 0; attempt < 50 && board.changeCount == original; attempt++) {
        [NSThread sleepForTimeInterval:0.01];
    }
    if (!isFrontmost(app)) return selectionResult(nil, nil, focusError);
    NSInteger copied = board.changeCount;
    if (copied == original) return selectionResult(previous, @"clipboard", nil);
    NSString *text = [board stringForType:NSPasteboardTypeString];
    if (board.changeCount != copied) return selectionResult(nil, nil, clipboardError);
    restoreClipboard(board, snapshot, copied);
    return text.length ? selectionResult(text, @"selection", nil)
                       : selectionResult(previous, @"clipboard", nil);
}

static BOOL postPaste(NSRunningApplication *app, NSString *text) {
    if (app != lastApplication || app != selectionOwner || !isFrontmost(app) || !FLTrusted()) return NO;
    NSPasteboard *board = NSPasteboard.generalPasteboard;
    NSArray *snapshot = snapshotClipboard(board, board.changeCount);
    if (!snapshot || !isFrontmost(app)) return NO;
    NSInteger cleared = [board clearContents];
    if (![board setString:text forType:NSPasteboardTypeString]) {
        restoreClipboard(board, snapshot, cleared);
        return NO;
    }
    NSInteger written = board.changeCount;
    if (!sendCommand(app, kVK_ANSI_V)) {
        restoreClipboard(board, snapshot, written);
        return NO;
    }
    // The receiver consumes the clipboard asynchronously after the key event.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 350 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        restoreClipboard(board, snapshot, written);
        pastePending = NO;
    });
    return YES;
}

static void pasteWhenActive(NSRunningApplication *app, NSString *text, NSUInteger retries) {
    if (!app.terminated && app == lastApplication && !isFrontmost(app) && retries) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 25 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            pasteWhenActive(app, text, retries - 1);
        });
        return;
    }
    if (!postPaste(app, text)) {
        pastePending = NO;
        FLPasteFailed(text);
    }
}

BOOL FLPaste(NSString *text) {
    if (!NSThread.isMainThread) {
        __block BOOL accepted;
        dispatch_sync(dispatch_get_main_queue(), ^{ accepted = FLPaste(text); });
        return accepted;
    }
    NSRunningApplication *app = lastApplication;
    if (app != selectionOwner) return NO;
    if (!text.length || pastePending || !app || app.terminated || !FLTrusted()) return NO;
    // Restore focus after a FixLang dialog, but respect a switch to a third app.
    if (!isFrontmost(app) &&
        (!NSRunningApplication.currentApplication.active || ![app activateWithOptions:0])) return NO;
    pastePending = YES;
    NSString *replacement = [text copy];
    dispatch_async(dispatch_get_main_queue(), ^{
        pasteWhenActive(app, replacement, 20);
    });
    return YES;
}
