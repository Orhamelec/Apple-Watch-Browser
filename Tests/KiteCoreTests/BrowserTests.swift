import XCTest
@testable import KiteCore

private struct LocalPages: PageLoading {
    func load(_ destination: Destination) async throws -> Content {
        switch destination {
        case .page(let url):
            if url.path == "/slow" {
                // Deliberately finish even after cancellation to exercise stale-result handling.
                try? await Task.sleep(for: .seconds(10))
            }
            if url.path == "/missing" { throw BrowserError.status(404) }
            let final = url.path == "/redirect" ? URL(string: "https://example.com/final")! : url
            return .article(Article(url: final, title: "News \(final.lastPathComponent)", blocks: [], truncated: false))
        case .search(_, .google): throw BrowserError.service
        case .search: return .results([])
        }
    }
}

@MainActor
final class BrowserTests: XCTestCase {
    private func testPage(_ path: String) -> Destination {
        .page(URL(string: "https://example.com/" + path)!)
    }

    private func waitForLoad(_ browser: Browser) async throws {
        for _ in 0..<100 {
            if browser.entry?.state != .loading { return }
            try await Task.sleep(for: .milliseconds(5))
        }
        XCTFail("Load did not complete")
    }

    func testNavigationReloadRedirectAndForwardBranch() async throws {
        let browser = Browser(storage: nil, web: LocalPages())
        browser.open(testPage("redirect"))
        try await waitForLoad(browser)
        XCTAssertEqual(browser.entry?.destination, testPage("final"))
        let initial = try XCTUnwrap(browser.entry?.id)
        browser.rememberPosition(7, for: initial)
        browser.open(testPage("two"))
        try await waitForLoad(browser)
        browser.move(by: -1)
        XCTAssertEqual(browser.entry?.position, 7)
        XCTAssertTrue(browser.tab.canGoForward)
        browser.move(by: 1)
        XCTAssertEqual(browser.entry?.title, "News two")
        browser.reload()
        try await waitForLoad(browser)
        XCTAssertEqual(browser.tab.entries.count, 2)
        XCTAssertEqual(browser.library.visits.count, 2)
        browser.move(by: -1)
        browser.open(testPage("missing"))
        try await waitForLoad(browser)
        XCTAssertFalse(browser.tab.canGoForward)
        XCTAssertEqual(browser.entry?.state, .failed(.status(404)))
        XCTAssertEqual(browser.library.visits.count, 2)
    }

    func testStopAndReplacementPreventStaleWrites() async throws {
        let browser = Browser(storage: nil, web: LocalPages())
        browser.open(testPage("slow"))
        await Task.yield()
        browser.stop()
        XCTAssertEqual(browser.entry?.state, .failed(.cancelled))
        browser.reload()
        browser.open(testPage("other"))
        try await waitForLoad(browser)
        XCTAssertEqual(browser.entry?.destination, testPage("other"))
        XCTAssertEqual(browser.library.visits.map(\.url), [testPage("other").url])
    }

    func testPrivateModeAndClear() async throws {
        let browser = Browser(storage: nil, web: LocalPages())
        browser.open(.search("normal", .google))
        XCTAssertEqual(browser.entry?.state, .external)
        browser.togglePrivate()
        browser.open(.search("private", .wikipedia))
        try await waitForLoad(browser)
        browser.newTab()
        browser.open(testPage("private"))
        try await waitForLoad(browser)
        XCTAssertTrue(browser.library.visits.isEmpty)
        XCTAssertEqual(browser.library.searches, ["normal"])
        browser.togglePrivate()
        XCTAssertEqual(browser.tabs.count, 1)
        XCTAssertEqual(browser.entry?.destination, .search("normal", .google))
        browser.togglePrivate()
        XCTAssertNil(browser.entry)
        browser.clearBrowsingData()
        XCTAssertFalse(browser.isPrivate)
        XCTAssertNil(browser.entry)
        XCTAssertTrue(browser.library.searches.isEmpty)
        XCTAssertFalse(browser.library.favorites.isEmpty)
    }

    func testClosingTabsAndLimits() async throws {
        let browser = Browser(storage: nil, web: LocalPages())
        for i in 0..<30 { browser.open(.search(String(i), .google)) }
        XCTAssertEqual(browser.tab.entries.count, 20)
        XCTAssertEqual(browser.library.searches.count, 25)
        let first = browser.tab.id
        for _ in 0..<8 { browser.newTab() }
        XCTAssertEqual(browser.tabs.count, Browser.tabLimit)
        browser.select(first)
        XCTAssertEqual(browser.entry?.destination, .search("29", .google))
        for tab in browser.tabs { browser.close(tab.id) }
        XCTAssertEqual(browser.tabs.count, 1)
        XCTAssertNil(browser.entry)
    }

    func testPrivateRequestsNeverWriteToLibraryFile() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = LibraryFile(url: directory.appendingPathComponent("Library.json"))
        let browser = Browser(storage: file, web: LocalPages())
        browser.open(testPage("saved"))
        try await waitForLoad(browser)
        let before = try Data(contentsOf: file.url)
        browser.togglePrivate()
        browser.open(.search("secret", .hackerNews))
        try await waitForLoad(browser)
        browser.open(testPage("secret"))
        try await waitForLoad(browser)
        browser.togglePrivate()
        XCTAssertEqual(try Data(contentsOf: file.url), before)
        browser.clearBrowsingData()
        XCTAssertEqual(try file.load().visits, [])
    }

    func testLibraryPersistenceAndSuggestions() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = LibraryFile(url: folder.appendingPathComponent("Library.json"))
        let browser = Browser(storage: file, web: LocalPages())
        var favorite = Favorite(title: "One", url: testPage("one").url)
        try browser.library.save(favorite)
        favorite.title = "Two"
        try browser.library.save(favorite)
        XCTAssertThrowsError(try browser.library.save(Favorite(title: "Copy", url: favorite.url)))
        browser.library.move(favorite, by: -1)
        XCTAssertEqual(browser.library.favorites[5].title, "Two")
        browser.library.remove(favorite)
        browser.library.preferences.engine = .wikipedia
        browser.open(testPage("headline"))
        try await waitForLoad(browser)
        let stored = try file.load()
        XCTAssertEqual(stored, browser.library)
        XCTAssertEqual(stored.suggestions(for: "line", includeHistory: true).map(\.title), ["News headline"])
        XCTAssertTrue(stored.suggestions(for: "line", includeHistory: false).isEmpty)
        browser.library.record("Coffee")
        browser.library.record("coffee")
        XCTAssertEqual(browser.library.searches, ["coffee"])
        browser.library.delete("coffee")
        browser.library.delete(try XCTUnwrap(stored.visits.first))
        XCTAssertEqual(try file.load().visits, [])
        XCTAssertEqual(try file.load().searches, [])
    }
}
