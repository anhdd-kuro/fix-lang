#import <Cocoa/Cocoa.h>
#include <fcntl.h>
#include <unistd.h>

// Keep the same marker as 0.38. The first launch of the native app can finish
// an update started by Electron.
static NSString *markerPath(void) {
    NSString *base = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;
    return [base stringByAppendingPathComponent:@"fix-lang/pending-update.json"];
}

static NSString *stable(id value) {
    if (![value isKindOfClass:NSString.class] || [value length] > 64) return nil;
    NSRange match = [value rangeOfString:@"^(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)\\z"
                                options:NSRegularExpressionSearch];
    return match.location == 0 ? value : nil;
}

static NSString *installedVersion(void) {
    return stable([NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"]);
}

static BOOL newer(NSString *candidate, NSString *installed) {
    return candidate && installed && [candidate compare:installed options:NSNumericSearch] == NSOrderedDescending;
}

static NSDictionary *object(NSData *data) {
    id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    return [json isKindOfClass:NSDictionary.class] ? json : nil;
}

static BOOL confirm(NSString *title, NSString *message, NSString *action, BOOL ja) {
    NSAlert *alert = [NSAlert new];
    alert.messageText = title;
    alert.informativeText = message ?: @"";
    [alert addButtonWithTitle:action ?: @"OK"];
    if (action) [alert addButtonWithTitle:ja ? @"キャンセル" : @"Cancel"].keyEquivalent = @"\e";
    return [alert runModal] == NSAlertFirstButtonReturn;
}

typedef NS_ENUM(NSInteger, UpdateState) { NoUpdate, Installed, InFlight, WrongCopy, Failed };

static UpdateState reconcile(NSDictionary *marker, NSString *version, NSString *app, double now, BOOL failed) {
    NSString *target = stable(marker[@"toVersion"]);
    if (!target || !stable(marker[@"fromVersion"]) || !version) return NoUpdate;
    NSString *expected = marker[@"appPath"];
    if ([expected isKindOfClass:NSString.class] && expected.length && ![app isEqual:expected]) return WrongCopy;
    if (!newer(target, version)) return Installed;
    double started = [marker[@"startedAt"] isKindOfClass:NSNumber.class] ? [marker[@"startedAt"] doubleValue] : 0;
    if (!failed && started > 0 && now >= started && now - started < 20 * 60000) return InFlight;
    return Failed;
}

BOOL FLAllowUpdateLaunch(void) {
    NSString *file = markerPath();
    NSDictionary *marker = object([NSData dataWithContentsOfFile:file]);
    NSString *failure = [file stringByAppendingString:@".failed"];
    BOOL ja = [NSLocale.preferredLanguages.firstObject hasPrefix:@"ja"];
    UpdateState state = reconcile(marker, installedVersion(), NSBundle.mainBundle.bundlePath,
                                  NSDate.date.timeIntervalSince1970 * 1000,
                                  [NSFileManager.defaultManager fileExistsAtPath:failure]);
    // Leave the bundle free so Homebrew can replace it and open the new copy.
    if (state == InFlight) return NO;
    if (state == WrongCopy) {
        confirm(ja ? @"別の FixLang が開きました" : @"You opened another copy of FixLang",
                ja ? @"アップデートを確認するには、アプリケーションから FixLang を開いてください。" :
                     @"Open FixLang from Applications to check the update.", nil, ja);
    }
    if (state == Installed || state == Failed) {
        unlink(file.fileSystemRepresentation);
        unlink(failure.fileSystemRepresentation);
    }
    if (state == Failed) {
        confirm(ja ? @"アップデートを完了できませんでした" : @"FixLang couldn’t finish updating",
                ja ? @"「このアプリについて」からもう一度お試しください。" : @"Try again from About.", nil, ja);
    }
    return YES;
}

// A development bundle or a manual copy must never upgrade a different app.
static NSString *brewForBundle(NSString *version, NSString *app) {
    if (!version || !([app isEqual:@"/Applications/FixLang.app"] ||
                      [app isEqual:[NSHomeDirectory() stringByAppendingPathComponent:@"Applications/FixLang.app"]])) return nil;
    for (NSString *prefix in @[@"/opt/homebrew", @"/usr/local"]) {
        NSString *binary = [prefix stringByAppendingPathComponent:@"bin/brew"];
        NSString *link = [prefix stringByAppendingFormat:@"/Caskroom/fixlang/%@/FixLang.app", version];
        if ([NSFileManager.defaultManager isExecutableFileAtPath:binary] &&
            [link.stringByResolvingSymlinksInPath isEqual:app.stringByResolvingSymlinksInPath]) return binary;
    }
    return nil;
}

static NSTask *command(NSString *binary, NSArray *args) {
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:binary];
    task.arguments = args;
    task.standardInput = task.standardOutput = task.standardError = NSFileHandle.fileHandleWithNullDevice;
    NSMutableDictionary *env = NSProcessInfo.processInfo.environment.mutableCopy;
    [env addEntriesFromDictionary:@{@"NONINTERACTIVE":@"1", @"HOMEBREW_NO_AUTO_UPDATE":@"1", @"HOMEBREW_NO_ENV_HINTS":@"1"}];
    task.environment = env;
    return task;
}

static NSData *brewRun(NSString *brew, NSArray *args, NSOperation *operation) {
    if (!brew || operation.cancelled) return nil;
    NSTask *task = command(brew, args);
    BOOL fetch = [args.firstObject isEqual:@"fetch"];
    NSPipe *output = [args.firstObject isEqual:@"info"] ? [NSPipe pipe] : nil;
    if (output) task.standardOutput = output;
    if (![task launchAndReturnError:nil]) return nil;
    dispatch_group_t read = dispatch_group_create();
    __block NSData *data;
    if (output) dispatch_group_async(read, dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
        data = [output.fileHandleForReading readDataToEndOfFileAndReturnError:nil];
    });
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:fetch ? 1800 : 90];
    while (task.running) {
        if (operation.cancelled || deadline.timeIntervalSinceNow <= 0) {
            [task terminate];
            return nil;
        }
        [NSThread sleepForTimeInterval:0.1];
    }
    if (task.terminationStatus) return nil;
    if (dispatch_group_wait(read, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC))) return nil;
    return output ? data : NSData.data;
}

