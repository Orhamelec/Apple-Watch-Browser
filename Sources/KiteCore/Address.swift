import Foundation

enum BrowserError: Error, Equatable, Sendable {
    case address, insecure, redirects, tooLarge, unsupported, unreadable
    case offline, timedOut, connection, certificate, cancelled, service
    case status(Int)

    var title: String {
        switch self {
        case .address: "Check the address"
        case .insecure: "HTTPS required"
        case .redirects: "Redirect blocked"
        case .tooLarge: "Too large for Watch"
        case .unsupported: "Unsupported format"
        case .unreadable: "No readable text"
        case .offline: "You’re offline"
        case .timedOut: "Site took too long"
        case .connection: "Can’t connect"
        case .certificate: "Untrusted connection"
        case .cancelled: "Loading stopped"
        case .service: "Search unavailable"
        case .status(let code): "Site returned \(code)"
        }
    }

    var advice: String {
        switch self {
        case .address: "Enter a public website like example.org. Remove passwords or special ports."
        case .insecure: "Try an https:// address. Kite blocks insecure requests."
        case .redirects: "This site redirected too often or pointed to a blocked address."
        case .tooLarge: "Try a shorter page or continue on iPhone."
        case .unsupported: "Reader displays HTML and plain text. Open other files on iPhone."
        case .unreadable: "This page may need scripts, a login or a full browser."
        case .offline: "Check Wi-Fi, cellular or your iPhone connection."
        case .timedOut, .connection: "Check the address and connection, then try again."
        case .certificate: "Kite couldn’t verify this site securely. Check the address."
        case .cancelled: "Tap reload when you’re ready."
        case .service: "Try again later or choose another source."
        case .status(401), .status(403): "This site requires access or blocks Reader."
        case .status(404): "This page may have moved."
        case .status(429): "Too many requests. Give this site a break and try later."
        case .status: "Try again later or visit a different page."
        }
    }

    static func from(_ error: Error) -> Self {
        if let error = error as? Self { return error }
        if error is CancellationError { return .cancelled }
        switch (error as? URLError)?.code {
        case .cancelled: return .cancelled
        case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff: return .offline
        case .timedOut: return .timedOut
        case .secureConnectionFailed, .serverCertificateHasBadDate, .serverCertificateUntrusted,
             .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid: return .certificate
        case .httpTooManyRedirects: return .redirects
        default: return .connection
        }
    }
}

enum Address {
    static let maxLength = 4096

    static func interpret(_ input: String, engine: Engine) throws -> Destination {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.utf8.count <= maxLength else { throw BrowserError.address }
        if ["site:", "intitle:", "filetype:", "inurl:"].contains(where: text.lowercased().hasPrefix) {
            return .search(text, engine)
        }
        let first = text.prefix { !"/?#".contains($0) }
        let hasScheme = text.range(of: #"^[a-zA-Z][a-zA-Z0-9+.-]*:"#, options: .regularExpression) != nil
        let looksLikeHost = !first.contains(where: \.isWhitespace) && first.contains(where: \.isLetter) &&
            first.contains(".") && !first.hasPrefix(".") && !first.hasSuffix(".")
        if first.filter({ $0 == "." }).count == 3 && first.allSatisfy({ $0.isNumber || $0 == "." }) {
            throw BrowserError.address
        }
        if hasScheme || looksLikeHost || text.hasPrefix("//") || first.lowercased() == "localhost" {
            return .page(try website(text))
        }
        return .search(text, engine)
    }

    static func website(_ input: String) throws -> URL {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.lowercased().hasPrefix("http:") { throw BrowserError.insecure }
        let explicit = text.lowercased().hasPrefix("https://")
        let raw = explicit ? text : (text.hasPrefix("//") ? "https:" : "https://") + text
        let authority = raw.dropFirst(8).prefix { !"/?#".contains($0) }
        guard !raw.contains("\\"), !raw.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
              !authority.contains("@"), !authority.contains("%"), !authority.hasSuffix(":"),
              let url = URL(string: raw), isAllowed(url) else { throw BrowserError.address }
        return url
    }

    static func isAllowed(_ url: URL) -> Bool {
        guard url.absoluteString.utf8.count <= maxLength,
              url.scheme?.lowercased() == "https", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443,
              let host = url.host?.lowercased(), host.utf8.count <= 253,
              !host.hasSuffix(".local"), !host.hasSuffix(".localhost"),
              !host.hasSuffix(".internal"), !host.hasSuffix(".home.arpa"),
              !host.hasSuffix(".lan") else { return false }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count > 1, let suffix = labels.last, suffix.count > 1,
              suffix.contains(where: \.isLetter), !suffix.hasPrefix("0x") else { return false }
        return labels.allSatisfy { label in
            (1...63).contains(label.utf8.count) && label.first != "-" && label.last != "-" &&
            label.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        }
    }

    static func resolve(_ raw: String, against base: URL) -> URL? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !value.hasPrefix("#"), value.utf8.count <= maxLength,
              !value.contains("\\"), !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
              let target = URL(string: value, relativeTo: base)?.absoluteURL,
              isAllowed(target) else { return nil }
        return target
    }

    static func query(_ value: String) -> String {
        let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return value.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
    }

    static func externalSite(_ url: URL) -> String? {
        guard let host = url.host?.lowercased() else { return nil }
        if host == "news.google.com" { return "Google News" }
        if host == "youtu.be" || host == "youtube.com" || host.hasSuffix(".youtube.com") { return "YouTube" }
        if host == "reddit.com" || host == "www.reddit.com" { return "Reddit" }
        if host == "google.com" || host == "www.google.com" ||
            (host.hasPrefix("www.google.") && url.path == "/search") { return "Google" }
        return nil
    }
}

enum Engine: String, Codable, CaseIterable, Identifiable, Sendable {
    case google = "Google"
    case wikipedia = "Wikipedia"
    case hackerNews = "Hacker News"

    var id: String { rawValue }

    func link(_ query: String) -> URL {
        let q = Address.query(query)
        switch self {
        case .google: return URL(string: "https://www.google.com/search?q=\(q)")!
        case .wikipedia: return URL(string: "https://en.wikipedia.org/wiki/Special:Search?search=\(q)")!
        case .hackerNews: return URL(string: "https://hn.algolia.com/?query=\(q)&type=story")!
        }
    }

    func endpoint(_ query: String) -> URL? {
        let q = Address.query(query)
        switch self {
        case .google: return nil
        case .wikipedia: return URL(string: "https://en.wikipedia.org/w/rest.php/v1/search/page?q=\(q)&limit=10")
        case .hackerNews: return URL(string: "https://hn.algolia.com/api/v1/search?query=\(q)&tags=story&hitsPerPage=10")
        }
    }
}

enum Destination: Equatable, Sendable {
    case page(URL)
    case search(String, Engine)

    var url: URL {
        switch self {
        case .page(let url): url
        case .search(let text, let engine): engine.link(text)
        }
    }

    var label: String {
        switch self {
        case .page(let url): url.host ?? "Website"
        case .search(let text, _): text
        }
    }

    var externalName: String? {
        switch self {
        case .page(let url): Address.externalSite(url)
        case .search(_, .google): "Google"
        case .search: nil
        }
    }
}
