# Kite

<img src="Watch/Assets.xcassets/AppIcon.appiconset/Kite.png" alt="Mint Kite icon" width="92">

Kite is a standalone **watchOS 10+ HTTPS reader** built with SwiftUI. Type a public address, follow links, search Wikipedia or Hacker News, and keep several pages handy. Reader extracts the text and structure available in the server response. For a full interactive website, use a system link, Share or Handoff.

**Google is the default search choice.** Kite prepares a Google Search URL. Tap **Open link** to ask watchOS for a handler. If nothing opens, use **On iPhone** or **Share link**. Google results are outside Kite. Choose **Wikipedia** or **Hacker News** on the search screen for results rendered directly on the watch.

Kite has no account, developer-operated server, API secret, ad SDK, subscription or in-app purchase. A network connection is required for new content. The paired phone can provide connectivity, but Kite runs without an iOS companion.

## Install with Xcode

### Requirements

- A Mac with **Xcode 26 or newer** and the corresponding watchOS SDK. The app uses Swift 6 and conditionally calls a watchOS 26 system URL action. The minimum deployment target is watchOS 10.
- Internet access to GitHub for Swift Package Manager's first resolution. The only third-party library is SwiftSoup **2.15.0**, pinned in the project and package. Its MIT notice ships with the app. [SwiftSoup](https://github.com/scinfu/SwiftSoup/tree/2.15.0) · [License](Watch/SwiftSoup.txt)
- For hardware, an Apple Watch running watchOS 10 or later, a paired iPhone, an Apple Account and a development team. Select Xcode and device versions compatible with the watch and phone. A paid developer membership is separate from using Kite and is required for App Store distribution.

### Transfer and run in Simulator

1. Transfer the complete project directory to your Mac. If using the ZIP, extract it locally. Keep `Kite.xcodeproj`, `Watch/`, `Sources/`, `Tests/`, `Package.swift` and `Package.resolved` together. Skip any machine-specific `.build` or DerivedData directory.
2. Launch Xcode once to install its components. In **Xcode → Settings → Components**, install the watchOS platform and simulator runtime if needed. Under **Settings → Locations**, select this Xcode for Command Line Tools.
3. Open **Kite.xcodeproj**. Wait for package resolution. If necessary use **File → Packages → Resolve Package Versions**. The root Swift package runs portable tests separately.
4. Select the shared **Kite** scheme and an Apple Watch simulator. If the list is empty, create a compatible watch simulator in **Window → Devices and Simulators → Simulators**. Choose **Product → Run** (⌘R). The first build can take a few minutes.
5. Tap **Search or URL**, enter `github.com/trending`, finish system text entry and select **Open site**. Check the page heading and a repository link. This live site can vary. Try `example.org` for a simpler page.

From a Terminal in the project directory, these commands check package resolution, compile the app for a generic watch simulator and run the portable suite. The generic destination builds only. Select a concrete simulator in Xcode to launch.

```sh
xcodebuild -version
xcrun --sdk watchos --show-sdk-version
xcodebuild -resolvePackageDependencies -project Kite.xcodeproj -scheme Kite
xcodebuild -project Kite.xcodeproj -scheme Kite -showdestinations
xcodebuild -project Kite.xcodeproj -scheme Kite -configuration Debug \
  -destination 'generic/platform=watchOS Simulator' CODE_SIGNING_ALLOWED=NO build
swift test
```

### Install on a paired watch