static NSString *caskVersion(NSData *data) {
    NSArray *items = object(data)[@"casks"];
    if (![items isKindOfClass:NSArray.class]) return nil;
    for (NSDictionary *entry in items) {
        if ([entry isKindOfClass:NSDictionary.class] && [entry[@"token"] isEqual:@"fixlang"] &&
            [entry[@"tap"] isEqual:@"anhdd-kuro/tap"]) return stable(entry[@"version"]);
    }
    return nil;
}

static NSString *probe(NSString *brew, BOOL refresh, NSOperation *operation) {
    if (refresh) brewRun(brew, @[@"update", @"--quiet"], operation);
    return caskVersion(brewRun(brew, @[@"info", @"--cask", @"anhdd-kuro/tap/fixlang", @"--json=v2"], operation));
}

static NSString *releaseVersion(NSDictionary *release) {
    NSString *tag = release[@"tag_name"];
    if (![tag isKindOfClass:NSString.class] || ![tag hasPrefix:@"v"] ||
        ![release[@"draft"] isEqual:@NO] || ![release[@"prerelease"] isEqual:@NO]) return nil;
    return stable([tag substringFromIndex:1]);
}

static NSDictionary *latestRelease(void) {
    NSURL *url = [NSURL URLWithString:@"https://api.github.com/repos/anhdd-kuro/fix-lang/releases/latest"];
    NSURLRequest *request = [NSURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:10];
    dispatch_semaphore_t ready = dispatch_semaphore_create(0);
    __block NSDictionary *release;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:NSURLSessionConfiguration.ephemeralSessionConfiguration];
    NSURLSessionDataTask *task = [session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (!error && [(NSHTTPURLResponse *)response statusCode] == 200) release = object(data);
        dispatch_semaphore_signal(ready);
    }];
    [task resume];
    BOOL completed = dispatch_semaphore_wait(ready, dispatch_time(DISPATCH_TIME_NOW, 12 * NSEC_PER_SEC)) == 0;
    [session invalidateAndCancel];
    return completed ? release : nil;
}

static NSString *diskImage(NSString *version) {
    return [NSString stringWithFormat:@"FixLang-%@-arm64.dmg",version];
}

