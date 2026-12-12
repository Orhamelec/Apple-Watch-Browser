import XCTest
@testable import KiteCore

final class AddressTests: XCTestCase {
    func testQueriesAndURLs() throws {
        XCTAssertEqual(try Address.interpret("  tea near me ", engine: .google), .search("tea near me", .google))
        XCTAssertEqual(try Address.interpret("example.org/iced tea", engine: .wikipedia),
                       .page(URL(string: "https://example.org/iced%20tea")!))
        XCTAssertEqual(try Address.interpret("hello. world", engine: .google), .search("hello. world", .google))
        XCTAssertEqual(try Address.website("bücher.de").host, "xn--bcher-kva.de")
        XCTAssertEqual(try Address.website("https://site.org:443/a").port, 443)
        let query = "C++ & קפה?#="
        XCTAssertEqual(Engine.google.link(query).absoluteString,
                       "https://www.google.com/search?q=C%2B%2B%20%26%20%D7%A7%D7%A4%D7%94%3F%23%3D")
        XCTAssertNil(Engine.google.endpoint(query))
        XCTAssertTrue(Engine.wikipedia.endpoint(query)!.absoluteString.contains("C%2B%2B"))
        XCTAssertEqual(try Address.interpret("site:github.com swift", engine: .google), .search("site:github.com swift", .google))
        XCTAssertEqual(try Address.interpret("3.14", engine: .google), .search("3.14", .google))
    }

    func testBlockedAddresses() {
        for input in ["", "   ", "http://example.org", "https://", "https://user@example.org",
                      "https://u:p@example.org", "javascript:alert(1)", "file:///tmp/file", "data:text/html,hello",
                      "https://example.org:123", "127.0.0.1", "https://[::1]", "localhost", "https://intranet",
                      "a.local", "http:foo", "https://example.org\\@other.com", "https://user%40example.org",
                      "https://site.org\n/path", "https://192.168.0.1", "https://0x7f.0x01"] {
            XCTAssertThrowsError(try Address.interpret(input, engine: .google), input)
        }
    }

    func testRelativeLinksAndExternalRouting() throws {
        let base = try Address.website("example.com/a/b")
        XCTAssertEqual(Address.resolve("../next", against: base)?.absoluteString, "https://example.com/next")
        XCTAssertEqual(Address.resolve("//cdn.test/img.jpg", against: base)?.host, "cdn.test")
        for value in ["#same", "", "ftp://example.org", "javascript:void(0)", "mailto:a@b.net", "//0.0.0.0"] {
            XCTAssertNil(Address.resolve(value, against: base))
        }
        XCTAssertEqual(Address.externalSite(try Address.website("www.google.com/search?q=hello")), "Google")
        XCTAssertNil(Address.externalSite(try Address.website("notyoutube.com")))
    }
}