1. Add your Apple Account under **Xcode → Settings → Accounts**. Connect the paired iPhone to the Mac, unlock it and trust the Mac. Keep the watch nearby and unlocked with Bluetooth and Wi-Fi enabled.
2. Open **Window → Devices and Simulators**. Wait for pairing, symbol preparation and watch discovery. After starting device pairing with Xcode, enable **Settings → Privacy & Security → Developer Mode** on the iPhone and Apple Watch if prompted. Restart and approve on each device.
3. In the project navigator select **Kite → TARGETS → Kite → Signing & Capabilities**. Enable **Automatically manage signing**, select your team for both configurations and replace `org.orhamelec.Kite` with a unique reverse-DNS bundle identifier you control. The Handoff activity type incorporates that identifier automatically.
4. Select the **Kite** scheme and the physical Apple Watch destination. Choose **Product → Run**, allow Xcode to register devices and create profiles if requested, then launch Kite from the watch. For hardware, leave code signing enabled. Free personal provisioning can require periodic reinstallation.
5. If the watch is missing, verify OS support, Developer Mode, trust and pairing in Devices and Simulators. If signing fails, check that the chosen team owns the bundle identifier and covers the watch. [Run on a device](https://developer.apple.com/documentation/xcode/running-your-app-in-simulator-or-on-a-device) · [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)

## Using Kite

- **Home** has the combined address field, a resume button when a page is open, favorites and controls for tabs, favorites, history and settings. The crown scrolls native lists and pages. Large Dynamic Type uses a two-column shortcut grid.
- **Search** uses the system text field. Keyboard, Scribble, dictation and nearby iPhone input depend on watch model, language and settings. Suggestions come from local favorites, searches and history. Typing does not contact a search provider. After entering text, choose the desired action. Change the primary source under **Settings → Search**.
- **Shortcuts** open Google or English Wikipedia search, GitHub Trending in Reader, or system link options for YouTube, Reddit and Google News. Video, sign-in, payments, forms, client-side apps, paywalls, CAPTCHA, PDFs and exact website layouts need a full browser. System link support varies by installed handlers and OS. Kite provides no embedded playback.
- **Reader** shows a title, headings, paragraphs, quotations, lists and selected images. Each linked passage offers a destination button or a count that opens a link list. Use the bottom arrows for page history. The standard navigation back control returns home. The ellipsis opens page actions, including address editing, reload, a link index, favorite, sharing, tabs and settings. Stop is also on the loading screen.
- **Favorites** are local and ordered. Tap the star on Home, then add a site or select one to rename it, change its URL, move it earlier or later, or remove it. Position changes take effect immediately. The page menu can save the current destination in regular mode.
- **Tabs** hold up to four pages per mode, each with 20 navigation entries. The current page and adjacent content stay in memory. Older entries reload as needed. Reader saves an approximate scroll anchor during the session. Relaunching starts on Home. Kite uses no persistent web cookies or authenticated sessions.
- **History** lists recent searches and successfully read sites. Delete individual records or clear searches. **Settings → Clear browsing data** closes regular and private tabs and removes both histories. Favorites and preferences are retained. Removing an individual history item leaves open tabs available.
- **Private** is under Tabs. It creates a separate in-memory tab set and hides regular history. Search and page visits bypass storage. End private mode to discard these tabs and restore the regular ones. Saving the current private page as a favorite and advertising a private Handoff activity are disabled. User-initiated sharing and system links leave Kite and may be recorded by the receiving app, service or OS.
- **Continue on iPhone** through **Page actions → Link options → On iPhone**. Keep the screen open, then check the bottom of the iPhone App Switcher for Handoff. Enable Handoff on both devices with the same Apple Account, Wi-Fi and Bluetooth. Only the URL is passed. Apple determines availability, presentation and the receiving app. Share uses the system share sheet. [Apple Handoff](https://support.apple.com/en-us/102426)

## Platform and search decisions

The capability review used upstream WebKit and Swift Build sources, Apple SDK declarations, Google API discovery metadata, MediaWiki source and Algolia's API documentation. This Linux environment blocked direct access to Apple and Google developer documentation pages. The links below include the official references to recheck when changing SDKs or publishing.

- WebKit's SwiftUI overlay explicitly disables the watchOS 26 and 27 SDKs, and its WebView declaration marks watchOS as SPI. Swift Build supports a single extensionless watch application target. Kite uses that target and the public Foundation, SwiftUI, WatchKit, ImageIO and UniformTypeIdentifiers APIs. It has no dependency on WKWebView, SafariServices, private web frameworks or authentication sessions. [WebKit configuration](https://github.com/WebKit/WebKit/blob/main/Source/WebKit/Configurations/Base.xcconfig) · [WebView declaration](https://github.com/WebKit/WebKit/blob/main/Source/WebKit/_WebKit_SwiftUI/API/WebView.swift) · [WKWebView](https://developer.apple.com/documentation/webkit/wkwebview) · [Safari view controller](https://developer.apple.com/documentation/safariservices/sfsafariviewcontroller) · [Swift Build watch tests](https://github.com/swiftlang/swift-build/blob/main/Tests/SwiftBuildTests/WatchTests.swift)
- URLSession can fetch HTTPS data. SwiftSoup parses the bounded response in memory and SwiftUI constructs a new reading view. Links are revalidated before navigation. System link requests use SwiftUI's openURL action, with the in-app preference on watchOS 26+. The completion-handler version is unavailable on watchOS, so Kite cannot confirm the outcome. The optional Handoff activity supplies webpageURL for browser continuation. [URLSession](https://developer.apple.com/documentation/foundation/urlsession) · [OpenURLAction](https://developer.apple.com/documentation/swiftui/openurlaction) · [ShareLink](https://developer.apple.com/documentation/swiftui/sharelink) · [NSUserActivity.webpageURL](https://developer.apple.com/documentation/foundation/nsuseractivity/webpageurl)
- Google searches use a percent-encoded `https://www.google.com/search?q=…` link. Kite never fetches a Google results page to extract answers. Google's Custom Search JSON API uses a configured engine ID and credentials. Google lists it as closed to new customers with a January 1, 2027 transition deadline for existing customers. Its published legacy allowance was 100 free queries per day, then US$5 per 1,000 up to 10,000 per day. Confirm current terms with Google. Kite requires no quota, API key or billing relationship with Google. [Google discovery document](https://github.com/googleapis/google-api-python-client/blob/main/googleapiclient/discovery_cache/documents/customsearch.v1.json) · [Google availability and pricing](https://developers.google.com/custom-search/v1/overview)
- English Wikipedia uses `en.wikipedia.org/w/rest.php/v1/search/page`. It returns a title and optional description with the article key. HN Search by Algolia uses `hn.algolia.com/api/v1/search` with `tags=story`. It searches stories on Hacker News, including external articles, and falls back to a discussion for text posts or an unavailable HTTPS target. These sources cover their own indexes. Each explicit query requests at most 10 results from one provider, without tokens or a proxy backend. Wikimedia enforces request and usage policies. Algolia documents 10,000 requests per IP per hour for this API. Kite reports rate limits and does not auto-retry. [MediaWiki routes](https://github.com/wikimedia/mediawiki/blob/master/includes/Rest/coreRoutes.json) · [Search response](https://github.com/wikimedia/mediawiki/blob/master/includes/Rest/Handler/SearchHandler.php) · [Wikimedia API policies](https://foundation.wikimedia.org/wiki/Policy:API_usage_guidelines) · [HN Search API](https://hn.algolia.com/api) · [Algolia source](https://github.com/algolia/hn-search/blob/master/app/javascript/views/Api.tsx)

## Safety, data and resource limits

- The address policy accepts HTTPS DNS names on port 443, adds HTTPS to bare domains and rejects credentials, IP literals, several local suffixes and other schemes. For an explicitly entered HTTP address, the user may choose to try HTTPS. Every redirect is checked. Search APIs must stay on the original host. Hostname checks alone do not determine which network an address resolves to.
- URLSession uses default TLS trust and App Transport Security, an ephemeral configuration, no URL cache, no credential store and no cookie store. The current transport allows five redirects, 14 seconds per request inactivity timeout and 26 seconds per resource. Navigation, Stop and backgrounding cancel active page loads. Superseded results cannot replace the current page.
- Documents have a 768 KiB streaming cap. Dense markup is clipped before building a DOM, and Reader limits output to roughly 36,000 characters, 200 blocks, 120 links and five images. Shortened pages have a visible notice. Extraction is heuristic. Script-generated content, some encodings, fragments, complex tables and hidden navigation may be incomplete. No JavaScript, CSS, remote fonts, frames, embedded forms or active content run.
- Images default to **Tap to load**. **Automatic** starts delayed requests as rows appear. **Off** suppresses them. Loading can contact third-party hosts. Each image is capped at 512 KiB, type-checked and limited to 12 megapixels with an 8192-pixel side limit. ImageIO decodes a single thumbnail up to 384 pixels. API responses are capped at 128 KiB.
- The app atomically saves up to 40 favorites, 80 distinct visits, 25 recent search terms and preferences in its Application Support directory, excluded from backup. No analytics or developer collection is included. URLs and query strings can contain private data. Sites, search providers, system input services and apps receiving shared links have their own privacy policies. Private mode controls Kite's local records.

## Verification and release

The portable suite uses XCTest. From this folder run `swift test` for deterministic checks of input classification, malformed HTML, resource limits, search API formats, transport cancellation, privacy, disk persistence, redirects and tab navigation. SwiftPM needs GitHub on first resolution. The shared Xcode app scheme launches the watch app. Run these tests through the package.

```sh
swift test -c release
swift test -Xswiftc -DLIVE_TESTS --filter testLiveGitHubShortcut
swift test -Xswiftc -DLIVE_TESTS --filter testLiveSearchProviders
```

Live checks intentionally depend on site availability, API policies and the current GitHub page structure. Use a network that allows the respective hosts. See [PROGRESS.md](PROGRESS.md) for the checks completed here.

### Mac and device acceptance checks

1. Run on a small and large watch simulator, then on a physical watch. Check crown scrolling, keyboard or dictation, VoiceOver labels, large Dynamic Type, Reduce Motion, haptics and layout at the curved edges.
2. Open a text article, follow a link, go back and forward, stop a load, retry and resume at the previous passage. Try an offline load, a large article, an unsupported file and a script-only site.
3. Search for `C++` and a non-Latin term. Check that each provider shows its own source. Test actual Wikipedia articles and HN links. Verify Google system handling, Share and optional Handoff independently on hardware.
4. Toggle image policies, navigate away during a download and inspect memory and energy in Instruments. Check watch Wi-Fi, cellular where available and phone-assisted networking.
5. Add, rename, reorder and remove favorites. Delete a search. Restart the app to confirm persistence. Read a distinct private page, end private mode, and confirm it never appears in normal history. Clear browsing data and check again after restart.

Before distribution, review the current App Review Guidelines, especially 2.5.6 for web browsing, 4.2 for minimum functionality, 5.1 for privacy and 5.2 for third-party content. Describe the native reading experience, interaction limits and system link behavior accurately. Verify rights, attribution, service terms, user-agent contact details, privacy policy and App Store Connect disclosures against the final build. A privacy manifest is included. Review and device acceptance remain Apple's decisions. [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) · [Privacy manifest files](https://developer.apple.com/documentation/bundleresources/privacy-manifest-files)

## Source map

- `Sources/KiteCore` holds the address policy, networking, reader, search decoders, library and observable browser state.
- `Watch` holds the SwiftUI app, controls, native image decoder, asset catalog, license and property lists.
- `Kite.xcodeproj` builds the app from both source directories. The root package compiles the same core for `Tests/KiteCoreTests`. When adding core files or changing dependencies, keep both build definitions in sync.
