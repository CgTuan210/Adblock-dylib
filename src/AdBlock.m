#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "rules.h"
#import <dispatch/dispatch.h>
#include <stdatomic.h>
#include <stdint.h>

static BOOL ABEnabled = YES;
static BOOL ABLog = NO;
static BOOL ABObserveOnly = NO;
static _Atomic unsigned long long ABChecks;
static _Atomic unsigned long long ABMatches;
static _Atomic unsigned long long ABBlocked;
static _Atomic unsigned long long ABSessionRepairs;

static void ABDiagnosticSnapshot(void) {
    NSLog(@"[AdBlock] v0.2 checks=%llu matches=%llu blocked=%llu sessionRepairs=%llu",
          atomic_load_explicit(&ABChecks, memory_order_relaxed),
          atomic_load_explicit(&ABMatches, memory_order_relaxed),
          atomic_load_explicit(&ABBlocked, memory_order_relaxed),
          atomic_load_explicit(&ABSessionRepairs, memory_order_relaxed));
    // Only public, documented SDK class names. Presence does not prove active use.
    const char *const names[] = {"GADMobileAds", "GADInterstitialAd", "MAInterstitialAd",
        "UnityAds", "UADSInterstitialAd", "LPMInterstitialAd"};
    for (size_t i = 0; i < sizeof names / sizeof names[0]; ++i) {
        if (objc_lookUpClass(names[i])) NSLog(@"[AdBlock] SDK class present: %s", names[i]);
    }
}
static NSArray<NSString *> *ABAllowHosts;
static NSArray<NSString *> *ABBlockHosts;

static NSArray<NSString *> *ABReadRules(id value) {
    if (![value isKindOfClass:[NSArray class]]) return @[];
    NSMutableArray<NSString *> *result = [NSMutableArray array];
    for (id entry in (NSArray *)value) {
        if (result.count >= 256) break;
        if (![entry isKindOfClass:[NSString class]]) continue;
        NSString *s = entry;
        const char *raw = s.UTF8String;
        if (raw && strlen(raw) == [s lengthOfBytesUsingEncoding:NSUTF8StringEncoding] && ab_domain_length(raw))
            [result addObject:[s copy]];
    }
    return [result copy];
}

static BOOL ABReadBool(id value, BOOL fallback) {
    return [value isKindOfClass:[NSNumber class]] ? [value boolValue] : fallback;
}