static double imageSize(NSDictionary *release, NSString *version) {
    NSArray *assets = release[@"assets"];
    if (![version isEqual:releaseVersion(release)] || ![assets isKindOfClass:NSArray.class]) return 0;
    for (NSDictionary *asset in assets) {
        if ([asset isKindOfClass:NSDictionary.class] && [asset[@"name"] isEqual:diskImage(version)] &&
            [asset[@"size"] isKindOfClass:NSNumber.class]) return [asset[@"size"] doubleValue];
    }
    return 0;
}

// Brew's download cache prefixes the basename with its own URL digest.
static double downloaded(NSString *cache, NSString *version) {
    NSString *suffix = [@"--" stringByAppendingString:diskImage(version)];
    NSString *partial = [suffix stringByAppendingString:@".incomplete"];
    NSFileManager *files = NSFileManager.defaultManager;
    double bytes = 0;
    for (NSString *name in [files contentsOfDirectoryAtPath:cache error:nil]) {
        if (![name hasSuffix:suffix] && ![name hasSuffix:partial]) continue;
        NSString *file = [cache stringByAppendingPathComponent:name];
        double size = [files attributesOfItemAtPath:file error:nil].fileSize;
        bytes = MAX(bytes, size);
    }
    return bytes;
}

// Keep the AppKit event loop alive while the Blood caller waits for a result.
// A cancelled operation can finish a probe, but can never start an installation.
static BOOL progress(NSString *title, BOOL ja, NSString *version, double size, void (^work)(NSOperation *)) {
    NSBlockOperation *job = [NSBlockOperation new];
    __weak NSBlockOperation *weakJob = job;
    [job addExecutionBlock:^{ work(weakJob); }];
    NSAlert *alert = [NSAlert new];
    alert.messageText = title;
    [alert addButtonWithTitle:ja ? @"キャンセル" : @"Cancel"];
    NSProgressIndicator *bar = [[NSProgressIndicator alloc] initWithFrame:NSMakeRect(0,0,280,16)];
    bar.indeterminate = size <= 0;
    if (size > 0) bar.maxValue = size;
    NSString *cache = NSProcessInfo.processInfo.environment[@"HOMEBREW_CACHE"] ?:
                      [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Caches/Homebrew"];
    NSString *folder = [cache stringByAppendingPathComponent:@"downloads"];
    __block int tick = 0;
    alert.accessoryView = bar;
    [bar startAnimation:nil];
    NSTimer *timer = [NSTimer timerWithTimeInterval:0.1 repeats:YES block:^(NSTimer *sender) {
        if (job.finished && NSApp.modalWindow == alert.window) {
            [sender invalidate];
            [NSApp stopModalWithCode:NSModalResponseOK];
        } else if (size > 0 && tick++ % 5 == 0) {
            bar.doubleValue = downloaded(folder, version);
        }
    }];
    [NSRunLoop.mainRunLoop addTimer:timer forMode:NSModalPanelRunLoopMode];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ [job start]; });
    NSInteger result = [alert runModal];
    [timer invalidate];
    if (result != NSModalResponseOK) [job cancel];
    return result == NSModalResponseOK && job.finished;
}

// All dynamic values are positional arguments, never interpolated shell text.
static NSString *const helper =
    @"set -uC\n"
    @"waited=0\n"
    @"while kill -0 \"$1\" 2>/dev/null; do\n"
    @"  if [ \"$waited\" -ge 30 ]; then : > \"$4.failed\"; exit 1; fi\n"
    @"  /bin/sleep 1; waited=$((waited+1))\n"
    @"done\n"
    @"if ! \"$2\" upgrade --cask anhdd-kuro/tap/fixlang || "
    @"[ \"$(/usr/bin/plutil -extract CFBundleShortVersionString raw \"$3/Contents/Info.plist\")\" = \"$6\" ]; "
    @"then : > \"$4.failed\"; fi\n"
    @"\"$5\" -a \"$3\"\n";

