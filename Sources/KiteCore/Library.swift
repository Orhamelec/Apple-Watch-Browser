import Foundation

enum ReadingSize: String, Codable, CaseIterable, Identifiable {
    case compact = "Compact"
    case standard = "Standard"
    case large = "Large"

    var id: String { rawValue }
}

enum ImagePolicy: String, Codable, CaseIterable, Identifiable {
    case tap = "Tap to load"
    case automatic = "Automatic"
    case off = "Off"

    var id: String { rawValue }
}

struct Preferences: Codable, Equatable {
    var engine = Engine.google
    var size = ReadingSize.standard
    var images = ImagePolicy.tap
    var haptics = true
}

struct Favorite: Codable, Equatable, Identifiable {
    var id = UUID()
    var title: String
    var url: URL

    static let defaults = [
        ("Google", "https://www.google.com/"),
        ("Wikipedia", "https://en.wikipedia.org/"),
        ("YouTube", "https://www.youtube.com/"),
        ("Reddit", "https://www.reddit.com/"),
        ("GitHub", "https://github.com/trending"),
        ("News", "https://news.google.com/")
    ].map { Favorite(title: $0.0, url: URL(string: $0.1)!) }
}

struct Visit: Identifiable, Codable, Equatable {
    let url: URL
    let title: String
    let date: Date
    var id: URL { url }
}

enum FavoriteError: String, Error {
    case duplicate = "Already saved. Edit the existing favorite."
    case full = "Remove a favorite to make space for another."
}

struct Library: Codable, Equatable {
    var preferences = Preferences()
    private(set) var favorites = Favorite.defaults
    private(set) var visits = [Visit]()
    private(set) var searches = [String]()

    mutating func save(_ favorite: Favorite) throws {
        guard Address.isAllowed(favorite.url) else { throw BrowserError.address }
        var item = favorite
        let name = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        item.title = name.isEmpty ? item.url.host ?? "Page" : String(name.prefix(64))
        guard !favorites.contains(where: { $0.url == item.url && $0.id != item.id }) else {
            throw FavoriteError.duplicate
        }
        if let index = favorites.firstIndex(where: { $0.id == item.id }) {
            favorites[index] = item
        } else {
            guard favorites.count < 40 else { throw FavoriteError.full }
            favorites.append(item)
        }
    }

    mutating func remove(_ item: Favorite) {
        favorites.removeAll { $0.id == item.id }
    }

    mutating func move(_ item: Favorite, by offset: Int) {
        guard let index = favorites.firstIndex(where: { $0.id == item.id }),
              favorites.indices.contains(index + offset) else { return }
        favorites.insert(favorites.remove(at: index), at: index + offset)
    }

    mutating func record(_ article: Article) {
        visits.removeAll { $0.url == article.url }
        visits.insert(Visit(url: article.url, title: article.title, date: Date()), at: 0)
        visits = Array(visits.prefix(80))
    }

    mutating func record(_ query: String) {
        searches.removeAll { $0.caseInsensitiveCompare(query) == .orderedSame }
        searches.insert(query, at: 0)
        searches = Array(searches.prefix(25))
    }

    mutating func delete(_ visit: Visit) { visits.removeAll { $0.id == visit.id } }
    mutating func delete(_ term: String) { searches.removeAll { $0 == term } }
    mutating func clearSearches() { searches.removeAll() }
    mutating func clearHistory() { visits.removeAll(); clearSearches() }

    func suggestions(for text: String, includeHistory: Bool) -> [SiteLink] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        var candidates = favorites.map { SiteLink(title: $0.title, url: $0.url) }
        if includeHistory { candidates += visits.map { SiteLink(title: $0.title, url: $0.url) } }
        var seen = Set<URL>()
        return Array(candidates.filter {
            ($0.title.localizedCaseInsensitiveContains(query) ||
             $0.url.absoluteString.localizedCaseInsensitiveContains(query)) && seen.insert($0.url).inserted
        }.prefix(5))
    }
}

struct LibraryFile {
    let url: URL

    static var application: Self {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return Self(url: support.appendingPathComponent("Kite/Library.json"))
    }

    func load() throws -> Library {
        guard FileManager.default.fileExists(atPath: url.path) else { return Library() }
        return try JSONDecoder().decode(Library.self, from: Data(contentsOf: url))
    }

    func save(_ library: Library) throws {
        var directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        #if os(watchOS)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        #endif
        try JSONEncoder().encode(library).write(to: url, options: .atomic)
    }
}
