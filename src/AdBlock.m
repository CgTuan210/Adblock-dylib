#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "rules.h"

static BOOL ABEnabled = YES;
static BOOL ABLog = NO;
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
    return ABShouldBlock(request.URL);
}
+ (BOOL)canInitWithTask:(NSURLSessionTask *)task {
    return [self canInitWithRequest:task.currentRequest ?: task.originalRequest];
}
+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request {
    return request;
}
- (void)startLoading {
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
        ABAllowHosts = ABReadRules(info[@"ABAllowHosts"]);
        ABBlockHosts = ABReadRules(info[@"ABBlockHosts"]);
        if (!ABEnabled) return;
        BOOL registered = [NSURLProtocol registerClass:[ABV01AdURLProtocol class]];
        Class cls = [NSURLSessionConfiguration class];
        BOOL defaultOK = ABSwap(cls, @selector(defaultSessionConfiguration), @selector(abv01_defaultSessionConfiguration));
        BOOL ephemeralOK = ABSwap(cls, @selector(ephemeralSessionConfiguration), @selector(abv01_ephemeralSessionConfiguration));
        if (ABLog) NSLog(@"[AdBlock] protocol=%d default=%d ephemeral=%d", registered, defaultOK, ephemeralOK);
    }
}
