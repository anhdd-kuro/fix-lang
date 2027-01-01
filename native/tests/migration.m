#import "../migration.h"
#include <assert.h>
#include <sqlite3.h>

static NSData *data(NSString *value) { return [value dataUsingEncoding:NSUTF8StringEncoding]; }
static NSData *file(NSString *path) { return [NSData dataWithContentsOfFile:path]; }
static void run(NSString *root) {
    NSString *dest=[root stringByAppendingPathComponent:@"native-v1"];
    NSString *config=[root stringByAppendingPathComponent:@"config.json"];
    NSData *original=file(config);
    assert([[FLReadLegacyConfig(root,nil) objectForKey:@"currentProfileId"] isEqual:@"work"]);
    assert([file([root stringByAppendingPathComponent:@"previous.json"]) writeToFile:config atomically:YES]);
    assert([[FLReadLegacyConfig(root,nil) objectForKey:@"currentProfileId"] isEqual:@"work"]);
    FLReadPassword password=^NSData *{ return data(@"fixture-password"); };
    FLInsertKey unexpected=^BOOL(NSString *account, NSData *value){ abort(); };
    assert([data(@"invalid") writeToFile:config atomically:YES]);
    assert(!FLMigrate(root,password,unexpected,nil));
    assert([original writeToFile:config atomically:YES]);
    sqlite3 *db=NULL;
    assert(sqlite3_open([root stringByAppendingPathComponent:@"history.sqlite"].fileSystemRepresentation,&db)==SQLITE_OK);
    assert(sqlite3_exec(db,"PRAGMA journal_mode=WAL; CREATE TABLE history (id,feature_id,original,corrected,timestamp,session_json,combo_run_id,combo_step_index,prompt_tokens,completion_tokens,model,resolved_model,preset_name);"
        "INSERT INTO history VALUES (12,'corrections','before','after','2026','{}','combo',1,1,1,'fixture','fixture','fixture')",NULL,NULL,NULL)==SQLITE_OK);
    NSString *empty=[root stringByAppendingPathComponent:@"anthropic-api-key.home.enc"];
    assert([data(@"  ") writeToFile:empty atomically:YES]);
    NSError *failure=nil;
    assert(!FLMigrate(root,^NSData *{return nil;},unexpected,&failure));
    assert([failure.userInfo[@"accounts"] count]==4);
    assert(!FLMigrate(root,^NSData *{return data(@"wrong");},unexpected,nil));
    NSMutableDictionary *keys=[NSMutableDictionary dictionary];
    FLInsertKey insert=^BOOL(NSString *account,NSData *value) {
        if (keys[account]) return [keys[account] isEqual:value];
        keys[account]=value;
        return YES;
    };
    assert(!FLMigrate(root,password,^BOOL(NSString *account,NSData *value){
        return keys.count<2 && insert(account,value);
    },nil));
    assert(![NSFileManager.defaultManager fileExistsAtPath:dest]);
    assert(FLMigrate(root,password,insert,nil));
    assert(keys.count==5);
    assert([keys[@"work/openai/api"] isEqual:data(@"fixture-openai")]);
    assert([keys[@"work/openrouter/api"] isEqual:data(@"fixture-router")]);
    assert([keys[@"work/openrouter/admin"] isEqual:data(@"fixture-admin")]);
    assert([keys[@"home/openrouter/api"] isEqual:data(@"fixture-home")]);
    assert([keys[@"home/bedrock/secret"] isEqual:data(@"fixture-bedrock")]);
    assert([file(config) isEqual:original]);
    assert([file([dest stringByAppendingPathComponent:@"logs/2026-11-01/fixlang.jsonl"])
        isEqual:file([root stringByAppendingPathComponent:@"logs/2026-11-01/fixlang.jsonl"])]);
    NSData *json=file([dest stringByAppendingPathComponent:@"profiles.json"]);
    NSDictionary *prefs=[NSJSONSerialization JSONObjectWithData:json options:0 error:nil];
    for (NSData *value in keys.allValues) assert([json rangeOfData:value options:0 range:NSMakeRange(0,json.length)].location==NSNotFound);
    assert([prefs[@"language"] isEqual:@"ja"] && [prefs[@"active"] isEqual:@"work"]);
    assert([prefs[@"settings"][@"work/stored/openrouter/admin"] isEqual:@"1"]);
    assert([prefs[@"settings"][@"work/model"] isEqual:@"openai::fixture"]);
    assert([prefs[@"settings"][@"work/preset/correction/hotkey"] isEqual:@"Command+Shift+L"]);
    assert(FLMigrate(root,^NSData *{abort();},unexpected,nil));
    assert(sqlite3_exec(db,"DELETE FROM history",NULL,NULL,NULL)==SQLITE_OK);
    sqlite3_close(db);
    assert(sqlite3_open([dest stringByAppendingPathComponent:@"history.sqlite"].fileSystemRepresentation,&db)==SQLITE_OK);
    sqlite3_stmt *statement=NULL;
    assert(sqlite3_prepare_v2(db,"SELECT id FROM history WHERE corrected='after'",-1,&statement,NULL)==SQLITE_OK);
    assert(sqlite3_step(statement)==SQLITE_ROW && sqlite3_column_int(statement,0)==12);
    assert(sqlite3_step(statement)==SQLITE_DONE);
    sqlite3_finalize(statement);
    sqlite3_close(db);
    assert(FLMigrate([root stringByAppendingPathComponent:@"fresh"],^NSData *{abort();},unexpected,nil));
    NSString *damaged=[root stringByAppendingPathComponent:@"damaged"];
    assert([NSFileManager.defaultManager createDirectoryAtPath:damaged withIntermediateDirectories:NO attributes:nil error:nil]);
    assert([original writeToFile:[damaged stringByAppendingPathComponent:@"config.json"] atomically:YES]);
    assert([data(@"corrupt") writeToFile:[damaged stringByAppendingPathComponent:@"openai-api-key.work.enc"] atomically:YES]);
    assert(!FLMigrate(damaged,password,unexpected,&failure));
    NSSet *unavailable=failure.userInfo[@"accounts"];
    assert([unavailable isEqual:[NSSet setWithObject:@"work/openai/api"]]);
    [keys removeAllObjects];
    assert(FLMigrateWithExclusions(damaged,^NSData *{abort();},insert,unavailable,nil));
    assert(keys.count==1 && [keys[@"home/openrouter/api"] isEqual:data(@"fixture-home")]);
    for (NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:root error:nil])
        assert(![name hasPrefix:@".migration-"]);
}
int main(int argc, char **argv) {
    @autoreleasepool {
        assert(argc==2);
        run([NSString stringWithUTF8String:argv[1]]);
    }
}
