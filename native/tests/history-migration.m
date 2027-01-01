#import "../migration.h"
#include <assert.h>
#include <sqlite3.h>

static BOOL migrate(NSString *root) {
    return FLMigrate(root, ^NSData *{ abort(); }, ^BOOL(NSString *account, NSData *value) { abort(); }, nil);
}

static NSString *disposableDirectory(void) {
    char resolved[PATH_MAX];
    assert(realpath(NSTemporaryDirectory().fileSystemRepresentation, resolved));
    NSString *root = [[NSString stringWithUTF8String:resolved] stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    assert([NSFileManager.defaultManager createDirectoryAtPath:root withIntermediateDirectories:NO attributes:nil error:nil]);
    return root;
}

static void verifyOldDatabase(BOOL withCost) {
    NSString *root = disposableDirectory();
    NSString *source = [root stringByAppendingPathComponent:@"history.sqlite"];
    NSString *destination = [root stringByAppendingPathComponent:@"native-v1/history.sqlite"];
    sqlite3 *db = NULL;
    assert(sqlite3_open(source.fileSystemRepresentation, &db) == SQLITE_OK);
    assert(sqlite3_exec(db, "CREATE TABLE history (id INTEGER PRIMARY KEY AUTOINCREMENT, feature_id TEXT NOT NULL,"
                            "original TEXT, corrected TEXT, timestamp TEXT NOT NULL, prompt_tokens INTEGER,"
                            "completion_tokens INTEGER, model TEXT, resolved_model TEXT, preset_name TEXT);"
                            "INSERT INTO history VALUES(42,'corrections','source','result','2026',2,3,'model','resolved','Correction');",
                        NULL, NULL, NULL) == SQLITE_OK);
    if (withCost) {
        assert(sqlite3_exec(db, "ALTER TABLE history ADD COLUMN estimated_cost_usd REAL;"
                                "ALTER TABLE history ADD COLUMN provider TEXT;"
                                "ALTER TABLE history ADD COLUMN price_prompt TEXT;"
                                "ALTER TABLE history ADD COLUMN price_completion TEXT;"
                                "ALTER TABLE history ADD COLUMN cost_status TEXT;"
                                "ALTER TABLE history ADD COLUMN session_json TEXT;"
                                "UPDATE history SET estimated_cost_usd=0.125, provider='openai', session_json='{}';",
                            NULL, NULL, NULL) == SQLITE_OK);
    }
    sqlite3_close(db);
    NSData *original = [NSData dataWithContentsOfFile:source];
    assert(migrate(root));
    assert([original isEqual:[NSData dataWithContentsOfFile:source]]);
    assert(sqlite3_open(destination.fileSystemRepresentation, &db) == SQLITE_OK);
    sqlite3_stmt *statement = NULL;
    assert(sqlite3_prepare_v2(db, "SELECT estimated_cost_usd,provider,session_json FROM history "
                                  "WHERE id=42 AND original='source' AND corrected='result' AND prompt_tokens=2 "
                                  "AND completion_tokens=3 AND combo_run_id IS NULL AND combo_step_index IS NULL "
                                  "AND price_prompt IS NULL AND price_completion IS NULL AND cost_status IS NULL",
                              -1, &statement, NULL) == SQLITE_OK);
    assert(sqlite3_step(statement) == SQLITE_ROW);
    if (withCost) {
        assert(sqlite3_column_double(statement, 0) == 0.125);
        assert(strcmp((const char *)sqlite3_column_text(statement, 1), "openai") == 0);
        assert(strcmp((const char *)sqlite3_column_text(statement, 2), "{}") == 0);
    } else {
        for (int i = 0; i < 3; i++) assert(sqlite3_column_type(statement, i) == SQLITE_NULL);
    }
    sqlite3_finalize(statement);
    assert(sqlite3_exec(db, "INSERT INTO history (feature_id,timestamp,combo_run_id,combo_step_index)"
                            " VALUES('corrections','2027','run',0)", NULL, NULL, NULL) == SQLITE_OK);
    assert(sqlite3_last_insert_rowid(db) == 43);
    sqlite3_close(db);
    assert([NSFileManager.defaultManager removeItemAtPath:root error:nil]);
}

int main(void) {
    @autoreleasepool {
        NSString *broken=disposableDirectory();
        NSString *damaged=[broken stringByAppendingPathComponent:@"history.sqlite"];
        assert([@"damaged" writeToFile:damaged atomically:YES encoding:NSUTF8StringEncoding error:nil]);
        NSError *error=nil;
        FLReadPassword unexpected=^NSData *{ abort(); };
        FLInsertKey noKeys=^BOOL(NSString *account, NSData *value) { abort(); };
        assert(!FLMigrate(broken,unexpected,noKeys,&error));
        assert([error.userInfo[@"source"] isEqual:@"history"]);
        assert(FLMigrateWithExclusions(broken,unexpected,noKeys,[NSSet setWithObject:@"history"],nil));
        assert([[NSString stringWithContentsOfFile:damaged encoding:NSUTF8StringEncoding error:nil] isEqual:@"damaged"]);
        assert([NSFileManager.defaultManager removeItemAtPath:broken error:nil]);
        verifyOldDatabase(NO);
        verifyOldDatabase(YES);
        NSFileManager *fm = NSFileManager.defaultManager;
        NSString *root = disposableDirectory();
        NSString *source = [root stringByAppendingPathComponent:@"history.sqlite"];
        NSString *target = [root stringByAppendingPathComponent:@"target"];
        assert([NSData.data writeToFile:target atomically:YES]);
        assert([fm createSymbolicLinkAtPath:source withDestinationPath:target error:nil]);
        assert(!migrate(root));
        assert([fm removeItemAtPath:source error:nil]);
        assert([@"invalid" writeToFile:source atomically:YES encoding:NSUTF8StringEncoding error:nil]);
        assert(!migrate(root));
        assert([NSData.data writeToFile:source atomically:YES]);
        NSString *sidecar = [source stringByAppendingString:@"-wal"];
        assert([fm createSymbolicLinkAtPath:sidecar withDestinationPath:target error:nil]);
        assert(!migrate(root));
        assert([fm removeItemAtPath:sidecar error:nil]);
        assert(migrate(root));
        assert(![fm fileExistsAtPath:[root stringByAppendingPathComponent:@"native-v1/history.sqlite"]]);
        assert([fm removeItemAtPath:root error:nil]);
        puts("Verified staged history upgrades from pre-cost and pre-combo schemas.");
    }
}
