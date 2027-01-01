#import "../updater.m"
#include <assert.h>
#include <sys/stat.h>

static void writeFixture(NSString *file, NSString *text) {
    assert([text writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil]);
    assert(!chmod(file.fileSystemRepresentation, 0700));
}

static void testHelper(void) {
    NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSString *app = [dir stringByAppendingPathComponent:@"Test $HOME/FixLang.app"];
    NSString *contents = [app stringByAppendingPathComponent:@"Contents"];
    assert([NSFileManager.defaultManager createDirectoryAtPath:contents withIntermediateDirectories:YES attributes:nil error:nil]);
    NSString *plist = [contents stringByAppendingPathComponent:@"Info.plist"];
    NSString *brew = [dir stringByAppendingPathComponent:@"brew"];
    NSString *opener = [dir stringByAppendingPathComponent:@"open"];
    NSString *marker = [dir stringByAppendingPathComponent:@"pending-update.json"];
    NSString *failure = [marker stringByAppendingString:@".failed"];
    NSString *called = [dir stringByAppendingPathComponent:@"opened"];
    writeFixture(brew, @"#!/bin/sh\n[ \"$*\" = 'upgrade --cask anhdd-kuro/tap/fixlang' ] && [ \"$NONINTERACTIVE\" = 1 ] && [ \"$HOMEBREW_NO_AUTO_UPDATE\" = 1 ]\n");
    writeFixture(opener, @"#!/bin/sh\n[ \"$1\" = '-a' ] && printf '%s' \"$2\" > \"$0\"ed\n");
    for (NSString *version in @[@"0.40.0", @"0.38.0"]) {
        NSDictionary *info = @{@"CFBundleShortVersionString":version};
        assert([info writeToURL:[NSURL fileURLWithPath:plist] error:nil]);
        NSTask *task = command(@"/bin/sh", @[@"-c", helper, @"fixlang", @"99999999", brew, app, marker, opener, @"0.38.0"]);
        assert([task launchAndReturnError:nil]);
        [task waitUntilExit];
        assert(!task.terminationStatus);
        assert([NSFileManager.defaultManager fileExistsAtPath:failure] == [version isEqual:@"0.38.0"]);
        assert([[NSString stringWithContentsOfFile:called encoding:NSUTF8StringEncoding error:nil] isEqual:app]);
    }
    writeFixture(brew, @"#!/bin/sh\nif [ \"$1\" = update ]; then exit 1; fi\n[ \"$*\" = 'info --cask anhdd-kuro/tap/fixlang --json=v2' ] || exit 1\nprintf '%s' '{\"casks\":[{\"token\":\"fixlang\",\"version\":\"0.40.0\",\"tap\":\"anhdd-kuro/tap\"}]}'\n");
    NSString *image = [dir stringByAppendingPathComponent:@"hash--FixLang-0.40.0-arm64.dmg"];
    writeFixture([image stringByAppendingString:@".incomplete"], @"123");
    assert(downloaded(dir, @"0.40.0") == 3);
    assert(downloaded(dir, @"0.40.1") == 0);
    writeFixture(image, @"123456");
    assert(downloaded(dir, @"0.40.0") == 6);
    NSOperation *operation = [NSOperation new];
    assert([probe(brew, YES, operation) isEqual:@"0.40.0"]);
    [operation cancel];
    assert(!probe(brew, YES, operation));
    assert([NSFileManager.defaultManager removeItemAtPath:dir error:nil]);
}

int main(void) {
    @autoreleasepool {
        assert(newer(@"0.40.0", @"0.9.0"));
        assert(!newer(@"0.40.0", @"0.40.0"));
        assert(!newer(@"0.40.0", nil));
        for (id bad in @[@"01.2.3", @"0.40.0\n", @"0.40.0-preview", @"../../..", @"", NSNull.null, @1]) {
            assert(!stable(bad));
        }
        assert(!brewForBundle(@"0.40.0", @"/tmp/FixLang.app"));
        NSDictionary *release = @{@"tag_name":@"v0.40.0", @"draft":@NO, @"prerelease":@NO};
        assert([releaseVersion(release) isEqual:@"0.40.0"]);
        NSMutableDictionary *other = release.mutableCopy;
        other[@"assets"] = @[@{@"name":@"FixLang-0.40.0-arm64.dmg", @"size":@6000000}];
        assert(imageSize(other, @"0.40.0") == 6000000);
        assert(imageSize(other, @"0.40.1") == 0);
        other[@"prerelease"] = @YES;
        assert(!releaseVersion(other));
        other[@"prerelease"] = @NO;
        other[@"tag_name"] = @"blood-v0.39.0";
        assert(!releaseVersion(other));
        assert(!caskVersion([@"{\"casks\":[{\"token\":\"fixlang-blood\",\"tap\":\"anhdd-kuro/tap\",\"version\":\"0.39.0\"}]}" dataUsingEncoding:NSUTF8StringEncoding]));
        NSString *app = @"/Applications/FixLang.app";
        NSDictionary *pending = @{@"fromVersion":@"0.38.0", @"toVersion":@"0.40.0", @"startedAt":@100, @"appPath":app};
        assert(reconcile(nil, @"0.40.0", app, 200, NO) == NoUpdate);
        assert(reconcile(pending, @"0.38.0", app, 200, NO) == InFlight);
        assert(reconcile(pending, @"0.38.0", app, 200, YES) == Failed);
        assert(reconcile(pending, @"0.38.0", app, 1200100, NO) == Failed);
        assert(reconcile(pending, @"0.40.0", @"/tmp/FixLang.app", 200, NO) == WrongCopy);
        assert(reconcile(pending, @"0.40.0", app, 200, NO) == Installed);
        assert(reconcile(pending, @"1.0.0", app, 200, NO) == Installed);
        testHelper();
    }
    return 0;
}
