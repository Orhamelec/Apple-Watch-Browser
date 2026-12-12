import Foundation
import Observation

enum LoadState: Equatable {
    case idle, loading, external
    case ready(Content)
    case failed(BrowserError)
}

struct Entry: Identifiable, Equatable {
    let id = UUID()
    var destination: Destination
    var state = LoadState.idle
    var position: Int?

    var title: String {
        if case .ready(.article(let article)) = state { return article.title }
        return destination.externalName ?? destination.label
    }
}

struct Tab: Identifiable {
    let id = UUID()
    private(set) var entries = [Entry]()
    private(set) var index = 0

    var current: Entry? { entries.isEmpty ? nil : entries[index] }
    var canGoBack: Bool { index > 0 }
    var canGoForward: Bool { index + 1 < entries.count }

    mutating func push(_ destination: Destination) {
        entries = Array(entries.prefix(index + 1).suffix(19))
        entries.append(Entry(destination: destination))
        index = entries.count - 1
        trimContent()
    }

    mutating func move(by offset: Int) {
        index += offset
        trimContent()
    }

    mutating func update(_ change: (inout Entry) -> Void) {
        guard !entries.isEmpty else { return }
        change(&entries[index])
    }

    private mutating func trimContent() {
        // Retain just the current page and immediate neighbors for instant back/forward.
        for i in entries.indices where abs(index - i) > 1 {
            if case .ready = entries[i].state { entries[i].state = .idle }
        }
    }
}

@MainActor
@Observable
final class Browser {
    static let tabLimit = 4

    private(set) var tabs = [Tab()]
    private(set) var selected = 0
    private var regularTabs: (tabs: [Tab], selected: Int)?
    var isPrivate: Bool { regularTabs != nil }
    var tab: Tab { tabs[selected] }
    var entry: Entry? { tab.current }
    var showingPage = false
    var storageIssue: String?

    var library: Library {
        didSet {
            guard library != oldValue, canSave else { return }
            do {
                try storage?.save(library)
            } catch {
                storageIssue = "Changes are in memory. Check watch storage and retry."
            }
        }
    }

    private let storage: LibraryFile?
    private let web: any PageLoading
    @ObservationIgnored private var canSave = true
    @ObservationIgnored private var task: Task<Void, Never>?

    init(storage: LibraryFile? = .application, web: any PageLoading = Web()) {
        self.storage = storage
        self.web = web
        do {
            library = try storage?.load() ?? Library()
        } catch {
            library = Library()
            canSave = false
            storageIssue = "Kite couldn’t read the library. Changes will last until you quit. Reopen to retry."
        }
    }

    func open(_ destination: Destination) {
        guard Address.isAllowed(destination.url) else {
            storageIssue = BrowserError.address.advice
            return
        }
        stop()
        if case .search(let query, _) = destination, !isPrivate { library.record(query) }
        tabs[selected].push(destination)
        resume()
    }

    func resume() {
        guard let entry else { showingPage = false; return }
        showingPage = true
        if entry.state == .idle || entry.state == .failed(.cancelled) { reload() }
    }

    func move(by offset: Int) {
        guard tab.entries.indices.contains(tab.index + offset) else { return }
        stop()
        tabs[selected].move(by: offset)
        resume()
    }

    func reload() {
        guard let entry else { return }
        stop()
        if entry.destination.externalName != nil {
            tabs[selected].update { $0.state = .external }
            return
        }
        tabs[selected].update { $0.state = .loading }
        task = Task { [weak self, web] in
            do {
                let content = try await web.load(entry.destination)
                guard let self, !Task.isCancelled, self.entry?.id == entry.id else { return }
                self.tabs[self.selected].update {
                    $0.state = .ready(content)
                    if case .article(let article) = content { $0.destination = .page(article.url) }
                }
                if case .article(let article) = content, !self.isPrivate {
                    self.library.record(article)
                }
            } catch {
                guard let self, !Task.isCancelled, self.entry?.id == entry.id else { return }
                self.tabs[self.selected].update { $0.state = .failed(BrowserError.from(error)) }
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        if entry?.state == .loading {
            tabs[selected].update { $0.state = .failed(.cancelled) }
        }
    }

    func rememberPosition(_ position: Int?, for id: UUID) {
        guard entry?.id == id, let position, entry?.position != position else { return }
        tabs[selected].update { $0.position = position }
    }

    func newTab() {
        guard tabs.count < Self.tabLimit else { return }
        stop()
        tabs.append(Tab())
        selected = tabs.count - 1
        showingPage = false
    }

    func select(_ id: UUID) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        if selected != index { stop() }
        selected = index
        resume()
    }

    func close(_ id: UUID) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        let wasSelected = selected == index
        if wasSelected { stop() }
        tabs.remove(at: index)
        if tabs.isEmpty { tabs = [Tab()] }
        if index < selected || selected == tabs.count { selected -= 1 }
        if wasSelected && showingPage { resume() }
    }

    func togglePrivate() {
        stop()
        if let saved = regularTabs {
            tabs = saved.tabs
            selected = saved.selected
            regularTabs = nil
        } else {
            regularTabs = (tabs, selected)
            tabs = [Tab()]
            selected = 0
        }
        showingPage = false
    }

    func clearBrowsingData() {
        stop()
        tabs = [Tab()]
        selected = 0
        regularTabs = nil
        showingPage = false
        library.clearHistory()
    }
}
