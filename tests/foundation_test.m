#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#import <dispatch/dispatch.h>
#import "../src/AdBlock.m"

@interface ABTestClient : NSObject <NSURLProtocolClient>
@property(nonatomic) NSUInteger failures;
@property(nonatomic, strong) NSError *error;
@end
@implementation ABTestClient
- (void)URLProtocol:(NSURLProtocol *)p wasRedirectedToRequest:(NSURLRequest *)r redirectResponse:(NSURLResponse *)s { (void)p; (void)r; (void)s; abort(); }
- (void)URLProtocol:(NSURLProtocol *)p cachedResponseIsValid:(NSCachedURLResponse *)r { (void)p; (void)r; abort(); }
- (void)URLProtocol:(NSURLProtocol *)p didReceiveResponse:(NSURLResponse *)r cacheStoragePolicy:(NSURLCacheStoragePolicy)s { (void)p; (void)r; (void)s; abort(); }
- (void)URLProtocol:(NSURLProtocol *)p didLoadData:(NSData *)d { (void)p; (void)d; abort(); }
- (void)URLProtocolDidFinishLoading:(NSURLProtocol *)p { (void)p; abort(); }
- (void)URLProtocol:(NSURLProtocol *)p didFailWithError:(NSError *)e { (void)p; self.failures++; self.error = e; }
- (void)URLProtocol:(NSURLProtocol *)p didReceiveAuthenticationChallenge:(NSURLAuthenticationChallenge *)c { (void)p; (void)c; abort(); }
- (void)URLProtocol:(NSURLProtocol *)p didCancelAuthenticationChallenge:(NSURLAuthenticationChallenge *)c { (void)p; (void)c; abort(); }
@end

static NSURLRequest *request(NSString *url) {
    return [NSURLRequest requestWithURL:[NSURL URLWithString:url]];
}
int main(void) {
    @autoreleasepool {
        Class cls = NSClassFromString(@"ABV01AdURLProtocol");
        assert(cls != Nil);
        assert(NSURLSessionConfiguration.defaultSessionConfiguration.protocolClasses.firstObject == cls);
        assert(NSURLSessionConfiguration.ephemeralSessionConfiguration.protocolClasses.firstObject == cls);
        NSURLSessionConfiguration *background = [NSURLSessionConfiguration backgroundSessionConfigurationWithIdentifier:@"org.adblock.test"];
        NSArray *backgroundClasses = [background.protocolClasses copy];
        assert(ABConfigure(background) == background);
        assert(backgroundClasses == background.protocolClasses || [backgroundClasses isEqual:background.protocolClasses]);
        NSURLRequest *blocked = request(@"https://pagead2.googlesyndication.com/test");
        assert([cls canInitWithRequest:blocked]);
        assert(![cls canInitWithRequest:request(@"https://example.com/doubleclick.net")]);
        assert(![cls canInitWithRequest:request(@"https://doubleclick.net.example.com/")]);
        assert(![cls canInitWithRequest:request(@"ftp://doubleclick.net/")]);
        assert([[cls canonicalRequestForRequest:blocked] isEqual:blocked]);
        ABTestClient *client = [ABTestClient new];
        NSURLProtocol *protocol = [[cls alloc] initWithRequest:blocked cachedResponse:nil client:client];
        unsigned long long beforeBlocked = atomic_load(&ABBlocked);
        [protocol startLoading];
        [protocol stopLoading];
        assert(client.failures == 1);
        assert(atomic_load(&ABBlocked) == beforeBlocked + 1);
        assert([client.error.domain isEqualToString:NSURLErrorDomain]);
        assert(client.error.code == NSURLErrorResourceUnavailable);
        // Test configuration precedence and malformed values without modifying production settings.
        assert(ABReadRules(@[@"example.com", @123, @"bad..example.com"]).count == 1);
        assert(ABReadRules(@"example.com").count == 0);
        ABBlockHosts = ABReadRules(@[@"example.com", @"ab-test.invalid"]);
        ABAllowHosts = ABReadRules(@[@"api.example.com", @"doubleclick.net"]);
        assert(ABShouldBlock([NSURL URLWithString:@"https://ads.example.com/"]));
        assert(!ABShouldBlock([NSURL URLWithString:@"https://api.example.com/"]));
        assert(!ABShouldBlock([NSURL URLWithString:@"https://doubleclick.net/"]));
        ABEnabled = NO;
        assert(!ABShouldBlock([NSURL URLWithString:@"https://ab-test.invalid/"]));
        ABEnabled = YES;
        ABObserveOnly = YES;
        unsigned long long checksBefore = atomic_load(&ABChecks);
        unsigned long long matchesBefore = atomic_load(&ABMatches);
        assert(![cls canInitWithRequest:request(@"https://ab-test.invalid/")]);
        assert(atomic_load(&ABChecks) == checksBefore + 1);
        assert(atomic_load(&ABMatches) == matchesBefore + 1);
        ABObserveOnly = NO;

        NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        config.protocolClasses = @[[NSURLProtocol class]];
        ABConfigure(config);
        assert(config.protocolClasses.firstObject == cls);
        assert([config.protocolClasses containsObject:[NSURLProtocol class]]);
        ABConfigure(config);
        assert(config.protocolClasses.count == 2);

        NSURLSessionConfiguration *overwritten = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        overwritten.protocolClasses = @[];
        unsigned long long repairsBefore = atomic_load(&ABSessionRepairs);
        NSURLSessionConfiguration *repaired = ABSessionConfig(overwritten);
        assert(repaired != overwritten);
        assert(overwritten.protocolClasses.count == 0);
        assert(repaired.protocolClasses.firstObject == cls);
        assert(ABSessionConfig(repaired) == repaired);
        assert(atomic_load(&ABSessionRepairs) == repairsBefore + 1);
        assert(ABSessionConfig(background) == background);
        NSURLSession *delegateSession = [NSURLSession sessionWithConfiguration:overwritten delegate:nil delegateQueue:nil];
        assert(delegateSession.configuration.protocolClasses.firstObject == cls);
        assert(overwritten.protocolClasses.count == 0);
        [delegateSession finishTasksAndInvalidate];

        // Reserved .invalid name; no live ad server or valid remote endpoint is used.
        NSURLSessionConfiguration *sessionConfig = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        sessionConfig.timeoutIntervalForRequest = 3;
        sessionConfig.protocolClasses = @[];
        NSURLSession *session = [NSURLSession sessionWithConfiguration:sessionConfig];
        assert(sessionConfig.protocolClasses.count == 0);
        assert(session.configuration.protocolClasses.firstObject == cls);
        dispatch_semaphore_t completed = dispatch_semaphore_create(0);
        __block NSError *sessionError = nil;
        NSURLSessionDataTask *task = [session dataTaskWithURL:[NSURL URLWithString:@"https://ab-test.invalid/"]
            completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
                (void)data; (void)response;
                sessionError = error;
                dispatch_semaphore_signal(completed);
            }];
        [task resume];
        assert(dispatch_semaphore_wait(completed, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0);
        assert([sessionError.domain isEqualToString:NSURLErrorDomain]);
        assert(sessionError.code == NSURLErrorResourceUnavailable);
        [session finishTasksAndInvalidate];
        puts("Foundation configuration, callback and URLSession tests passed");
    }
    return 0;
}
