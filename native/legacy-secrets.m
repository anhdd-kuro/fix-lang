#import "migration.h"
#import <CommonCrypto/CommonCrypto.h>
#import <sys/stat.h>

// Read-only compatibility with conf's AES-CBC store and Electron's macOS v10
// safeStorage. Only this application's named provider slots are imported.
static NSData *utf8Data(NSString *text) {
    return [text dataUsingEncoding:NSUTF8StringEncoding];
}

static NSData *decryptCBC(NSData *input, NSUInteger offset, NSData *password, NSData *salt,
                          CCPseudoRandomAlgorithm prf, unsigned rounds, size_t length, const void *iv) {
    if (!password.length || input.length<=offset || (input.length-offset)%kCCBlockSizeAES128) return nil;
    uint8_t key[kCCKeySizeAES256];
    if (CCKeyDerivationPBKDF(kCCPBKDF2,password.bytes,password.length,salt.bytes,salt.length,
                              prf,rounds,key,length)!=kCCSuccess) return nil;
    NSMutableData *data=[NSMutableData dataWithLength:input.length];
    size_t size=0;
    CCCryptorStatus result=CCCrypt(kCCDecrypt,kCCAlgorithmAES,kCCOptionPKCS7Padding,key,length,iv,
        (const uint8_t *)input.bytes+offset,input.length-offset,data.mutableBytes,data.length,&size);
    memset_s(key,sizeof key,0,sizeof key);
    if (result!=kCCSuccess) return nil;
    data.length=size;
    return data;
}

static NSDictionary *dictionary(NSData *data) {
    id value=data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    return [value isKindOfClass:NSDictionary.class] ? value : nil;
}

// Missing files are normal. An unreadable or linked file must not be treated as empty.
static BOOL absent(NSString *file) {
    struct stat info;
    return lstat(file.fileSystemRepresentation,&info)!=0 && errno==ENOENT;
}

static NSData *readRegular(NSString *file) {
    struct stat info;
    if (lstat(file.fileSystemRepresentation,&info) || !S_ISREG(info.st_mode)) return nil;
    return [NSData dataWithContentsOfFile:file options:NSDataReadingUncached error:nil];
}

NSDictionary *FLReadLegacyConfig(NSString *directory, NSError **error) {
    NSString *file=[directory stringByAppendingPathComponent:@"config.json"];
    if (absent(file)) return @{};
    NSData *data=readRegular(file);
    NSDictionary *config=dictionary(data);
    const uint8_t *iv=data.bytes;
    if (!config && data.length>17 && iv[16]==':') {
        NSData *password=utf8Data(@"fixlang-secure-encryption-key");
        NSMutableArray *decimal=[NSMutableArray array];
        for (int i=0;i<16;i++) [decimal addObject:@(iv[i]).stringValue];
        // Older conf versions passed Uint8Array.toString() as the salt.
        for (NSData *salt in @[[data subdataWithRange:NSMakeRange(0,16)],utf8Data([decimal componentsJoinedByString:@","])]) {
            config=dictionary(decryptCBC(data,17,password,salt,kCCPRFHmacAlgSHA512,10000,32,iv));
            if (config) break;
        }
    }
    if (!config && error) *error=[NSError errorWithDomain:@"FixLang.Config" code:1 userInfo:nil];
    return config;
}

static NSData *readSlot(NSString *encoded, NSData *password) {
    NSData *cipher=[[NSData alloc] initWithBase64EncodedString:encoded options:0];
    if (cipher.length<19 || memcmp(cipher.bytes,"v10",3)) return nil;
    NSData *key=decryptCBC(cipher,3,password,utf8Data(@"saltysalt"),kCCPRFHmacAlgSHA1,1003,16,"                ");
    if (!key.length || ![[NSString alloc] initWithData:key encoding:NSUTF8StringEncoding]) return nil;
    return key;
}

NSDictionary *FLProviderKeys(NSString *directory, NSDictionary *prefs, FLReadPassword password, NSSet *skip, NSMutableSet *unavailable) {
    NSDictionary *config=FLReadLegacyConfig(directory,nil);
    if (!config) return nil;
    NSMutableDictionary *keys=[NSMutableDictionary dictionary];
    NSDictionary *slots=@{@"openai":@[@"api",@"provisioning"],@"openrouter":@[@"api",@"provisioning"],
        @"anthropic":@[@"api"],@"bedrock":@[@"api",@"secret"],@"lmstudio":@[@"api"]};
    NSData *storagePassword=nil;
    BOOL requested=NO;
    for (NSString *profile in prefs[@"names"]) {
        if (![profile isKindOfClass:NSString.class] ||
            ![[NSPredicate predicateWithFormat:@"SELF MATCHES %@",@"[A-Za-z0-9_-]+"] evaluateWithObject:profile]) return nil;
        BOOL active=[profile isEqual:prefs[@"active"]];
        for (NSString *provider in slots) for (NSString *kind in slots[provider]) {
            NSString *native=[kind isEqual:@"provisioning"] ? @"admin" : kind;
            NSString *account=[NSString stringWithFormat:@"%@/%@/%@",profile,provider,native];
            if ([skip containsObject:account]) continue;
            NSString *name=[NSString stringWithFormat:@"%@-%@-key.%@.enc",provider,kind,profile];
            NSString *file=[directory stringByAppendingPathComponent:name];
            if (absent(file) && [provider isEqual:@"openrouter"]) {
                if (active) file=[directory stringByAppendingPathComponent:
                    [kind isEqual:@"api"] ? @"openai-api-key.enc" : @"openrouter-provisioning.enc"];
                if (absent(file) && [kind isEqual:@"api"]) {
                    id key=nil;
                    for (NSDictionary *entry in config[@"profiles"]) {
                        if ([entry[@"id"] isEqual:profile]) key=entry[@"settings"][@"apiKey"];
                    }
                    if (active && (![key isKindOfClass:NSString.class] || ![key length])) key=config[@"apiKey"];
                    if ([key isKindOfClass:NSString.class] && [key length]) keys[account]=utf8Data(key);
                }
            }
            if (absent(file)) continue;
            NSData *contents=readRegular(file);
            NSString *encoded=contents ? [[NSString alloc] initWithData:contents encoding:NSUTF8StringEncoding] : nil;
            encoded=[encoded stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (encoded && !encoded.length) continue;
            if (!requested) {
                requested=YES;
                storagePassword=password();
            }
            NSData *value=encoded && storagePassword.length ? readSlot(encoded,storagePassword) : nil;
            if (value) keys[account]=value;
            else [unavailable addObject:account];
        }
    }
    return keys;
}
