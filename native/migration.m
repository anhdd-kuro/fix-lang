#import "migration.h"
#import <Cocoa/Cocoa.h>
#import <Security/Security.h>
#import <sqlite3.h>
#import <sys/stat.h>

static BOOL isType(NSString *path, mode_t type) {
    struct stat info;
    return !lstat(path.fileSystemRepresentation,&info) && (info.st_mode&S_IFMT)==type;
}

static BOOL missing(NSString *path) {
    struct stat info;
    return lstat(path.fileSystemRepresentation,&info)!=0 && errno==ENOENT;
}

static BOOL privateDirectory(NSString *path) {
    return [NSFileManager.defaultManager createDirectoryAtPath:path withIntermediateDirectories:NO
        attributes:@{NSFilePosixPermissions:@0700} error:nil] && isType(path,S_IFDIR);
}

// Earlier Electron builds added snapshot and combo fields lazily on open.
// Only upgrade the staged copy. NULL means the original row has no such data.
static BOOL upgradeHistory(sqlite3 *db) {
    if (sqlite3_exec(db,"BEGIN IMMEDIATE; SELECT id,feature_id,original,corrected,timestamp FROM history LIMIT 0;",
                     NULL,NULL,NULL)!=SQLITE_OK) return NO;
    for (NSString *column in @[@"prompt_tokens INTEGER", @"completion_tokens INTEGER", @"model TEXT",
                              @"provider TEXT", @"resolved_model TEXT", @"preset_name TEXT",
                              @"estimated_cost_usd REAL", @"price_prompt TEXT", @"price_completion TEXT",
                              @"cost_status TEXT", @"session_json TEXT", @"combo_run_id TEXT", @"combo_step_index INTEGER"]) {
        NSString *name=[column componentsSeparatedByString:@" "].firstObject;
        if (sqlite3_table_column_metadata(db,"main","history",name.UTF8String,NULL,NULL,NULL,NULL,NULL)==SQLITE_OK) continue;
        NSString *sql=[@"ALTER TABLE history ADD COLUMN " stringByAppendingString:column];
        if (sqlite3_exec(db,sql.UTF8String,NULL,NULL,NULL)!=SQLITE_OK) return NO;
    }
    return sqlite3_exec(db,"CREATE INDEX IF NOT EXISTS idx_history_ts ON history(timestamp);"
                          "CREATE INDEX IF NOT EXISTS idx_history_feature ON history(feature_id,timestamp);"
                          "COMMIT;",NULL,NULL,NULL)==SQLITE_OK;
}

// A SQLite backup includes committed WAL pages and preserves session IDs.
static BOOL copyHistory(NSString *root, NSString *stage) {
    NSString *file=[root stringByAppendingPathComponent:@"history.sqlite"];
    if (missing(file)) return YES;
    struct stat info;
    if (lstat(file.fileSystemRepresentation,&info)!=0 || !S_ISREG(info.st_mode)) return NO;
    for (NSString *suffix in @[@"-wal", @"-shm", @"-journal"]) {
        NSString *sidecar=[file stringByAppendingString:suffix];
        if (!missing(sidecar) && !isType(sidecar,S_IFREG)) return NO;
    }
    // An interrupted first launch may have created the file but not its schema.
    if (info.st_size==0 && missing([file stringByAppendingString:@"-wal"])) return YES;
    NSString *target=[stage stringByAppendingPathComponent:@"history.sqlite"];
    sqlite3 *source=NULL, *dest=NULL;
    BOOL ok=NO;
    if (sqlite3_open_v2(file.fileSystemRepresentation,&source,SQLITE_OPEN_READONLY|SQLITE_OPEN_NOFOLLOW,NULL)!=SQLITE_OK) goto done;
    if (sqlite3_open_v2(target.fileSystemRepresentation,&dest,SQLITE_OPEN_READWRITE|SQLITE_OPEN_CREATE|SQLITE_OPEN_NOFOLLOW,NULL)!=SQLITE_OK) goto done;
    sqlite3_backup *backup=sqlite3_backup_init(dest,"main",source,"main");
    if (!backup) goto done;
    int result=sqlite3_backup_step(backup,-1);
    if (sqlite3_backup_finish(backup)!=SQLITE_OK || result!=SQLITE_DONE) goto done;
    sqlite3_db_config(dest,SQLITE_DBCONFIG_TRUSTED_SCHEMA,0,NULL);
    ok=upgradeHistory(dest);
done:
    sqlite3_close(dest);
    sqlite3_close(source);
    return ok;
}

