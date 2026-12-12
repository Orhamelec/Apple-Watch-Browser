import SwiftUI

struct HomeView: View {
    @Environment(Workspace.self) private var ui
    @Environment(\.dynamicTypeSize) private var typeSize

    private var browser: Browser { ui.browser }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 9) {
                Button { ui.search() } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "magnifyingglass").foregroundStyle(ui.color)
                        Text("Search or URL")
                            .font(.system(.body, design: .rounded, weight: .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(ui.color.opacity(0.12), in: Capsule())
                    .overlay(Capsule().strokeBorder(ui.color.opacity(0.4), lineWidth: 1))
                }
                .buttonStyle(PressStyle())
                .accessibilityHint("Use the watch keyboard or dictation")

                if let entry = browser.entry {
                    Button { browser.resume() } label: {
                        SiteRow(title: entry.title, detail: "Resume", symbol: "arrow.uturn.forward")
                    }
                    .buttonStyle(PressStyle())
                }

                let columns = typeSize >= .xxLarge ? 2 : 3
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: columns), spacing: 7) {
                    ForEach(browser.library.favorites) { favorite in
                        Button { activate(favorite) } label: {
                            VStack(spacing: 3) {
                                ShortcutMark(site: favorite)
                                Text(favorite.title)
                                    .font(.system(.caption2, design: .rounded, weight: .medium))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.72)
                            }
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityLabel(favorite.title)
                        .accessibilityHint(hint(for: favorite))
                    }
                }
                .padding(.vertical, 2)

                HStack(spacing: 5) {
                    IconAction(name: "Tabs and private browsing", symbol: browser.isPrivate ? "lock.fill" : "square.on.square") {
                        ui.panel = .tabs
                    }
                    IconAction(name: "Edit favorites", symbol: "star") { ui.panel = .favorites }
                    if !browser.isPrivate {
                        IconAction(name: "History", symbol: "clock") { ui.panel = .history }
                    }
                    IconAction(name: "Settings", symbol: "gearshape") { ui.panel = .settings }
                }
                if browser.isPrivate {
                    Button("End private session") {
                        browser.togglePrivate()
                        ui.pulse(.click)
                    }
                } else {
                    recent
                }
            }
            .padding(.horizontal, 2)
            .padding(.bottom, 12)
        }
        .navigationTitle(browser.isPrivate ? "Private" : "Kite")
    }

    @ViewBuilder
    private var recent: some View {
        if !browser.library.searches.isEmpty {
            SectionTitle("Recent searches")
            ForEach(browser.library.searches.prefix(3), id: \.self) { term in
                Button { ui.search(term) } label: {
                    SiteRow(title: term, detail: "", symbol: "magnifyingglass")
                }
                .buttonStyle(PressStyle())
            }
        }
        if !browser.library.visits.isEmpty {
            SectionTitle("Recently read")
            ForEach(browser.library.visits.prefix(4)) { visit in
                Button { ui.open(.page(visit.url)) } label: {
                    SiteRow(title: visit.title, detail: visit.url.host ?? "")
                }
                .buttonStyle(PressStyle())
            }
        }
    }

    private func activate(_ item: Favorite) {
        if let engine = item.searchEngine { ui.search(engine: engine) }
        else { ui.open(.page(item.url)) }
    }

    private func hint(for item: Favorite) -> String {
        if let engine = item.searchEngine { return "Search \(engine.rawValue)" }
        return Address.externalSite(item.url) == nil ? "Open in Reader" : "System link options"
    }
}

private extension Favorite {
    var searchEngine: Engine? {
        switch url.absoluteString {
        case "https://www.google.com/": .google
        case "https://en.wikipedia.org/": .wikipedia
        default: nil
        }
    }
}

private struct ShortcutMark: View {
    let site: Favorite

    var body: some View {
        Group {
            switch site.url.host {
            case "www.google.com":
                Text("G").font(.system(size: 23, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.blue).badgeTile(.white)
            case "en.wikipedia.org":
                Text("W").font(.system(size: 24, weight: .medium, design: .serif))
                    .foregroundStyle(Color.black).badgeTile(Color(white: 0.93))
            case "www.youtube.com":
                Image(systemName: "play.fill").badgeTile(Color(red: 0.91, green: 0.10, blue: 0.20))
            case "www.reddit.com":
                Image(systemName: "ellipsis.bubble.fill").badgeTile(Color(red: 1, green: 0.32, blue: 0.10))
            case "github.com":
                Image(systemName: "chevron.left.forwardslash.chevron.right").badgeTile(Color(white: 0.20))
            case "news.google.com":
                Image(systemName: "newspaper.fill").badgeTile(Color(red: 0.19, green: 0.45, blue: 0.93))
            default:
                Text(String(site.title.prefix(1)).uppercased())
                    .font(.system(size: 21, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.lagoon).badgeTile(Color.lagoon.opacity(0.18))
            }
        }
        .font(.system(size: 18, weight: .semibold))
        .foregroundStyle(.white)
        .accessibilityHidden(true)
    }
}

private extension View {
    func badgeTile(_ color: Color) -> some View {
        frame(width: 38, height: 38)
            .background(color, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}
