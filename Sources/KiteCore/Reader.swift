import Foundation
import SwiftSoup

struct SiteLink: Hashable, Sendable {
    let title: String
    let url: URL
}

struct Block: Equatable, Sendable {
    enum Style: Equatable, Sendable {
        case heading, paragraph, item, quote, image(URL)
    }

    let style: Style
    let text: String
    var links: [SiteLink] = []
}

struct Article: Equatable, Sendable {
    let url: URL
    let title: String
    let blocks: [Block]
    let truncated: Bool
}

// Serial parsing avoids two large DOMs competing for memory during fast navigation.
actor Reader {
    static let shared = Reader()

    func read(_ payload: Payload) throws -> Article {
        try Self.extract(payload)
    }

    static func extract(_ payload: Payload) throws -> Article {
        try Task.checkCancellation()
        let source: String
        switch payload.encoding?.lowercased() {
        case "iso-8859-1", "latin1":
            source = String(data: payload.data, encoding: .isoLatin1) ?? ""
        case "windows-1252":
            source = String(data: payload.data, encoding: .windowsCP1252) ?? String(decoding: payload.data, as: UTF8.self)
        default:
            source = String(decoding: payload.data, as: UTF8.self)
        }
        if payload.mime == "text/plain" {
            var writer = Writer(base: payload.url)
            for line in source.split(whereSeparator: \.isNewline) {
                if writer.isFull { break }
                writer.text = String(line)
                writer.flush()
            }
            return try writer.finish(payload, title: "")
        }

        do {
            let input = boundedMarkup(source)
            let document = try SwiftSoup.parse(input.html, payload.url.absoluteString)
            try Task.checkCancellation()
            guard let body = document.body() else { throw BrowserError.unreadable }
            let baseHref = try document.select("base[href]").first()?.attr("href") ?? ""
            let base = Address.resolve(baseHref, against: payload.url) ?? payload.url
            let articles = try body.getElementsByTag("article")
            let main = try body.select("#mw-content-text, main, [role=main]").first()
            let root = (articles.size() == 1 ? articles.first() : nil) ?? main ?? body
            let heading = try root.getElementsByTag("h1").first()?.text() ?? ""
            let title = try heading.isEmpty ? document.title() : heading
            var writer = Writer(base: base)
            writer.clipped = input.clipped
            try writer.read(root)
            return try writer.finish(payload, title: title)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as BrowserError {
            throw error
        } catch {
            throw BrowserError.unreadable
        }
    }

    // A small response full of tiny tags can still allocate a very large DOM.
    private static func boundedMarkup(_ html: String) -> (html: String, clipped: Bool) {
        var remaining = 12_000
        for index in html.utf8.indices where html.utf8[index] == 60 {
            remaining -= 1
            if remaining == 0 { return (String(html[..<index]), true) }
        }
        return (html, false)
    }
}

// Iterative traversal keeps deeply nested markup off the watch's call stack.
// Flush at block boundaries, but keep inline text, link labels and punctuation together.
private struct Writer {
    private static let excluded: Set<String> = [
        "script", "style", "noscript", "template", "iframe", "object", "embed", "nav",
        "footer", "aside", "form", "button", "select", "textarea", "input", "audio",
        "video", "svg", "canvas", "dialog", "menu", "head"
    ]
    private static let boundaries: Set<String> = [
        "article", "main", "section", "div", "p", "hr", "br", "pre", "figure", "figcaption",
        "blockquote", "li", "ol", "ul", "dt", "dd", "tr", "h1", "h2", "h3", "h4", "h5", "h6"
    ]
    private static let clutter: Set<String> = [
        "mw-editsection", "noprint", "navbox", "metadata", "sidebar", "references",
        "reference", "advertisement", "cookie-banner", "social-share", "visually-hidden"
    ]

    let base: URL
    var text = ""
    var blocks = [Block]()
    var links = [SiteLink]()
    var style = Block.Style.paragraph
    var imageURLs = Set<URL>()
    var characters = 0
    var linkCount = 0
    var clipped = false

    var isFull: Bool { blocks.count >= 200 || characters >= 36_000 }

    mutating func read(_ root: Element) throws {
        var stack: [(node: Node, previous: Block.Style?)] = [(root, nil)]
        while let event = stack.popLast() {
            if isFull { clipped = true; break }
            try Task.checkCancellation()
            if let previous = event.previous {
                flush()
                style = previous
                continue
            }
            if let node = event.node as? TextNode {
                text += node.getWholeText()
                continue
            }
            guard let element = event.node as? Element else { continue }
            let tag = element.tagNameNormal()
            guard !Self.excluded.contains(tag), !element.hasAttr("hidden"),
                  try element.attr("aria-hidden") != "true",
                  try element.attr("role") != "navigation" else { continue }
            if element.hasAttr("class") {
                let classes = try element.className().split(whereSeparator: \.isWhitespace)
                if classes.contains(where: { Self.clutter.contains(String($0)) }) { continue }
            }
            if element.hasAttr("style") {
                let style = try element.attr("style").lowercased().filter { !$0.isWhitespace }
                if style.contains("display:none") || style.contains("visibility:hidden") { continue }
            }
            if Self.boundaries.contains(tag) {
                flush()
                stack.append((element, style))
                switch tag {
                case "h1", "h2", "h3", "h4", "h5", "h6": style = .heading
                case "li": style = .item
                case "blockquote": style = .quote
                default: break
                }
            } else if tag == "a" {
                try addLink(element)
            } else if tag == "img" {
                try addImage(element)
            } else if tag == "td" || tag == "th" {
                text += " "
            }
            for child in element.getChildNodes().reversed() {
                stack.append((child, nil))
            }
        }
        flush()
    }

    mutating func addLink(_ element: Element) throws {
        guard linkCount < 120, links.count < 20,
              let url = Address.resolve(try element.attr("href"), against: base),
              !links.contains(where: { $0.url == url }) else { return }
        let label = try element.text()
        let fallback = try element.attr("aria-label")
        let title = label.isEmpty ? fallback : label
        links.append(SiteLink(title: title.isEmpty ? url.host ?? "Link" : String(title.prefix(100)), url: url))
        linkCount += 1
    }

    mutating func addImage(_ element: Element) throws {
        guard imageURLs.count < 5 else { return }
        for dimension in ["width", "height"] {
            if let value = Int(try element.attr(dimension)), value < 48 { return }
        }
        let src = try element.attr("src")
        let lazy = try element.attr("data-src")
        guard let url = Address.resolve(src, against: base) ?? Address.resolve(lazy, against: base),
              !url.pathExtension.lowercased().hasPrefix("svg"),
              imageURLs.insert(url).inserted else { return }
        let alt = String(try element.attr("alt").prefix(140))
        if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { flush() }
        blocks.append(Block(style: .image(url), text: alt, links: links))
        links = []
    }

    mutating func flush() {
        defer { text = ""; links = [] }
        let clean = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !clean.isEmpty || !links.isEmpty else { return }
        var rest = clean[...]
        var chunkLinks = links
        repeat {
            guard !isFull else { clipped = true; return }
            var end = rest.prefix(900).endIndex
            if end != rest.endIndex, let space = rest[..<end].lastIndex(of: " "), space > rest.startIndex {
                end = space
            }
            let chunk = String(rest[..<end])
            blocks.append(Block(style: style, text: chunk, links: chunkLinks))
            characters += chunk.count
            chunkLinks = []
            rest = rest[end...].drop(while: \.isWhitespace)
        } while !rest.isEmpty
    }

    func finish(_ payload: Payload, title: String) throws -> Article {
        let meaningful = blocks.contains { block in
            if !block.links.isEmpty { return true }
            switch block.style {
            case .image, .heading: return false
            default: return !block.text.isEmpty
            }
        }
        guard meaningful else {
            throw payload.truncated || clipped ? BrowserError.tooLarge : BrowserError.unreadable
        }
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return Article(url: payload.url, title: name.isEmpty ? payload.url.host ?? "Page" : String(name.prefix(160)),
                       blocks: blocks, truncated: payload.truncated || clipped || isFull)
    }
}
