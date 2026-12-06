# Adblock-dylib
Dylib adblock for iOS

Experimental in-process iOS ad-request filter, v0.2 experimental. ARM64, iOS 15+, Foundation, no external dependencies.

## Plan
1. Small reviewed host denylist, DNS label-boundary matching, allow rules override deny rules.
2. Register a custom NSURLProtocol and prepend it to new default/ephemeral session configurations, preserving existing protocol classes. Return a normal URL-loading error, never fake successful ads or rewards. Defer SDK-specific hooks until actual SDK versions and callbacks can be tested.
3. Portable C regression tests with sanitizers and optimized build. macOS Foundation configuration and protocol callback tests without live ad servers. Build iPhoneOS dylib and inspect architecture, platform and dependencies.
4. Validate on a real device with an authorized test app before claiming SDK/game compatibility. Compare ad requests, transitions, offline behavior, optional rewards and crashes with filtering off/on.

## Configuration (host app Info.plist, read once)
- `ABEnabled` (Boolean, default true)
- `ABLog` (Boolean, default false; matching host names and three diagnostic snapshots)
- `ABObserveOnly` (Boolean, default false; count matches without blocking)
- `ABAllowHosts` (array of ASCII domain strings; overrides deny rules)
- `ABBlockHosts` (array of additional ASCII domain strings)

Rules match subdomains; invalid entries are ignored. Restart the app after changes.

## Limitations
NSURLProtocol is not universal: background sessions, existing sessions, WebKit, raw sockets and some native SDK transports may bypass it. Apps may mishandle network errors. No SDK/UI hooks, premium unlock or fake impressions/rewards. This is an experimental filter, not a game compatibility guarantee.

## Build
Add this repository in Codemagic, choose YAML workflow `adblock-ios`, and start build. Output: `build/AdBlock.dylib`, checksum and inspection report. The raw dylib is not an IPA and must be signed as part of the host app's normal signing process.

## References
- https://developer.apple.com/documentation/foundation/urlprotocol
- https://developer.apple.com/documentation/foundation/urlsessionconfiguration/protocolclasses
- https://developers.google.com/admob/ios/interstitial
- https://docs.unity.com/en-us/ads-ios/4.21.0/sdk-integration/interstitial-ads
- https://docs.codemagic.io/yaml/yaml/
- https://developer.apple.com/xcode/system-requirements
- https://github.com/AdguardTeam/AdGuardSDNSFilter (reference, no wholesale filter import)

## Build quality gate
Every feature must pass the complete Codemagic workflow at its exact commit before merge. See AGENTS.md. Enable a Codemagic webhook and configure the actual Codemagic status check as required in GitHub branch protection after its first successful report. The workflow runs on main pushes and PRs targeting main. The validator reads the thin Mach-O header and load commands directly (Apple mach-o/loader.h and mach/machine.h); otool/vtool are diagnostic only, not text-format assertions. Local synthetic fixtures do not replace an Apple SDK build. Failed checks must be fixed, not skipped.

## v0.2 diagnostic workflow

Two public NSURLSession creation methods recheck a copy of the configuration before a new foreground session is constructed, preserving caller-owned configurations and excluding background sessions. Startup logs always show whether the dylib loaded and which method exchanges succeeded. With ABLog enabled, snapshots after approximately 3, 15 and 45 seconds show protocol eligibility checks (not unique network requests), matching checks, rejected loads and repaired configurations, plus detected public SDK class names. SDK presence is not evidence of active use; a missing class does not rule out an SDK. No SDK methods are invoked, and no rewards or callback results are fabricated.

Connect the iPhone to a Mac, select the device in Console and filter for AdBlock. Cold launch the test app, reproduce one unwanted ad, and capture startup and snapshot messages. No startup log means load or log capture remains unverified; checks=0 can mean traffic bypasses the protocol; checks>0 with matches=0 can mean unmatched hosts; blocked>0 with ads still showing may indicate cache or another transport/provider. Compare with trusted DNS filtering separately. To collect match diagnostics without blocking, set ABLog=true and ABObserveOnly=true in the test host's Info.plist before signing. Do not treat counters as complete network telemetry. WebKit, existing sessions and other networking stacks remain outside coverage.

Added narrow rules ads.api.vungle.com and ads.inmobi.com, cross-referenced with https://github.com/x-o-r-r-o/Pi-Hole-Block-Lists/blob/master/mobile-ads.txt and https://github.com/What-Zit-Tooya/Ad-Block/blob/main/Main-Blocklist/Ad-Block-HOSTS.txt . These lists are evidence of known ad hosts, not proof of current traffic in a particular game. Public API references: https://developer.apple.com/documentation/foundation/urlsession ; https://developers.google.com/admob/ios/quick-start ; https://support.applovin.com/en/max/ios/ad-formats/interstitial-ads ; https://docs.unity.com/en-us/grow/ads/ios-sdk/interstitial-ads ; https://docs.unity.com/en-us/grow/levelplay/sdk/ios/interstitial-integration .
