#import "migration.h"
#include <sys/stat.h>

// 0.38 stores ids from backgrounds.ts, while native stores the full palette name.
static NSString *themeName(NSString *identifier) {
    NSDictionary *names = @{
        @"absolutely-light": @"Absolutely · Light",
        @"amoled-light": @"AMOLED · Light",
        @"aura-light": @"Aura · Light",
        @"ayu-light": @"Ayu Light · Light",
        @"catppuccin-latte": @"Catppuccin · Light",
        @"claude-light": @"Claude · Light",
        @"cobalt2-light": @"Cobalt2 · Light",
        @"codex-light": @"Codex · Light",
        @"cursor-light": @"Cursor · Light",
        @"dracula-alucard": @"Dracula Alucard · Light",
        @"everforest-light": @"Everforest · Light",
        @"flexoki-light": @"Flexoki · Light",
        @"github-light": @"GitHub · Light",
        @"karabiner-light": @"Karabiner · Light",
        @"lavender-light": @"Lavender · Light",
        @"night-owl-light": @"Light Owl · Light",
        @"linear-light": @"Linear · Light",
        @"lucent-orng-light": @"Lucent Orng · Light",
        @"material-lighter": @"Material Lighter · Light",
        @"matrix-light": @"Matrix · Light",
        @"mercury-light": @"Mercury · Light",
        @"min-light": @"Min Light · Light",
        @"monokai-light": @"Monokai · Light",
        @"nord-snow": @"Nord Snow · Light",
        @"notion-light": @"Notion · Light",
        @"one-light": @"One Light · Light",
        @"opencode-light": @"OpenCode · Light",
        @"orng-light": @"Orng · Light",
        @"osaka-jade-light": @"Osaka Jade · Light",
        @"proof-light": @"Proof · Light",
        @"raycast-light": @"Raycast · Light",
        @"rose-pine-dawn": @"Rose Pine · Light",
        @"shades-of-purple-light": @"Shades of Purple · Light",
        @"solarized-light": @"Solarized · Light",
        @"synthwave-84-light": @"Synthwave '84 · Light",
        @"tokyo-night-light": @"Tokyo Night Light · Light",
        @"vercel-light": @"Vercel · Light",
        @"vesper-light": @"Vesper · Light",
        @"vitesse-light": @"Vitesse · Light",
        @"vscode-plus-light": @"VS Code Plus · Light",
        @"xcode-light": @"Xcode · Light",
        @"absolutely-dark": @"Absolutely · Dark",
        @"amoled": @"AMOLED · Dark",
        @"aura": @"Aura · Dark",
        @"ayu": @"Ayu · Dark",
        @"ayu-mirage": @"Ayu Mirage · Dark",
        @"carbonfox": @"Carbonfox · Dark",
        @"catppuccin-mocha": @"Catppuccin · Dark",
        @"catppuccin-frappe": @"Catppuccin Frappe · Dark",
        @"catppuccin-macchiato": @"Catppuccin Macchiato · Dark",
        @"claude-dark": @"Claude · Dark",
        @"cobalt2": @"Cobalt2 · Dark",
        @"codex-dark": @"Codex · Dark",
        @"cursor": @"Cursor · Dark",
        @"dracula": @"Dracula · Dark",
        @"everforest": @"Everforest · Dark",
        @"flexoki": @"Flexoki · Dark",
        @"github-dark": @"GitHub · Dark",
        @"gruvbox": @"Gruvbox · Dark",
        @"kanagawa-wave": @"Kanagawa · Dark",
        @"karabiner-dark": @"Karabiner · Dark",
        @"lavender-dark": @"Lavender · Dark",
        @"linear-dark": @"Linear · Dark",
        @"lucent-orng": @"Lucent Orng · Dark",
        @"material": @"Material · Dark",
        @"matrix": @"Matrix · Dark",
        @"mercury": @"Mercury · Dark",
        @"min-dark": @"Min Dark · Dark",
        @"monokai": @"Monokai · Dark",
        @"night-owl": @"Night Owl · Dark",
        @"nord": @"Nord · Dark",
        @"notion-dark": @"Notion · Dark",
        @"oc-2": @"OC-2 · Dark",
        @"ocean-navy": @"Ocean Navy · Dark",
        @"ocean-teal": @"Ocean Teal · Dark",
        @"one-dark": @"One Dark · Dark",
        @"one-dark-pro": @"One Dark Pro · Dark",
        @"opencode": @"OpenCode · Dark",
        @"orng": @"Orng · Dark",
        @"osaka-jade": @"Osaka Jade · Dark",
        @"material-palenight": @"Palenight · Dark",
        @"raycast-dark": @"Raycast · Dark",
        @"rose-pine": @"Rose Pine · Dark",
        @"shades-of-purple": @"Shades of Purple · Dark",
        @"solarized-dark": @"Solarized · Dark",
        @"synthwave-84": @"Synthwave '84 · Dark",
        @"tokyo-night": @"Tokyonight · Dark",
        @"vercel-dark": @"Vercel · Dark",
        @"vesper": @"Vesper · Dark",
        @"vitesse-dark": @"Blood", // 0.38 persisted its default even without an explicit choice.
        @"vscode-plus-dark": @"VS Code Plus · Dark",
        @"xcode-dark": @"Xcode · Dark",
    };
    return names[identifier] ?: @"Blood";
}

