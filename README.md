# Adblock-dylib
Dylib adblock for iOS

Experimental in-process iOS ad-request filter, v0.1. ARM64, iOS 15+, Foundation, no external dependencies.

## Plan
1. Small reviewed host denylist, DNS label-boundary matching, allow rules override deny rules.
2. Register a custom NSURLProtocol and prepend it to new default/ephemeral session configurations, preserving existing protocol classes. Return a normal URL-loading error, never fake successful ads or rewards. Defer SDK-specific hooks until actual SDK versions and callbacks can be tested.
3. Portable C regression tests with sanitizers and optimized build. macOS Foundation configuration and protocol callback tests without live ad servers. Build iPhoneOS dylib and inspect architecture, platform and dependencies.
4. Validate on a real device with an authorized test app before claiming SDK/game compatibility. Compare ad requests, transitions, offline behavior, optional rewards and crashes with filtering off/on.

## Configuration (host app Info.plist, read once)
- `ABEnabled` (Boolean, default true)
- `ABLog` (Boolean, default false; host names only)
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
