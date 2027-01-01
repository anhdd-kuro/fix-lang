#import "FLInlineInference.h"
#import <dlfcn.h>

@protocol FLOnDeviceModel
+ (BOOL)available;
+ (void)complete:(NSString *)instructions input:(NSString *)input reply:(void (^)(NSString *))reply;
+ (void)cancel;
@end

// A separately linked adapter keeps the macOS 15 binary independent of Swift
// and FoundationModels on systems where the framework does not exist.
static Class<FLOnDeviceModel> appleModel(void) {
    static Class model;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        if (@available(macOS 26.0, *)) {
            NSURL *library = [NSBundle.mainBundle.privateFrameworksURL URLByAppendingPathComponent:@"InlineModel.dylib"];
            if (library && dlopen(library.fileSystemRepresentation, RTLD_NOW | RTLD_LOCAL))
                model = NSClassFromString(@"FLAppleCompletion");
        }
    });
    return model;
}

static id readJSON(NSString *text) {
    return [NSJSONSerialization JSONObjectWithData:[text dataUsingEncoding:NSUTF8StringEncoding]
                                           options:0 error:nil];
}

static NSMutableURLRequest *inlineRequest(NSDictionary *spec) {
    NSURL *url = [NSURL URLWithString:spec[@"url"]];
    BOOL ollama = [url.path isEqual:@"/api/chat"];
    BOOL local = [url.scheme isEqual:@"http"] && [url.host isEqual:@"127.0.0.1"] &&
        url.port.integerValue > 0 && url.port.integerValue <= 65535 &&
        (ollama || [url.path isEqual:@"/v1/chat/completions"]);
    BOOL cloud = [url.absoluteString isEqual:@"https://openrouter.ai/api/v1/chat/completions"];
    if ((!local && !cloud) || url.user || url.password || url.query || url.fragment) return nil;
    NSMutableDictionary *body = [readJSON(spec[@"body"]) mutableCopy];
    if (!body) return nil;
    if (ollama) {
        body[@"options"] = @{@"num_predict":@96, @"temperature":@0.1};
        body[@"think"] = @NO;
        body[@"format"] = @{@"type":@"object", @"properties":@{@"suggestion":@{@"type":@"string"}},
                            @"required":@[@"suggestion"]};
    } else {
        body[@"max_tokens"] = @96;
    }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.timeoutInterval = local ? 20 : 6;
    request.HTTPMethod = @"POST";
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    for (NSString *header in spec[@"headers"]) {
        NSRange split = [header rangeOfString:@": "];
        if (split.location == NSNotFound) return nil;
        [request setValue:[header substringFromIndex:NSMaxRange(split)]
       forHTTPHeaderField:[header substringToIndex:split.location]];
    }
    return request;
}

@interface FLInlineInference () <NSURLSessionTaskDelegate>
@end

@implementation FLInlineInference {
    NSURLSession *_session;
    NSURLSessionDataTask *_task;
    BOOL _apple;
}

+ (BOOL)onDeviceAvailable { return [appleModel() available]; }

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
        willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request
        completionHandler:(void (^)(NSURLRequest *))completionHandler {
    completionHandler(nil);
}

- (void)cancel {
    [_task cancel];
    _task = nil;
    if (_apple) [appleModel() cancel];
    _apple = NO;
}

- (BOOL)start:(NSString *)operation payload:(NSString *)value reply:(void (^)(NSString *))reply {
    [self cancel];
    if ([operation isEqual:@"inline-apple"]) {
        NSArray *prompts = readJSON(value);
        if (prompts.count != 2 || ![FLInlineInference onDeviceAvailable]) return NO;
        _apple = YES;
        [appleModel() complete:prompts[0] input:prompts[1] reply:reply];
        return YES;
    }
    NSURLRequest *request = inlineRequest(readJSON(value));
    if (!request) return NO;
    if (!_session) {
        NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        config.URLCache = nil;
        config.URLCredentialStorage = nil;
        config.HTTPCookieStorage = nil;
        config.connectionProxyDictionary = @{};
        config.timeoutIntervalForResource = 20;
        _session = [NSURLSession sessionWithConfiguration:config delegate:self delegateQueue:NSOperationQueue.mainQueue];
    }
    _task = [_session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger code = [(NSHTTPURLResponse *)response statusCode];
        if (error || code != 200 || data.length > 65536) { reply(@""); return; }
        reply([[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"");
    }];
    [_task resume];
    return YES;
}
@end
