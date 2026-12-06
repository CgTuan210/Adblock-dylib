#include "rules.h"
#include <assert.h>
#include <stdio.h>
int main(void) {
    const char *blocked[] = {"doubleclick.net", "GOOGLEADS.G.DOUBLECLICK.NET.", "pagead2.googlesyndication.com", "googleadservices.com", "unityads.unity3d.com", "ads.unity3d.com", "a.applovin.com", "ads.api.vungle.com", "ads.inmobi.com", "x.ads.inmobi.com"};
    const char *allowed[] = {NULL, "", "example.com", "notdoubleclick.net", "doubleclick.net.example.com", ".doubleclick.net", "a..doubleclick.net", "-a.doubleclick.net", "a-.doubleclick.net", "doubleclick.net..", "doubleclick.net:443", "applovin.com", "api.unity3d.com", "127.0.0.1", "a/b.doubleclick.net", "api.vungle.com", "inmobi.com", "ads.inmobi.com.example.org", "notads.api.vungle.com"};
    for (size_t i=0; i<sizeof blocked/sizeof blocked[0]; ++i) assert(ab_default_block(blocked[i]));
    for (size_t i=0; i<sizeof allowed/sizeof allowed[0]; ++i) assert(!ab_default_block(allowed[i]));
    assert(ab_matches("a.Example.com.", "example.COM."));
    assert(!ab_matches("example.com", ""));
    assert(!ab_matches("example.com", NULL));
    assert(!ab_matches("aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.example.com", "example.com"));
    printf("%zu rule cases passed\n", sizeof blocked / sizeof blocked[0] + sizeof allowed / sizeof allowed[0] + 4);
    return 0;
}
