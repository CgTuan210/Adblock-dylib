# Engineering gates

- Keep feature work on a separate branch. Review the diff and add a regression test for every bug fix and observable behavior change.
- Read the exact target SDK and CI logs before changing any version-sensitive API or tool argument. Do not guess.
- Run bash syntax checks, portable C tests with ASan/UBSan and -O2, and the Mach-O contract unit tests.
- On macOS run Foundation integration tests, then a clean ARM64 iPhoneOS build via scripts/build.sh using the configured Xcode. Verify artifact metadata and SHA-256. Linux tests alone do not prove the iOS build succeeds.
- Open a pull request and require a green Codemagic run for its exact head commit before merging into main. If the CI webhook or required check is not configured, stop and report that limitation rather than declaring success.
- Do not bypass failed checks, disable assertions, remove -Werror, or silently change the deployment target to get a green build.
- Preserve network failure semantics; never fabricate ad success, rewards or premium access.
- Do not claim device/game compatibility without actual device testing. Report commit, toolchain, test outcomes and unresolved failures.
- A build failure must have a regression test where feasible and a successful rerun on the same target before being called resolved.
