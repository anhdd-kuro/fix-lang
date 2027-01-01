#import <Foundation/Foundation.h>

#define FLProviderService @"com.fixlang.app.providers"
typedef NSData *(^FLReadPassword)(void);
typedef BOOL (^FLInsertKey)(NSString *account, NSData *value);
NSDictionary *FLReadLegacyConfig(NSString *directory, NSError **error);
NSDictionary *FLConvertPreferences(NSString *directory, NSError **error);
NSDictionary *FLProviderKeys(NSString *directory, NSDictionary *prefs, FLReadPassword password, NSSet *skip, NSMutableSet *unavailable);
BOOL FLMigrateWithExclusions(NSString *root, FLReadPassword password, FLInsertKey insert, NSSet *skip, NSError **error);
BOOL FLMigrate(NSString *root, FLReadPassword password, FLInsertKey insert, NSError **error);
NSString *FLPrepareData(NSString *root);
