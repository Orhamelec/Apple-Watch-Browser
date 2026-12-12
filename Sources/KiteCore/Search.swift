import Foundation

struct SearchHit: Equatable, Sendable {
    let link: SiteLink
    let detail: String
}

enum Content: Equatable, Sendable {
    case article(Article)
    case results([SearchHit])
}

protocol PageLoading: Sendable {
    func load(_ destination: Destination) async throws -> Content
}

struct Web: PageLoading {
    var transport = Transport.shared

    func load(_ destination: Destination) async throws -> Content {
        switch destination {
        case .page(let url):
            let payload = try await transport.fetch(url, as: .document)
            return .article(try await Reader.shared.read(payload))
        case .search(let term, let engine):
            guard let url = engine.endpoint(term) else { throw BrowserError.unsupported }
            let payload = try await transport.fetch(url, as: .results)
            try Task.checkCancellation()
            return .results(try engine.decode(payload.data))
        }
    }
}

extension Engine {
    private struct Wikipedia: Decodable {
        struct Page: Decodable {
            let key, title: String
            let description: String?
        }
        let pages: [Page]
    }

    private struct News: Decodable {
        struct Story: Decodable {
            let title, url, objectID: String?
        }
        let hits: [Story]
    }

    func decode(_ data: Data) throws -> [SearchHit] {
        do {
            switch self {
            case .google: throw BrowserError.unsupported
            case .wikipedia:
                let response = try JSONDecoder().decode(Wikipedia.self, from: data)
                return response.pages.prefix(10).compactMap { page in
                    guard !page.key.isEmpty, !page.title.isEmpty,
                          let url = URL(string: "https://en.wikipedia.org/wiki/" + Address.query(page.key)),
                          Address.isAllowed(url) else { return nil }
                    let link = SiteLink(title: String(page.title.prefix(160)), url: url)
                    return SearchHit(link: link, detail: String((page.description ?? "").prefix(160)))
                }
            case .hackerNews:
                let response = try JSONDecoder().decode(News.self, from: data)
                return response.hits.prefix(10).compactMap { story in
                    guard let title = story.title, !title.isEmpty else { return nil }
                    let url: URL
                    if let raw = story.url, let target = URL(string: raw), Address.isAllowed(target) {
                        url = target
                    } else if let id = story.objectID, !id.isEmpty, id.count < 20, id.allSatisfy(\.isNumber),
                              let discussion = URL(string: "https://news.ycombinator.com/item?id=" + id) {
                        url = discussion
                    } else {
                        return nil
                    }
                    return SearchHit(link: SiteLink(title: String(title.prefix(160)), url: url),
                                     detail: url.host ?? "Discussion")
                }
            }
        } catch is DecodingError {
            throw BrowserError.service
        }
    }
}
