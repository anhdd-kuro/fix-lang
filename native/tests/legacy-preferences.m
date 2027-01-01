#import "../migration.h"
#include <assert.h>

static NSDictionary *fixture;
NSDictionary *FLReadLegacyConfig(NSString *directory, NSError **error) {
    (void)directory;
    (void)error;
    return fixture;
}

static void writeStore(NSString *directory, NSString *name, NSDictionary *dictionary) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:dictionary options:0 error:NULL];
    assert([data writeToFile:[directory stringByAppendingPathComponent:name] atomically:YES]);
}

static void verifyImport(NSString *directory) {
    fixture = @{};
    NSDictionary *fresh = FLConvertPreferences(directory, NULL);
    assert([fresh[@"theme"] isEqual:@"Blood"]);
    assert([fresh[@"active"] isEqual:@"default"]);
    assert([fresh[@"names"][@"default"] isEqual:@"Default"]);

    writeStore(directory, @"theme.json", @{@"themeId":@"vitesse-dark"});
    assert([FLConvertPreferences(directory, NULL)[@"theme"] isEqual:@"Blood"]);
    writeStore(directory, @"theme.json", @{@"themeId":@"unknown"});
    assert([FLConvertPreferences(directory, NULL)[@"theme"] isEqual:@"Blood"]);
    writeStore(directory, @"theme.json", @{@"themeId":@"vitesse-light"});
    assert([FLConvertPreferences(directory, NULL)[@"theme"] isEqual:@"Vitesse · Light"]);
    writeStore(directory, @"locale.json", @{@"locale":@"ja"});
    writeStore(directory, @"theme.json", @{@"themeId":@"github-light"});
    writeStore(directory, @"appearance.json", @{@"fontSize":@"custom", @"customFontSize":@"14"});
    writeStore(directory, @"keyBindings.json", @{@"keyBindings":@{@"profileSwitch":@"Command+3"}});
    writeStore(directory, @"outputMode.json", @{@"correctionOutputMode":@"popup"});
    writeStore(directory, @"secretGuard.json", @{@"secretGuard":@{@"mode":@"mask",@"highEntropyRule":@YES}});
    writeStore(directory, @"selectionGuards.json", @{@"selectionGuards":@{
        @"deniedBundleIds":@[@" COM.example.Bank ", @"com.example.bank", @"org.calendar"], @"maxSelectionChars":@0
    }});
    writeStore(directory, @"autocompleteUsage.json", @{@"days":@{
        @"1970-01-02":@{@"estimatedCostUsd":@0.5}, @"invalid":@{@"estimatedCostUsd":@9}
    }});
    NSDictionary *first = @{@"id":@"profile_one", @"name":@"Work", @"settings":@{
        @"apiKey":@"must-never-persist",
        @"models":@[
            @{@"id":@"overlap", @"provider":@"openrouter", @"pricing":@{@"prompt":@"0.001", @"completion":@"0.002"}},
            @{@"id":@"overlap", @"provider":@"openai"},
            @{@"id":@"llama3:8b", @"local":@{@"path":@"private"}},
            @{@"id":@"older-entry"}
        ],
        @"selectedModel":@"openrouter::overlap", @"defaultReasoningEffort":@"xhigh",
        @"openaiProjectId":@"project-id",
        @"providerEndpoints":@{@"bedrock":@{@"host":@"us-west-2",@"port":@0},
                               @"lmstudio":@{@"host":@"localhost",@"port":@1235}},
        @"settingsAutocomplete":@{@"enabled":@YES,@"dailyCostCapUsd":@2.5,@"model":@"ollama::llama3:8b"},
        @"settingsCorrect":@{@"selectedPresetId":@"custom/foo", @"presets":@[
            @{@"id":@"correction", @"name":@"Fix", @"hotkey":@"", @"systemPrompt":@"Keep this prompt.\n"},
            @{@"id":@"caveman", @"name":@"Caveman", @"extraOptions":@{@"cavemanMode":@"ultra"}},
            @{@"id":@"ask", @"name":@"Ask AI", @"outputMode":@"inherit", @"markdownOutput":@NO},
            @{@"id":@"custom/foo", @"name":@"Custom", @"hotkey":@"Command+4", @"model":@"overlap",
              @"outputMode":@"popup", @"reasoning":@"minimal", @"systemPrompt":@" # Header\n日本語 "}
        ], @"combos":@[
            @{@"id":@"combo-id", @"name":@"Two steps", @"hotkey":@"Alt+1", @"steps":@[
                @{@"presetId":@"custom/foo"}, @{@"presetId":@"ask", @"inlineInput":@"What changed?"}
            ]},
            @{@"id":@"perfect-prompt", @"name":@"My combo", @"steps":@[
                @{@"presetId":@"correction"}, @{@"presetId":@"summarize"}
            ]}
        ]}
    }};
    NSDictionary *second = @{@"id":@"profile_two", @"name":@"Home", @"settings":@{
        @"models":@[@{@"provider":@"ollama", @"id":@"abc"},
                    @{@"provider":@"openai",@"id":@"gpt-4.1-mini", @"created":@1},
                    @{@"provider":@"openrouter",@"id":@"openai/gpt-5-mini",@"created":@2}],
        @"settingsAutocomplete":@{@"enabled":@NO,@"dailyCostCapUsd":@0}
    }};
    fixture = @{@"currentProfileId":@"profile_two", @"profiles":@[first,second]};
    NSError *error = nil;
    NSDictionary *imported = FLConvertPreferences(directory, &error);
    assert(!error && [imported[@"active"] isEqual:@"profile_two"]);
    assert([imported[@"names"][@"profile_one"] isEqual:@"Work"]);
    assert([imported[@"language"] isEqual:@"ja"]);
    assert([imported[@"theme"] isEqual:@"GitHub · Light"]);
    NSDictionary *settings = imported[@"settings"];
    for (NSString *key in settings) assert([settings[key] isKindOfClass:NSString.class]);
    assert([settings[@"profileOrder"] isEqual:@"profile_one\nprofile_two"]);
    assert([settings[@"profile_one/output"] isEqual:@"popup"]);
    assert([settings[@"profile_two/secretMode"] isEqual:@"mask-entropy"]);
    assert([settings[@"profile_one/deniedBundleIds"] isEqual:@"com.example.bank\norg.calendar"]);
    assert([settings[@"profile_one/maxSelectionChars"] isEqual:@"0"]);
    assert([settings[@"profile_one/appearance/customFontSize"] isEqual:@"14"]);
    assert([settings[@"profile_two/profileSwitch"] isEqual:@"Command+3"]);
    assert([settings[@"profile_one/model"] isEqual:@"openrouter::overlap"]);
    assert([settings[@"profile_two/model"] isEqual:@"openrouter::openai/gpt-5-mini"]);
    assert([settings[@"profile_one/effort"] isEqual:@"high"]);
    assert([settings[@"profile_one/host/bedrock"] isEqual:@"us-west-2"]);
    assert([settings[@"profile_one/port/lmstudio"] isEqual:@"1235"]);
    assert([settings[@"profile_one/project/openai"] isEqual:@"project-id"]);
    assert(!settings[@"profile_two/host/bedrock"]);
    NSData *json = [settings[@"profile_one/models/openrouter"] dataUsingEncoding:NSUTF8StringEncoding];
    NSArray *models = [NSJSONSerialization JSONObjectWithData:json options:0 error:NULL];
    assert(models.count == 2 && [models[0][@"prompt_price"] isEqual:@"0.001"]);
    assert([settings[@"profile_one/models/ollama"] containsString:@"llama3:8b"]);
    assert([settings[@"profile_one/autocomplete"] isEqual:@"1"]);
    assert([settings[@"profile_one/autocompleteModel"] isEqual:@"ollama::llama3:8b"]);
    assert([settings[@"profile_one/autocompleteCap"] isEqual:@"2.5"]);
    assert([settings[@"profile_one/autocomplete/1"] isEqual:@"0.5"]);
    assert([settings[@"profile_two/autocompleteCap"] isEqual:@"0"]);
    assert([settings[@"profile_one/preset/correction/hotkey"] isEqual:@""]);
    assert([settings[@"profile_one/preset/correction/prompt"] isEqual:@"Keep this prompt.\n"]);
    assert([settings[@"profile_one/preset/caveman/intensity"] isEqual:@"ultra"]);
    assert([settings[@"profile_one/preset/ask/output"] isEqual:@""]);
    assert([settings[@"profile_one/preset/ask/markdownOutput"] isEqual:@"0"]);
    assert([settings[@"profile_one/preset/ask/requiresInput"] isEqual:@"1"]);
    assert([settings[@"profile_one/presets"] isEqual:@"presets-1"]);
    assert([settings[@"profile_one/selectedPresetId"] isEqual:@"presets-1"]);
    assert([settings[@"profile_one/preset/presets-1/model"] isEqual:@"openai::overlap"]);
    assert([settings[@"profile_one/preset/presets-1/reasoning"] isEqual:@"low"]);
    assert([settings[@"profile_one/preset/presets-1/prompt"] isEqual:@" # Header\n日本語 "]);
    assert([settings[@"profile_one/preset/combos-2/steps"] isEqual:@"presets-1\nask"]);
    assert([settings[@"profile_one/preset/combos-2/question/1"] isEqual:@"What changed?"]);
    assert([settings[@"profile_one/preset/perfect-prompt/steps"] isEqual:@"correction\nsummarize"]);
    assert([settings[@"profile_one/nextPresetId"] isEqual:@"3"]);
    assert(!settings[@"profile_two/preset/presets-1/model"]);
    assert(![imported.description containsString:@"must-never-persist"]);
    assert([imported isEqual:FLConvertPreferences(directory, NULL)]);

    fixture = @{@"profiles":@[first,first]};
    assert(!FLConvertPreferences(directory, &error) && error);
    fixture = @{@"profiles":@[@{@"id":@"../escape", @"name":@"Bad", @"settings":@{}}]};
    assert(!FLConvertPreferences(directory, NULL));
    fixture = @{@"profiles":@[@{@"id":@"x", @"name":@"Bad", @"settings":NSNull.null}]};
    assert(!FLConvertPreferences(directory, NULL));
    fixture = @{@"profiles":@[@{@"id":@"x", @"settings":@{@"settingsCorrect":@"not an object"}}]};
    assert(!FLConvertPreferences(directory, NULL));
    fixture = @{};
    writeStore(directory, @"selectionGuards.json", @{@"selectionGuards":@{@"maxSelectionChars":@NO}});
    writeStore(directory, @"secretGuard.json", @{@"secretGuard":@{@"mode":@"bad"}});
    NSDictionary *safe = FLConvertPreferences(directory, NULL)[@"settings"];
    assert(!safe[@"default/maxSelectionChars"]);
    assert([safe[@"default/secretMode"] isEqual:@"confirm"]);
    NSString *destination = [directory stringByAppendingPathComponent:@"secretGuard.json"];
    assert([@"{" writeToFile:destination atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
    assert(!FLConvertPreferences(directory, NULL));
    NSFileManager *fm = NSFileManager.defaultManager;
    assert([fm removeItemAtPath:destination error:NULL]);
    assert([fm createSymbolicLinkAtPath:destination withDestinationPath:@"locale.json" error:NULL]);
    assert(!FLConvertPreferences(directory, NULL));
}

int main(void) {
    @autoreleasepool {
        NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
        NSFileManager *fm = NSFileManager.defaultManager;
        assert([fm createDirectoryAtPath:directory withIntermediateDirectories:NO attributes:nil error:NULL]);
        verifyImport(directory);
        assert([fm removeItemAtPath:directory error:NULL]);
        puts("Legacy preference conversion passed");
    }
}