static NSString *string(id value) {
    return [value isKindOfClass:NSString.class] ? value : @"";
}

static NSDictionary *object(id value) {
    return [value isKindOfClass:NSDictionary.class] ? value : @{};
}

static NSArray *array(id value) {
    return [value isKindOfClass:NSArray.class] ? value : @[];
}

static BOOL number(id value) {
    return [value isKindOfClass:NSNumber.class] && CFGetTypeID((__bridge CFTypeRef)value) != CFBooleanGetTypeID();
}

static BOOL enabled(id value) {
    return value == (__bridge id)kCFBooleanTrue;
}

static id invalid(NSError **error) {
    if (error) *error = [NSError errorWithDomain:@"FixLang.LegacyPreferences" code:1 userInfo:nil];
    return nil;
}

// Missing standalone stores use defaults. Unreadable files must not be silently
// replaced with defaults, particularly the guard policy and profile data.
static NSDictionary *readStore(NSString *directory, NSString *name, NSError **error) {
    NSString *file = [directory stringByAppendingPathComponent:[name stringByAppendingString:@".json"]];
    struct stat attributes;
    if (lstat(file.fileSystemRepresentation, &attributes) != 0) {
        return errno == ENOENT ? @{} : invalid(error);
    }
    if (!S_ISREG(attributes.st_mode)) return invalid(error);
    NSData *data = [NSData dataWithContentsOfFile:file options:NSDataReadingMappedIfSafe error:error];
    if (!data) return nil;
    id record = [NSJSONSerialization JSONObjectWithData:data options:0 error:error];
    return [record isKindOfClass:NSDictionary.class] ? record : invalid(error);
}

