import XCTest
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import KiteCore

private final class StubProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        if url.path == "/hang" { return }
        if url.path == "/timeout" {
            client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
            return
        }
        var mime = "text/html"
        var body = Data("<title>Kite</title><p>Hello from a page.</p>".utf8)
        switch url.path {
        case "/pdf": mime = "application/pdf"
        case "/w/rest.php/v1/search/page":
            mime = "application/json"
            body = Data(#"{"pages":[{"key":"Swift","title":"Swift"}]}"#.utf8)
        case "/api/v1/search":
            mime = "application/json"
            body = Data(#"{"hits":[{"title":"Test","url":"https://news.example/article"}]}"#.utf8)
        case "/large": body = Data(repeating: 97, count: Resource.document.limit + 50)
        case "/photo":
            mime = "image/png"
            body = Data(repeating: 0, count: Resource.image.limit + 1)
        default: break
        }
        let http = HTTPURLResponse(url: url, statusCode: url.path == "/busy" ? 429 : 200,
                                   httpVersion: nil, headerFields: ["Content-Type": mime])!
        client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

final class TransportTests: XCTestCase, @unchecked Sendable {
    private let transport = Transport(protocolClasses: [StubProtocol.self])

    func testRedirects() throws {
        let start = try Address.website("a.example")
        var document = RedirectPolicy(resource: .document, origin: start)
        XCTAssertFalse(document.allow(URL(string: "http://a.example")!))
        XCTAssertFalse(document.allow(URL(string: "https://127.0.0.1")!))
        XCTAssertFalse(document.allow(Engine.google.link("swift")))
        for _ in 0..<5 { XCTAssertTrue(document.allow(try Address.website("b.example"))) }
        XCTAssertFalse(document.allow(start))
        var api = RedirectPolicy(resource: .results, origin: start)
        XCTAssertFalse(api.allow(try Address.website("b.example")))
        XCTAssertTrue(api.allow(start))
    }

    func testDocumentThroughTransport() async throws {
        let web = Web(transport: transport)
        let content = try await web.load(.page(Address.website("example.org/test")))
        guard case .article(let article) = content else { return XCTFail("Expected article") }
        XCTAssertEqual(article.title, "Kite")
        XCTAssertEqual(article.blocks.first?.text, "Hello from a page.")
        let large = try await transport.fetch(Address.website("example.org/large"), as: .document)
        XCTAssertTrue(large.truncated)
        XCTAssertEqual(large.data.count, Resource.document.limit)
    }

    func testRejectionAndStatusHandling() async throws {
        let checks: [(String, Resource, BrowserError)] = [
            ("/busy", .document, .status(429)), ("/photo", .image, .tooLarge),
            ("/pdf", .document, .unsupported), ("/pdf", .image, .unsupported),
            ("/timeout", .document, .timedOut)
        ]
        for (path, resource, expected) in checks {
            do {
                _ = try await transport.fetch(Address.website("example.org" + path), as: resource)
                XCTFail("Unexpected success for \(path)")
            } catch {
                XCTAssertEqual(BrowserError.from(error), expected)
            }
        }
    }

    func testConcurrentQueriesAndPageKeepSeparateResults() async throws {
        let web = Web(transport: transport)
        async let wiki = web.load(.search("Swift", .wikipedia))
        async let news = web.load(.search("Swift", .hackerNews))
        async let page = web.load(.page(Address.website("example.org")))
        let result = try await (wiki, news, page)
        guard case .results(let pages) = result.0, case .results(let hits) = result.1,
              case .article(let article) = result.2 else { return XCTFail("Expected two searches and an article") }
        XCTAssertEqual(pages.first?.link.url.absoluteString, "https://en.wikipedia.org/wiki/Swift")
        XCTAssertEqual(hits.first?.link.url.host, "news.example")
        XCTAssertEqual(article.url.host, "example.org")
    }

    func testCancelsStalledResponse() async throws {
        let task = Task { try await transport.fetch(Address.website("example.org/hang"), as: .document) }
        try await Task.sleep(for: .milliseconds(40))
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("Expected cancellation")
        } catch {
            XCTAssertEqual(BrowserError.from(error), .cancelled)
        }
    }

    #if LIVE_TESTS
    func testLiveGitHubShortcut() async throws {
        let url = try Address.website("github.com/trending")
        let content = try await Web().load(.page(url))
        guard case .article(let article) = content else { return XCTFail("Expected article") }
        XCTAssertTrue(article.title.localizedCaseInsensitiveContains("trending"), article.title)
        XCTAssertGreaterThan(article.blocks.flatMap(\.links).count, 3)
    }

    func testLiveSearchProvidersWikipedia() async throws {
        try await verifyLiveSearch(.wikipedia)
    }

    func testLiveSearchProvidersHackerNews() async throws {
        try await verifyLiveSearch(.hackerNews)
    }

    private func verifyLiveSearch(_ engine: Engine) async throws {
        let content = try await Web().load(.search("Swift", engine))
        guard case .results(let results) = content else { return XCTFail("Expected results") }
        XCTAssertFalse(results.isEmpty)
        XCTAssertTrue(results.allSatisfy { Address.isAllowed($0.link.url) })
    }
    #endif
}
