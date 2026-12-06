#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdio.h>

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
        assert(![background.protocolClasses containsObject:cls]);
        NSURLRequest *blocked = request(@"https://pagead2.googlesyndication.com/test");
        assert([cls canInitWithRequest:blocked]);
        assert(![cls canInitWithRequest:request(@"https://example.com/doubleclick.net")]);
        assert(![cls canInitWithRequest:request(@"https://doubleclick.net.example.com/")]);
        assert(![cls canInitWithRequest:request(@"ftp://doubleclick.net/")]);
        assert([[cls canonicalRequestForRequest:blocked] isEqual:blocked]);
        ABTestClient *client = [ABTestClient new];
        NSURLProtocol *protocol = [[cls alloc] initWithRequest:blocked cachedResponse:nil client:client];
        [protocol startLoading];
        [protocol stopLoading];
        assert(client.failures == 1);
        assert([client.error.domain isEqualToString:NSURLErrorDomain]);
        assert(client.error.code == NSURLErrorResourceUnavailable);
        puts("13 Foundation assertions passed (no live ad requests)");
    }
    return 0;
}