static NSDictionary *globalSettings(NSDictionary *stores) {
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    NSDictionary *keys = object(stores[@"keyBindings"][@"keyBindings"]);
    if ([keys[@"profileSwitch"] isKindOfClass:NSString.class]) result[@"profileSwitch"] = keys[@"profileSwitch"];
    if ([keys[@"promptGen"] isKindOfClass:NSString.class]) result[@"preset/promptgen/hotkey"] = keys[@"promptGen"];
    result[@"output"] = [stores[@"outputMode"][@"correctionOutputMode"] isEqual:@"popup"] ? @"popup" : @"direct";

    NSDictionary *secrets = object(stores[@"secretGuard"][@"secretGuard"]);
    NSString *mode = string(secrets[@"mode"]);
    if (![@[@"off", @"confirm", @"mask"] containsObject:mode]) mode = @"confirm";
    if (![mode isEqual:@"off"] && enabled(secrets[@"highEntropyRule"])) mode = [mode stringByAppendingString:@"-entropy"];
    result[@"secretMode"] = mode;
    NSDictionary *guards = object(stores[@"selectionGuards"][@"selectionGuards"]);
    NSNumber *limit = guards[@"maxSelectionChars"];
    if (number(limit) && limit.doubleValue >= 0 && limit.doubleValue <= 9007199254740991.0 &&
        limit.doubleValue == limit.longLongValue) {
        result[@"maxSelectionChars"] = @(limit.longLongValue).stringValue;
    }
    if ([guards[@"deniedBundleIds"] isKindOfClass:NSArray.class]) {
        NSMutableOrderedSet *blocked = [NSMutableOrderedSet orderedSet];
        for (id value in guards[@"deniedBundleIds"]) {
            NSString *bundle = [string(value).lowercaseString stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (!bundle.length || [bundle rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound) continue;
            [blocked addObject:bundle];
        }
        if (blocked.count || ![guards[@"deniedBundleIds"] count]) {
            result[@"deniedBundleIds"] = [blocked.array componentsJoinedByString:@"\n"];
        }
    }
    for (NSString *key in @[@"fontSize", @"fontFamily", @"customFontSize", @"customFontFamily"]) {
        id value = stores[@"appearance"][key];
        if ([value isKindOfClass:NSString.class]) result[[@"appearance/" stringByAppendingString:key]] = value;
    }
    // Blood keys the daily cap by the local civil date expressed as a day number.
    // Parse the date at UTC midnight to avoid introducing another timezone offset.
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    formatter.dateFormat = @"yyyy-MM-dd";
    NSDictionary *days = object(stores[@"autocompleteUsage"][@"days"]);
    for (NSString *date in days) {
        NSDate *midnight = [formatter dateFromString:date];
        if (!midnight || ![[formatter stringFromDate:midnight] isEqual:date]) continue;
        NSNumber *cost = object(days[date])[@"estimatedCostUsd"];
        if (number(cost) && cost.doubleValue >= 0) {
            NSNumber *day = @((long long)(midnight.timeIntervalSince1970 / 86400));
            result[[@"autocomplete/" stringByAppendingString:day.stringValue]] = cost.stringValue;
        }
    }
    return result;
}

static NSArray *providers(void) {
    return @[@"openai", @"openrouter", @"anthropic", @"bedrock", @"ollama", @"lmstudio"];
}

static NSString *modelRef(id value, NSDictionary *refs, NSString *legacyProvider) {
    NSString *name = string(value);
    if (!name.length || [name containsString:@"::"]) return name;
    if (!legacyProvider && refs[name]) return refs[name];
    return [NSString stringWithFormat:@"%@::%@", legacyProvider ?: @"openrouter", name];
}

// Keep a catalog per provider. Never resolve an explicit ref through a different
// provider even if two connected accounts have a model with the same raw id.
static NSDictionary *convertModels(NSDictionary *settings, NSString *legacyProvider, NSMutableDictionary *result) {
    NSMutableDictionary *catalogs = [NSMutableDictionary dictionary];
    NSMutableDictionary *refs = [NSMutableDictionary dictionary];
    NSString *first, *newest;
    long long newestTime = -1;
    for (id item in array(settings[@"models"])) {
        NSDictionary *model = object(item);
        NSString *raw = string(model[@"id"]);
        NSString *provider = string(model[@"provider"]);
        if (!model[@"provider"]) provider = model[@"local"] ? @"ollama" : (legacyProvider ?: @"openrouter");
        if (!raw.length || ![providers() containsObject:provider]) continue;
        if (!catalogs[provider]) catalogs[provider] = [NSMutableArray array];
        NSDictionary *pricing = object(model[@"pricing"]);
        NSString *name = string(model[@"name"]);
        long long created = number(model[@"created"]) ? MAX(0, [model[@"created"] longLongValue]) : 0;
        [catalogs[provider] addObject:@{
            @"id":raw, @"provider":provider, @"name":name.length ? name : raw, @"created":@(created),
            @"prompt_price":string(pricing[@"prompt"]), @"completion_price":string(pricing[@"completion"])
        }];
        NSString *ref = [NSString stringWithFormat:@"%@::%@", provider, raw];
        if (!first) first = ref;
        NSString *lower = raw.lowercaseString;
        NSString *normalized = [lower stringByReplacingOccurrencesOfString:@"[^a-z0-9]" withString:@""
            options:NSRegularExpressionSearch range:NSMakeRange(0,lower.length)];
        if ([normalized containsString:@"gpt"] && [normalized containsString:@"mini"] && created > newestTime) {
            newestTime = created;
            newest = ref;
        }
    }
    for (NSString *provider in providers()) {
        if (!catalogs[provider]) continue;
        for (NSDictionary *model in catalogs[provider]) {
            NSString *raw = model[@"id"];
            if (!refs[raw]) refs[raw] = [NSString stringWithFormat:@"%@::%@", provider, raw];
        }
        NSData *json = [NSJSONSerialization dataWithJSONObject:catalogs[provider] options:NSJSONWritingSortedKeys error:nil];
        result[[@"models/" stringByAppendingString:provider]] = [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
    }
    NSString *chosen = modelRef(settings[@"selectedModel"], refs, legacyProvider);
    result[@"model"] = chosen.length ? chosen : (newest ?: first ?: @"");
    result[@"project/openai"] = string(settings[@"openaiProjectId"]);
    NSDictionary *endpoints = object(settings[@"providerEndpoints"]);
    for (NSString *provider in @[@"ollama", @"lmstudio", @"bedrock"]) {
        NSDictionary *endpoint = object(endpoints[provider]);
        NSString *host = string(endpoint[@"host"]);
        if (host.length) result[[@"host/" stringByAppendingString:provider]] = host;
        NSNumber *port = endpoint[@"port"];
        if (number(port) && port.integerValue > 0 && port.integerValue <= 65535) {
            result[[@"port/" stringByAppendingString:provider]] = @(port.integerValue).stringValue;
        }
    }
    return refs;
}

static NSString *effort(id value) {
    if ([value isEqual:@"minimal"]) return @"low";
    if ([value isEqual:@"xhigh"]) return @"high";
    return [@[@"none",@"low",@"medium",@"high"] containsObject:string(value)] ? value : @"";
}

static BOOL convertPresets(NSDictionary *correct, NSDictionary *refs, NSString *legacyProvider, NSMutableDictionary *result) {
    NSArray *builtins = @[@"correction",@"summarize",@"prompt-optimization",@"translate",@"business-writing",
                          @"structured-text",@"ask",@"caveman"];
    NSMutableDictionary *presetIDs = [NSMutableDictionary dictionary];
    for (NSString *identifier in builtins) presetIDs[identifier] = identifier;
    NSUInteger next = 1;
    for (NSString *bucket in @[@"presets",@"combos"]) {
        BOOL combo = [bucket isEqual:@"combos"];
        NSMutableArray *custom = [NSMutableArray array];
        NSMutableSet *seen = [NSMutableSet set];
        if (correct[bucket] && ![correct[bucket] isKindOfClass:NSArray.class]) return NO;
        for (id item in array(correct[bucket])) {
            NSDictionary *row = object(item);
            NSString *oldID = string(row[@"id"]);
            if (!oldID.length || [seen containsObject:oldID]) return NO;
            [seen addObject:oldID];
            NSString *identifier = oldID;
            if (!(combo ? [oldID isEqual:@"perfect-prompt"] : [builtins containsObject:oldID])) {
                // Blood profile transfer accepts only its own numeric custom ids.
                identifier = [NSString stringWithFormat:@"%@-%lu", bucket, (unsigned long)next++];
                [custom addObject:identifier];
                if (!combo) presetIDs[oldID] = identifier;
            }
            NSString *prefix = [NSString stringWithFormat:@"preset/%@/", identifier];
            NSString *name = string(row[@"name"]);
            result[[prefix stringByAppendingString:@"name"]] = name.length ? name : identifier;
            if ([row[@"hotkey"] isKindOfClass:NSString.class]) result[[prefix stringByAppendingString:@"hotkey"]] = row[@"hotkey"];
            NSString *output = string(row[@"outputMode"]);
            if ([@[@"paste", @"popup", @"inherit"] containsObject:output]) {
                result[[prefix stringByAppendingString:@"output"]] = [output isEqual:@"inherit"] ? @"" : output;
            }
            if (enabled(row[@"markdownOutput"]) || row[@"markdownOutput"] == (__bridge id)kCFBooleanFalse) {
                result[[prefix stringByAppendingString:@"markdownOutput"]] = enabled(row[@"markdownOutput"]) ? @"1" : @"0";
            }
            if (!combo) {
                result[[prefix stringByAppendingString:@"model"]] = modelRef(row[@"model"], refs, legacyProvider);
                if (row[@"reasoning"]) result[[prefix stringByAppendingString:@"reasoning"]] = effort(row[@"reasoning"]);
                NSString *prompt = string(row[@"systemPrompt"]);
                if (prompt.length) result[[prefix stringByAppendingString:@"prompt"]] = prompt;
                NSString *intensity = string(object(row[@"extraOptions"])[@"cavemanMode"]);
                if ([identifier isEqual:@"caveman"] && [@[@"lite",@"full",@"ultra"] containsObject:intensity]) {
                    result[[prefix stringByAppendingString:@"intensity"]] = intensity;
                }
                if ([identifier isEqual:@"ask"] || (![builtins containsObject:identifier] && enabled(row[@"requiresInput"]))) {
                    result[[prefix stringByAppendingString:@"requiresInput"]] = @"1";
                }
                continue;
            }
            if (![row[@"steps"] isKindOfClass:NSArray.class]) return NO;
            NSMutableArray *steps = [NSMutableArray array];
            for (id value in array(row[@"steps"])) {
                NSDictionary *step = object(value);
                NSString *question = string(step[@"inlineInput"]);
                if (question.length) result[[prefix stringByAppendingFormat:@"question/%lu", (unsigned long)steps.count]] = question;
                // A deleted preset keeps the combo invalid instead of shortening it.
                [steps addObject:presetIDs[string(step[@"presetId"])] ?: @"missing"];
            }
            result[[prefix stringByAppendingString:@"steps"]] = [steps componentsJoinedByString:@"\n"];
        }
        result[bucket] = [custom componentsJoinedByString:@"\n"];
    }
    result[@"nextPresetId"] = @(next).stringValue;
    result[@"selectedPresetId"] = presetIDs[string(correct[@"selectedPresetId"])] ?: @"correction";
    return YES;
}

NSDictionary *FLConvertPreferences(NSString *legacyDirectory, NSError **error) {
    NSDictionary *config = FLReadLegacyConfig(legacyDirectory, error);
    if (!config) return nil;
    if (![config isKindOfClass:NSDictionary.class]) return invalid(error);
    NSMutableDictionary *stores = [NSMutableDictionary dictionary];
    for (NSString *name in @[@"locale", @"theme", @"appearance", @"keyBindings", @"outputMode",
                             @"secretGuard", @"selectionGuards", @"autocompleteUsage"]) {
        NSDictionary *store = readStore(legacyDirectory, name, error);
        if (!store) return nil;
        stores[name] = store;
    }
    NSString *language = string(stores[@"locale"][@"locale"]);
    if (![@[@"en", @"ja"] containsObject:language]) language = [NSLocale.preferredLanguages.firstObject hasPrefix:@"ja"] ? @"ja" : @"en";
    NSDictionary *defaults = globalSettings(stores);
    NSMutableDictionary *names = [NSMutableDictionary dictionary];
    NSMutableDictionary *settings = [NSMutableDictionary dictionary];
    NSMutableArray *order = [NSMutableArray array];
    if (config[@"profiles"] && ![config[@"profiles"] isKindOfClass:NSArray.class]) return invalid(error);
    NSArray *profiles = array(config[@"profiles"]);
    if (!profiles.count) profiles = @[@{@"id":@"default", @"name":@"Default", @"settings":config}];
    for (id item in profiles) {
        NSDictionary *profile = object(item);
        NSString *identifier = string(profile[@"id"]);
        NSCharacterSet *invalidID = [NSCharacterSet characterSetWithCharactersInString:
            @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"].invertedSet;
        if (!identifier.length || [identifier rangeOfCharacterFromSet:invalidID].location != NSNotFound ||
            names[identifier] || ![profile[@"settings"] isKindOfClass:NSDictionary.class]) return invalid(error);
        [order addObject:identifier];
        NSString *name = string(profile[@"name"]);
        if (!name.length) name = identifier;
        NSString *unique = name;
        for (NSUInteger suffix = 2; [names.allValues containsObject:unique]; suffix++) {
            unique = [name stringByAppendingFormat:@" (%lu)", (unsigned long)suffix];
        }
        names[identifier] = unique;
        NSDictionary *source = profile[@"settings"];
        for (NSString *key in @[@"settingsCorrect", @"providerEndpoints", @"settingsAutocomplete"]) {
            if (source[key] && ![source[key] isKindOfClass:NSDictionary.class]) return invalid(error);
        }
        if (source[@"models"] && ![source[@"models"] isKindOfClass:NSArray.class]) return invalid(error);
        NSMutableDictionary *converted = defaults.mutableCopy;
        NSString *legacyProvider = [providers() containsObject:string(profile[@"provider"])] ? profile[@"provider"] : nil;
        NSDictionary *refs = convertModels(source, legacyProvider, converted);
        NSString *reasoning = effort(source[@"defaultReasoningEffort"]);
        converted[@"effort"] = reasoning.length ? reasoning : @"none";
        NSDictionary *autoSettings = object(source[@"settingsAutocomplete"]);
        converted[@"autocomplete"] = enabled(autoSettings[@"enabled"]) ? @"1" : @"0";
        converted[@"autocompleteModel"] = modelRef(autoSettings[@"model"], refs, legacyProvider);
        NSNumber *cap = autoSettings[@"dailyCostCapUsd"];
        if (number(cap)) converted[@"autocompleteCap"] = @(MAX(0.0, MIN(100.0, cap.doubleValue))).stringValue;
        if (!convertPresets(object(source[@"settingsCorrect"]), refs, legacyProvider, converted)) return invalid(error);
        for (NSString *key in converted) settings[[NSString stringWithFormat:@"%@/%@", identifier, key]] = converted[key];
    }
    for (NSString *key in defaults) {
        if ([key hasPrefix:@"appearance/"]) settings[[key stringByReplacingOccurrencesOfString:@"/" withString:@"."]]=defaults[key];
    }
    settings[@"profileOrder"] = [order componentsJoinedByString:@"\n"];
    NSString *active = string(config[@"currentProfileId"]);
    return @{@"active":names[active] ? active : order.firstObject, @"names":names, @"settings":settings,
             @"language":language, @"theme":themeName(string(stores[@"theme"][@"themeId"]))};
}
