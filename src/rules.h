#ifndef AB_RULES_H
#define AB_RULES_H
#include <stdbool.h>
#include <stddef.h>
#include <string.h>
static inline unsigned char ab_lower(unsigned char c) {
    return c >= 'A' && c <= 'Z' ? (unsigned char)(c + ('a' - 'A')) : c;
}
static inline size_t ab_domain_length(const char *s) {
    if (!s) return 0;
    size_t n = strlen(s);
    if (n && s[n-1] == '.') --n;
    if (!n || n > 253) return 0;
    size_t label = 0;
    for (size_t i = 0; i < n; ++i) {
        unsigned char c = ab_lower((unsigned char)s[i]);
        if (c == '.') {
            if (!label || s[i-1] == '-') return 0;
            label = 0;
        } else {
            if (!((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-')) return 0;
            if ((!label && c == '-') || ++label > 63) return 0;
        }
    }
    return label && s[n-1] != '-' ? n : 0;
}
static inline bool ab_matches(const char *host, const char *rule) {
    size_t h = ab_domain_length(host), r = ab_domain_length(rule);
    if (!h || !r || h < r || (h > r && host[h-r-1] != '.')) return false;
    for (size_t i = 0; i < r; ++i)
        if (ab_lower((unsigned char)host[h-r+i]) != ab_lower((unsigned char)rule[i])) return false;
    return true;
}
static inline bool ab_default_block(const char *host) {
    static const char *const rules[] = {"doubleclick.net", "googlesyndication.com", "googleadservices.com", "unityads.unity3d.com", "ads.unity3d.com", "a.applovin.com"};
    for (size_t i = 0; i < sizeof rules / sizeof rules[0]; ++i)
        if (ab_matches(host, rules[i])) return true;
    return false;
}
#endif