static BOOL copyLogs(NSString *root, NSString *stage) {
    NSFileManager *fm=NSFileManager.defaultManager;
    NSString *logs=[root stringByAppendingPathComponent:@"logs"];
    if (missing(logs)) return YES;
    if (!isType(logs,S_IFDIR)) return NO;
    NSArray *days=[fm contentsOfDirectoryAtPath:logs error:nil];
    NSString *out=[stage stringByAppendingPathComponent:@"logs"];
    if (!days || !privateDirectory(out)) return NO;
    NSPredicate *date=[NSPredicate predicateWithFormat:@"SELF MATCHES %@",@"[0-9]{4}-[0-9]{2}-[0-9]{2}"];
    for (NSString *day in days) {
        if (![date evaluateWithObject:day]) continue;
        NSString *folder=[logs stringByAppendingPathComponent:day];
        if (!isType(folder,S_IFDIR)) return NO;
        NSString *file=[folder stringByAppendingPathComponent:@"fixlang.jsonl"];
        if (missing(file)) continue;
        NSString *dest=[out stringByAppendingPathComponent:day];
        if (!isType(file,S_IFREG) || !privateDirectory(dest) ||
            ![fm copyItemAtPath:file toPath:[dest stringByAppendingPathComponent:@"fixlang.jsonl"] error:nil]) return NO;
    }
    return YES;
}

static BOOL stageData(NSString *root, NSString *stage, FLReadPassword password, FLInsertKey insert, NSSet *skip, NSError **error) {
    NSMutableDictionary *prefs=[FLConvertPreferences(root,error) mutableCopy];
    if (!prefs) return NO;
    for (NSString *source in @[@"history",@"logs"]) {
        if ([skip containsObject:source]) continue;
        BOOL ok=[source isEqual:@"history"] ? copyHistory(root,stage) : copyLogs(root,stage);
        if (!ok) {
            if (error) *error=[NSError errorWithDomain:@"FixLang.Archive" code:1 userInfo:@{@"source":source}];
            return NO;
        }
    }
    NSMutableSet *missingKeys=[NSMutableSet set];
    NSDictionary *keys=FLProviderKeys(root,prefs,password,skip,missingKeys);
    if (!keys) return NO;
    if (!missingKeys.count) {
        for (NSString *account in keys) {
            if (!insert(account,keys[account])) [missingKeys addObject:account];
        }
    }
    if (missingKeys.count) {
        if (error) *error=[NSError errorWithDomain:@"FixLang.Keys" code:1 userInfo:@{@"accounts":missingKeys}];
        return NO;
    }
    NSMutableDictionary *settings=[prefs[@"settings"] mutableCopy];
    for (NSString *account in keys) {
        NSArray *parts=[account componentsSeparatedByString:@"/"];
        settings[[NSString stringWithFormat:@"%@/stored/%@/%@",parts[0],parts[1],parts[2]]]=@"1";
    }
    prefs[@"settings"]=settings;
    NSData *json=[NSJSONSerialization dataWithJSONObject:prefs options:0 error:error];
    if (![json writeToFile:[stage stringByAppendingPathComponent:@"profiles.json"] options:NSDataWritingAtomic error:error]) return NO;
    return YES;
}

BOOL FLMigrateWithExclusions(NSString *root, FLReadPassword password, FLInsertKey insert, NSSet *skip, NSError **error) {
    if (missing(root) && !privateDirectory(root)) return NO;
    if (!isType(root,S_IFDIR)) return NO;
    // Foundation may shorten /private/var back to /var, which SQLite NOFOLLOW rejects.
    char resolved[PATH_MAX];
    if (!realpath(root.fileSystemRepresentation,resolved)) return NO;
    root=[NSFileManager.defaultManager stringWithFileSystemRepresentation:resolved length:strlen(resolved)];
    NSString *target=[root stringByAppendingPathComponent:@"native-v1"];
    if (!missing(target)) return isType(target,S_IFDIR) && isType([target stringByAppendingPathComponent:@"profiles.json"],S_IFREG);
    NSString *stage=[root stringByAppendingPathComponent:[@".migration-" stringByAppendingString:NSUUID.UUID.UUIDString]];
    if (!privateDirectory(stage)) return NO;
    if (stageData(root,stage,password,insert,skip,error) &&
        [NSFileManager.defaultManager moveItemAtPath:stage toPath:target error:error]) return YES;
    [NSFileManager.defaultManager removeItemAtPath:stage error:nil];
    return NO;
}

BOOL FLMigrate(NSString *root, FLReadPassword password, FLInsertKey insert, NSError **error) {
    return FLMigrateWithExclusions(root,password,insert,[NSSet set],error);
}

