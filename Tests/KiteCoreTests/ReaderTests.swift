import XCTest
@testable import KiteCore

final class ReaderTests: XCTestCase {
    let source = URL(string: "https://example.org/news/weekly")!

    private func parse(_ html: String, mime: String = "text/html", clipped: Bool = false) throws -> Article {
        try Reader.extract(Payload(url: source, data: Data(html.utf8), mime: mime, encoding: nil, truncated: clipped))
    }

    func testReadableStructureAndSafeLinks() throws {
        let page = try parse("""
        <title>Brand</title><base href="/stories/"><nav>link farm</nav>
        <article><h1>Sky &amp; sea</h1><div aria-hidden="true">ad</div>
        <p>See <a href="flight">the <em>kite</em></a>, then <a href="javascript:bad()">skip</a>.</p>
        <ul><li>Wind</li><li>Sun</li></ul><blockquote>Up!</blockquote>
        <figure><img width="100" src="//img.example.org/a.png" alt="Sky"><figcaption>In flight</figcaption></figure>
        <script>bad()</script><iframe src="/ad"></iframe><footer>More</footer></article>
        """)
        XCTAssertEqual(page.title, "Sky & sea")
        XCTAssertEqual(page.blocks.map(\.text), ["Sky & sea", "See the kite, then skip.", "Wind", "Sun", "Up!", "Sky", "In flight"])
        XCTAssertEqual(page.blocks.map(\.style), [.heading, .paragraph, .item, .item, .quote,
                                                  .image(URL(string: "https://img.example.org/a.png")!), .paragraph])
        XCTAssertEqual(page.blocks.flatMap(\.links),
                       [SiteLink(title: "the kite", url: URL(string: "https://example.org/stories/flight")!)])
        XCTAssertFalse(page.truncated)
    }

    func testMalformedPageAndHiddenContent() throws {
        let page = try parse("""
        <title>First</title><main><p>Start<b> here</b>
        <p hidden>no</p><p class="cookie-banner">cookie</p><p style="display: none">hidden</p>
        <p>Next <a href="../hello">Hello</a> <a href="http://site.test">insecure</a>
        <img src="data:text/html,bad"><img src="tiny.jpg" height=1>
        """)
        XCTAssertEqual(page.title, "First")
        XCTAssertEqual(page.blocks.map(\.text), ["Start here", "Next Hello insecure"])
        XCTAssertEqual(page.blocks.flatMap(\.links).map(\.url.absoluteString), ["https://example.org/hello"])
        XCTAssertThrowsError(try parse("<script>onlyScript()</script><div hidden>hidden</div>"))
        XCTAssertThrowsError(try parse("<main><h1>Title</h1><form>Login</form></main>"))
    }

    func testDenseMarkupClipsBeforeParsing() throws {
        let dense = "<p>Visible</p>" + String(repeating: "<br>", count: 15_000) + "<p>Far away</p>"
        let result = try parse(dense)
        XCTAssertTrue(result.truncated)
        XCTAssertEqual(result.blocks.map(\.text), ["Visible"])
        XCTAssertThrowsError(try parse("<script>", clipped: true)) { error in
            XCTAssertEqual(error as? BrowserError, .tooLarge)
        }
    }

    func testResourceBounds() throws {
        let images = (0..<10).map { "<img src='/\($0).png'>" }.joined()
        let paragraphs = String(repeating: "<p>Another sentence.</p>", count: 400)
        let page = try parse(images + paragraphs)
        XCTAssertEqual(page.blocks.filter { if case .image = $0.style { return true }; return false }.count, 5)
        XCTAssertEqual(page.blocks.count, 200)
        XCTAssertTrue(page.truncated)
        let long = try parse(String(repeating: "文", count: 60_000), mime: "text/plain")
        XCTAssertLessThanOrEqual(long.blocks.count, 41)
        XCTAssertTrue(long.blocks.allSatisfy { $0.text.count <= 900 })
        XCTAssertTrue(long.truncated)
    }

    func testPlainTextStaysLiteral() throws {
        let page = try parse("<title>Hi</title>\nA & B", mime: "text/plain", clipped: true)
        XCTAssertEqual(page.title, "example.org")
        XCTAssertEqual(page.blocks.map(\.text), ["<title>Hi</title>", "A & B"])
        XCTAssertTrue(page.truncated)
    }

    func testPublicAPIFormats() throws {
        let wiki = Data(#"{"pages":[{"key":"A+B_#1","title":"Example","description":"A test"},{"key":"Paris","title":"Paris","description":null}]}"#.utf8)
        let pages = try Engine.wikipedia.decode(wiki)
        XCTAssertEqual(pages.first?.link.url.absoluteString, "https://en.wikipedia.org/wiki/A%2BB_%231")
        XCTAssertEqual(pages.last?.detail, "")
        let news = Data(#"{"hits":[{"title":"Article","url":"https://example.org"},{"title":"Text","url":null,"objectID":"555"},{"title":"Skip","url":"file:///tmp/a"}]}"#.utf8)
        XCTAssertEqual(try Engine.hackerNews.decode(news).map(\.link.url.absoluteString),
                       ["https://example.org", "https://news.ycombinator.com/item?id=555"])
        XCTAssertThrowsError(try Engine.google.decode(wiki))
        XCTAssertThrowsError(try Engine.wikipedia.decode(news))
    }
}
