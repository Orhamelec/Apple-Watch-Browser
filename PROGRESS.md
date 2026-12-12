# Kite development log

## 2026-12-12

- [x] Check the empty checkout, verify Swift 6.2 on Linux and investigate watchOS API availability. Apple's DocC host was blocked here. Checked WebKit upstream configuration and API source, Apple SDK declarations, Google discovery metadata, MediaWiki and Algolia's API definitions. See README for links and limitations.
- [x] Choose a watch-only SwiftUI app with a bounded HTTPS reader, system actions for Google and interactive sites, and two explicitly selected on-watch search sources. No backend or sign-in.
- [x] Build the transport, extraction, navigation and storage layers. Swift 6.3.3 resolved a Linux 6.2 Observation linker problem. All 17 initial offline tests passed, plus the opt-in live GitHub Trending reader test. Wikipedia and HN API hosts returned 403 at the cloud proxy.
- [x] Implement the watch experience, icon, privacy manifest, package pins and shared Xcode scheme. The scheme and both configurations resolve to the watch target. All 14 source files parse with a watchOS target.
- [x] Review platform availability, improve cancellation and response handling for simultaneous transfers, isolate HTML parsing and cap markup density. Keep the SwiftSoup license available in Settings.
- [x] Exercise core logic, audit privacy and resource limits, and validate project structure. The expanded offline suite passed all 20 checks in debug and release. The live GitHub reader passed in both configurations. Separate live requests to Wikipedia and HN Search both received HTTP 403 at the cloud proxy. The concurrent fixture test passed for both providers and HTML.
- [x] Document Mac setup, distribution considerations and device QA in README.md. The PBX project graph, shared scheme, resource references, property lists, package revisions, license and 1024×1024 RGB icon passed local checks.
- [ ] Recheck live results on a network permitting en.wikipedia.org and hn.algolia.com with `swift test -Xswiftc -DLIVE_TESTS --filter testLiveSearchProviders`.
- [ ] On a Mac, build with the watchOS SDK and test on a simulator and paired device.

The build host was Debian Linux. Xcode, watchOS SDK type checking, signing, simulator UI, ImageIO decoding, URL handling, Handoff, dictation, VoiceOver, haptics and physical battery use still need the Mac and device pass. Start with the Terminal commands under “Transfer and run in Simulator” in README.md.