static NSDictionary *query(NSString *service, NSString *account) {
    return @{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService:service,(__bridge id)kSecAttrAccount:account};
}
static NSData *readItem(NSDictionary *item, OSStatus *result) {
    NSMutableDictionary *read=item.mutableCopy;
    read[(__bridge id)kSecReturnData]=@YES;
    CFTypeRef data=NULL;
    *result=SecItemCopyMatching((__bridge CFDictionaryRef)read,&data);
    return CFBridgingRelease(data);
}
static NSData *fixLangPassword(void) {
    // Electron uses the app name, with a suffix on newer Keychain accounts.
    for (NSString *name in @[@"fix-lang",@"FixLang"]) {
        NSString *service=[name stringByAppendingString:@" Safe Storage"];
        for (NSString *suffix in @[@" Key",@""]) {
            OSStatus result;
            NSData *data=readItem(query(service,[name stringByAppendingString:suffix]),&result);
            if (result!=errSecItemNotFound) return result==errSecSuccess ? data : nil;
        }
    }
    return nil;
}
static BOOL insertKey(NSString *account, NSData *value) {
    NSDictionary *item=query(FLProviderService,account);
    NSMutableDictionary *create=item.mutableCopy;
    create[(__bridge id)kSecValueData]=value;
    OSStatus result=SecItemAdd((__bridge CFDictionaryRef)create,NULL);
    if (result==errSecSuccess) return YES;
    // Until the directory rename commits, the old profile remains authoritative.
    if (result!=errSecDuplicateItem) return NO;
    NSDictionary *update=@{(__bridge id)kSecValueData:value};
    return SecItemUpdate((__bridge CFDictionaryRef)item,(__bridge CFDictionaryRef)update)==errSecSuccess;
}

NSString *FLPrepareData(NSString *root) {
    // Discard only interrupted staging directories created by this migration.
    // The app enforces one running instance before entering this path.
    NSFileManager *fm=NSFileManager.defaultManager;
    if (isType(root,S_IFDIR)) {
        for (NSString *name in [fm contentsOfDirectoryAtPath:root error:nil]) {
            if (![name hasPrefix:@".migration-"] || ![[NSUUID alloc] initWithUUIDString:[name substringFromIndex:11]]) continue;
            NSString *stage=[root stringByAppendingPathComponent:name];
            if (isType(stage,S_IFDIR)) [fm removeItemAtPath:stage error:nil];
        }
    }
    NSSet *skip=[NSSet set];
    for (;;) {
        NSError *error=nil;
        if (FLMigrateWithExclusions(root,^NSData *{ return fixLangPassword(); },
            ^BOOL(NSString *account, NSData *value){ return insertKey(account,value); },skip,&error))
            return [root stringByAppendingPathComponent:@"native-v1"];
        BOOL ja=[NSLocale.preferredLanguages.firstObject hasPrefix:@"ja"];
        NSAlert *alert=[NSAlert new];
        NSSet *accounts=error.userInfo[@"accounts"];
        NSString *source=error.userInfo[@"source"];
        if (source) {
            BOOL history=[source isEqual:@"history"];
            alert.messageText=history ? (ja ? @"履歴をコピーできませんでした" : @"Couldn’t copy history") :
                                        (ja ? @"ログをコピーできませんでした" : @"Couldn’t copy logs");
            alert.informativeText=ja ? @"元のファイルはそのままです。ファイルと空き容量を確認して再試行するか、このデータを省いて移行してください。" :
                @"The original files are intact. Check the files and free disk space, then retry. You can also skip this data and keep the original copy.";
        } else if (accounts.count) {
            NSMutableSet *providers=[NSMutableSet set];
            for (NSString *account in accounts) [providers addObject:[account componentsSeparatedByString:@"/"][1]];
            NSString *names=[[providers.allObjects sortedArrayUsingSelector:@selector(compare:)] componentsJoinedByString:@", "];
            alert.messageText=ja ? @"一部のキーを移行できませんでした" : @"Some provider keys couldn’t be transferred";
            NSString *message=ja ? @"キーチェーンへのアクセスを許可して再試行するか、設定で次のプロバイダーに再接続してください。" :
                @"Allow Keychain access and retry, or continue and reconnect these providers in Settings.";
            alert.informativeText=[NSString stringWithFormat:@"%@\n\n%@",message,names];
        } else {
            alert.messageText=ja ? @"データを移行できませんでした" : @"FixLang couldn’t migrate your data";
            alert.informativeText=ja ? @"元のデータはそのままです。空き容量とファイルのアクセス権を確認して、もう一度お試しください。" :
                @"Your original data is intact. Check disk space and access to the FixLang data folder, then try again.";
        }
        [alert addButtonWithTitle:ja ? @"再試行" : @"Retry"];
        [alert addButtonWithTitle:ja ? @"終了" : @"Quit"];
        if (accounts.count) [alert addButtonWithTitle:ja ? @"後で再接続" : @"Reconnect later"];
        if (source) [alert addButtonWithTitle:ja ? @"スキップ" : @"Skip this data"];
        NSModalResponse response=[alert runModal];
        if (response==NSAlertThirdButtonReturn) skip=source ? [skip setByAddingObject:source] : [skip setByAddingObjectsFromSet:accounts];
        else if (response!=NSAlertFirstButtonReturn) return nil;
    }
}