static BOOL ABShouldBlock(NSURL *url) {
    if (!ABEnabled || !url) return NO;
    NSString *scheme = url.scheme.lowercaseString;
    if (![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"]) return NO;
    NSString *host = url.host;
    const char *raw = host.UTF8String;
    if (!raw || strlen(raw) != [host lengthOfBytesUsingEncoding:NSUTF8StringEncoding]) return NO;
    size_t hostLength = ab_domain_length(raw);
    if (!hostLength) return NO;
    for (NSString *rule in ABAllowHosts)
        if (ab_matches_validated(raw, hostLength, rule.UTF8String)) return NO;
    for (NSString *rule in ABBlockHosts)
        if (ab_matches_validated(raw, hostLength, rule.UTF8String)) return YES;
    return ab_default_block_validated(raw, hostLength);
}

@interface ABV01AdURLProtocol : NSURLProtocol
@end
@implementation ABV01AdURLProtocol
+ (BOOL)canInitWithRequest:(NSURLRequest *)request {
    atomic_fetch_add_explicit(&ABChecks, 1, memory_order_relaxed);
    BOOL match = ABShouldBlock(request.URL);
    if (match) {
        atomic_fetch_add_explicit(&ABMatches, 1, memory_order_relaxed);
        if (ABLog && ABObserveOnly) NSLog(@"[AdBlock] would block host=%@", request.URL.host);
    }
    return match && !ABObserveOnly;
}
+ (BOOL)canInitWithTask:(NSURLSessionTask *)task {
    return [self canInitWithRequest:task.currentRequest ?: task.originalRequest];
}
+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request {
    return request;
}
- (void)startLoading {
    atomic_fetch_add_explicit(&ABBlocked, 1, memory_order_relaxed);
    if (ABLog) NSLog(@"[AdBlock] blocked host=%@", self.request.URL.host);
    NSError *error = [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorResourceUnavailable userInfo:nil];
    [self.client URLProtocol:self didFailWithError:error];
}
- (void)stopLoading {}
@end

static NSURLSessionConfiguration *ABConfigure(NSURLSessionConfiguration *config) {
    if (!config || !ABEnabled || config.identifier != nil) return config;
    Class filter = [ABV01AdURLProtocol class];
    NSArray *existing = config.protocolClasses ?: @[];
    if (existing.firstObject == filter) return config;
    NSMutableArray *classes = [existing mutableCopy];
    [classes removeObject:filter];
    [classes insertObject:filter atIndex:0];
    config.protocolClasses = classes;
    return config;
}

@interface NSURLSessionConfiguration (ABV01Filter)
+ (NSURLSessionConfiguration *)abv01_defaultSessionConfiguration;
+ (NSURLSessionConfiguration *)abv01_ephemeralSessionConfiguration;
@end

@implementation NSURLSessionConfiguration (ABV01Filter)
+ (NSURLSessionConfiguration *)abv01_defaultSessionConfiguration {
    return ABConfigure([self abv01_defaultSessionConfiguration]);
}
+ (NSURLSessionConfiguration *)abv01_ephemeralSessionConfiguration {
    return ABConfigure([self abv01_ephemeralSessionConfiguration]);
}
@end

// Preserve the caller's configuration object. Background sessions are not supported.
static NSURLSessionConfiguration *ABSessionConfig(NSURLSessionConfiguration *config) {
    if (!ABEnabled || !config || config.identifier != nil) return config;
    if (config.protocolClasses.firstObject == [ABV01AdURLProtocol class]) return config;
    NSURLSessionConfiguration *copy = [config copy];
    ABConfigure(copy);
    atomic_fetch_add_explicit(&ABSessionRepairs, 1, memory_order_relaxed);
    return copy;
}

@interface NSURLSession (ABV02Filter)
+ (NSURLSession *)abv02_sessionWithConfiguration:(NSURLSessionConfiguration *)configuration;
+ (NSURLSession *)abv02_sessionWithConfiguration:(NSURLSessionConfiguration *)configuration
    delegate:(id<NSURLSessionDelegate>)delegate delegateQueue:(NSOperationQueue *)queue;
@end
@implementation NSURLSession (ABV02Filter)
+ (NSURLSession *)abv02_sessionWithConfiguration:(NSURLSessionConfiguration *)configuration {
    return [self abv02_sessionWithConfiguration:ABSessionConfig(configuration)];
}
+ (NSURLSession *)abv02_sessionWithConfiguration:(NSURLSessionConfiguration *)configuration
    delegate:(id<NSURLSessionDelegate>)delegate delegateQueue:(NSOperationQueue *)queue {
    return [self abv02_sessionWithConfiguration:ABSessionConfig(configuration) delegate:delegate delegateQueue:queue];
}
@end

static BOOL ABSwap(Class cls, SEL original, SEL replacement) {
    Method a = class_getClassMethod(cls, original);
    Method b = class_getClassMethod(cls, replacement);
    if (!a || !b || strcmp(method_getTypeEncoding(a), method_getTypeEncoding(b)) != 0) return NO;
    Class meta = object_getClass(cls);
    if (class_addMethod(meta, original, method_getImplementation(b), method_getTypeEncoding(b))) {
        class_replaceMethod(meta, replacement, method_getImplementation(a), method_getTypeEncoding(a));
    } else {
        method_exchangeImplementations(a, b);
    }
    return YES;
}

__attribute__((constructor)) static void ABInstall(void) {
    @autoreleasepool {
        NSDictionary *info = NSBundle.mainBundle.infoDictionary ?: @{};
        ABEnabled = ABReadBool(info[@"ABEnabled"], YES);
        ABLog = ABReadBool(info[@"ABLog"], NO);
        ABObserveOnly = ABReadBool(info[@"ABObserveOnly"], NO);
        NSLog(@"[AdBlock] v0.2 loaded enabled=%d observeOnly=%d", ABEnabled, ABObserveOnly);
        ABAllowHosts = ABReadRules(info[@"ABAllowHosts"]);
        ABBlockHosts = ABReadRules(info[@"ABBlockHosts"]);
        if (!ABEnabled) return;
        BOOL registered = [NSURLProtocol registerClass:[ABV01AdURLProtocol class]];
        Class cls = [NSURLSessionConfiguration class];
        BOOL defaultOK = ABSwap(cls, @selector(defaultSessionConfiguration), @selector(abv01_defaultSessionConfiguration));
        BOOL ephemeralOK = ABSwap(cls, @selector(ephemeralSessionConfiguration), @selector(abv01_ephemeralSessionConfiguration));
        Class session = [NSURLSession class];
        BOOL factoryOK = ABSwap(session, @selector(sessionWithConfiguration:), @selector(abv02_sessionWithConfiguration:));
        BOOL delegateOK = ABSwap(session, @selector(sessionWithConfiguration:delegate:delegateQueue:),
                                 @selector(abv02_sessionWithConfiguration:delegate:delegateQueue:));
        NSLog(@"[AdBlock] protocol=%d default=%d ephemeral=%d factory=%d delegateFactory=%d",
              registered, defaultOK, ephemeralOK, factoryOK, delegateOK);
        if (ABLog) {
            dispatch_queue_t queue = dispatch_get_global_queue(QOS_CLASS_UTILITY, 0);
            const int delays[] = {3, 15, 45};
            for (size_t i = 0; i < sizeof delays / sizeof delays[0]; ++i) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)delays[i] * NSEC_PER_SEC), queue, ^{
                    @autoreleasepool { ABDiagnosticSnapshot(); }
                });
            }
        }
    }
}
