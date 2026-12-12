import SwiftUI

struct PageTools: View {
    @Environment(Workspace.self) private var ui
    private var browser: Browser { ui.browser }

    var body: some View {
        List {
            if let entry = browser.entry {
                let url = entry.destination.url
                if entry.state == .loading {
                    Button("Stop", systemImage: "xmark.circle") { browser.stop(); ui.panel = nil }
                } else if entry.state != .external {
                    Button("Reload", systemImage: "arrow.clockwise") { browser.reload(); ui.panel = nil }
                }
                Button("Address", systemImage: "magnifyingglass") {
                    switch entry.destination {
                    case .search(let text, let engine): ui.search(text, engine: engine)
                    case .page: ui.search(url.absoluteString)
                    }
                }
                if case .ready(.article(let article)) = entry.state {
                    let links = article.blocks.flatMap(\.links)
                    if !links.isEmpty {
                        NavigationLink {
                            LinksView(links: links)
                        } label: {
                            Label("Page links", systemImage: "link")
                        }
                    }
                }
                if !browser.isPrivate {
                    let existing = browser.library.favorites.first { $0.url == url }
                    NavigationLink {
                        FavoriteEditor(existing: existing, page: entry)
                    } label: {
                        Label(existing == nil ? "Favorite" : "Edit favorite", systemImage: existing == nil ? "star" : "star.fill")
                    }
                }
                NavigationLink {
                    ShareView(url: url)
                } label: {
                    Label("Link options", systemImage: "square.and.arrow.up")
                }
            }
            NavigationLink {
                TabsView()
            } label: {
                Label("Tabs", systemImage: "square.on.square")
            }
            NavigationLink {
                SettingsView()
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
            Button("Home", systemImage: "house") {
                ui.panel = nil
                browser.showingPage = false
            }
        }
        .navigationTitle("Page")
    }
}

struct ShareView: View {
    let url: URL

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text(url.absoluteString).font(.caption2).foregroundStyle(.secondary).lineLimit(4)
                SystemActions(url: url)
            }
        }
        .navigationTitle("Link")
    }
}

struct SystemActions: View {
    @Environment(Workspace.self) private var ui
    @Environment(\.openURL) private var openURL
    @State private var attempted = false
    @State private var handingOff = false
    let url: URL

    private var activityType: String {
        (Bundle.main.bundleIdentifier ?? "org.example.Kite") + ".continue"
    }

    var body: some View {
        Button("Open link", systemImage: "arrow.up.right.square") {
            attempted = true
            if #available(watchOS 26.0, *) {
                openURL(url, prefersInApp: true)
            } else {
                openURL(url)
            }
        }
        .buttonStyle(.borderedProminent)
        if attempted {
            Text("Still here? This watch may have no handler for this link. Try sharing it.")
                .font(.caption2).foregroundStyle(.secondary)
        }
        if !ui.browser.isPrivate {
            Button(handingOff ? "End Handoff" : "On iPhone", systemImage: "iphone") {
                handingOff.toggle()
                ui.pulse(.click)
            }
            .userActivity(activityType, isActive: handingOff) { activity in
                activity.title = url.host
                activity.webpageURL = url
                activity.isEligibleForHandoff = true
                activity.isEligibleForSearch = false
                activity.isEligibleForPublicIndexing = false
                activity.isEligibleForPrediction = false
            }
            if handingOff {
                Text("Keep this open. Look for Handoff at the bottom of the App Switcher on your nearby iPhone.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        ShareLink(item: url) { Label("Share link", systemImage: "square.and.arrow.up") }
        if ui.browser.isPrivate {
            Text("Opening or sharing a link can save it outside Kite.")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }
}