static BOOL startUpgrade(NSString *brew, NSString *app, NSString *from, NSString *to) {
    NSString *file = markerPath();
    NSString *logs = [file.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"logs"];
    if (![NSFileManager.defaultManager createDirectoryAtPath:logs withIntermediateDirectories:YES
        attributes:@{NSFilePosixPermissions:@0700} error:nil]) return NO;
    NSString *log = [logs stringByAppendingPathComponent:@"homebrew-update.log"];
    int fd = open(log.fileSystemRepresentation, O_WRONLY|O_APPEND|O_CREAT|O_NOFOLLOW, 0600);
    if (fd < 0) return NO;
    NSTask *task = command(@"/bin/sh", @[@"-c", helper, @"fixlang", @(getpid()).stringValue, brew, app, file, @"/usr/bin/open", from]);
    task.standardOutput = task.standardError = [[NSFileHandle alloc] initWithFileDescriptor:fd closeOnDealloc:YES];
    NSDictionary *marker = @{@"fromVersion":from, @"toVersion":to, @"appPath":app,
                             @"startedAt":@((long long)(NSDate.date.timeIntervalSince1970*1000))};
    unlink([file stringByAppendingString:@".failed"].fileSystemRepresentation);
    NSData *data = [NSJSONSerialization dataWithJSONObject:marker options:0 error:nil];
    if (![data writeToFile:file options:NSDataWritingAtomic error:nil]) return NO;
    if ([task launchAndReturnError:nil]) return YES;
    unlink(file.fileSystemRepresentation);
    return NO;
}

static void download(NSString *version, BOOL ja, BOOL pending) {
    NSString *title = [@"FixLang " stringByAppendingString:version];
    NSString *info = pending ? (ja ? @"Homebrew ではまだ配信されていません。" : @"This version isn’t available in Homebrew yet.") :
                               (ja ? @"新しいバージョンがあります。" : @"A new version is available.");
    if (confirm(title, info, ja ? @"GitHub からダウンロード" : @"Download from GitHub", ja)) {
        NSString *url = [@"https://github.com/anhdd-kuro/fix-lang/releases/tag/v" stringByAppendingString:version];
        [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:url]];
    }
}

static void check(BOOL ja) {
    NSString *current = installedVersion();
    NSString *app = NSBundle.mainBundle.bundlePath;
    NSString *brew = brewForBundle(current, app);
    __block NSString *published, *tap;
    __block NSDictionary *release;
    if (!progress(ja ? @"アップデートを確認中…" : @"Checking for updates…", ja, nil, 0, ^(NSOperation *operation) {
        release = latestRelease();
        published = releaseVersion(release);
        tap = probe(brew, newer(published, current), operation);
    })) return;
    if (!current || (!published && !tap)) {
        confirm(ja ? @"アップデートを確認できません" : @"Couldn’t check for updates",
                ja ? @"後でもう一度お試しください。" : @"Try again later.", nil, ja);
        return;
    }
    if (newer(published, current) && (!brew || (tap && !newer(tap, current)))) {
        download(published, ja, brew != nil);
        return;
    }
    NSString *target = tap ?: published;
    if (!newer(target, current)) {
        confirm(ja ? @"FixLang は最新です" : @"FixLang is up to date", current, nil, ja);
        return;
    }
    NSString *message = ja ? @"ダウンロード後に FixLang が再起動します。" : @"FixLang will restart after the download.";
    NSString *notes = release[@"body"];
    if ([target isEqual:published] && [notes isKindOfClass:NSString.class] && notes.length && notes.length <= 550)
        message = [message stringByAppendingFormat:@"\n\n%@", notes];
    if (!confirm([@"FixLang " stringByAppendingString:target], message, ja ? @"今すぐ更新" : @"Update now", ja)) return;

    __block BOOL fetched = NO, behind = NO;
    if (!progress(ja ? @"アップデートをダウンロード中…" : @"Downloading update…", ja, target, imageSize(release, target), ^(NSOperation *operation) {
        NSString *available = probe(brew, YES, operation);
        behind = newer(target, available);
        if (!behind) fetched = brewRun(brew, @[@"fetch", @"--cask", @"anhdd-kuro/tap/fixlang"], operation) != nil;
    })) return;
    if (behind) { download(target, ja, YES); return; }
    if (!fetched || ![brewForBundle(current, app) isEqual:brew] || !startUpgrade(brew, app, current, target)) {
        confirm(ja ? @"アップデートを開始できません" : @"Couldn’t start the update",
                ja ? @"Homebrew の設定を確認してください。" : @"Check your Homebrew installation and try again.", nil, ja);
        return;
    }
    [NSApp terminate:nil];
}

void FLCheckForUpdates(BOOL japanese) {
    static BOOL checking;
    if (checking) return;
    checking = YES;
    check(japanese);
    checking = NO;
}
