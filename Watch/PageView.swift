import SwiftUI

struct PageView: View {
    @Environment(Workspace.self) private var ui
    private var browser: Browser { ui.browser }

    var body: some View {
        Group {
            if let entry = browser.entry {
                page(entry).id(entry.id)
            }
        }
        .navigationTitle(browser.isPrivate ? "Private" : "Kite")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .bottomBar) {
                Button("Back", systemImage: "chevron.left") {
                    browser.move(by: -1)
                    ui.pulse(.click)
                }.labelStyle(.iconOnly).disabled(!browser.tab.canGoBack)
                Button("Forward", systemImage: "chevron.right") {
                    browser.move(by: 1)
                    ui.pulse(.click)
                }.labelStyle(.iconOnly).disabled(!browser.tab.canGoForward)
                Button("Page actions", systemImage: "ellipsis") { ui.panel = .tools }
                    .labelStyle(.iconOnly)
            }
        }
        .onChange(of: browser.entry?.state == .loading) {
            if case .failed(let error) = browser.entry?.state, error != .cancelled { ui.pulse(.failure) }
        }
    }

    @ViewBuilder
    private func page(_ entry: Entry) -> some View {
        switch entry.state {
        case .loading, .idle:
            ScrollView {
                VStack(spacing: 8) {
                    ProgressView().accessibilityLabel("Loading")
                    Text(entry.destination.url.host ?? "Loading")
                        .font(.caption).lineLimit(2)
                    Button("Stop", systemImage: "xmark") { browser.stop() }
                }
            }
        case .external:
            ScrollView {
                VStack(spacing: 8) {
                    Text(entry.destination.externalName ?? "Website")
                        .font(.headline)
                    if case .search(let term, _) = entry.destination {
                        Text(term).lineLimit(4)
                    }
                    Text("This site needs a full browser.")
                        .font(.caption).foregroundStyle(.secondary)
                    SystemActions(url: entry.destination.url)
                    if case .search(let term, let engine) = entry.destination {
                        SearchChoices(term: term, omitting: engine)
                    }
                }
            }
        case .failed(let error):
            ScrollView {
                VStack(spacing: 8) {
                    Image(systemName: error == .cancelled ? "pause.circle" : "exclamationmark.circle")
                        .font(.title2).foregroundStyle(ui.color)
                    Text(error.title).font(.headline)
                    Text(error.advice).font(.caption).foregroundStyle(.secondary)
                    Button("Reload", systemImage: "arrow.clockwise") { browser.reload() }
                    Button("Link options") { ui.panel = .share(entry.destination.url) }
                    if case .search(let term, let engine) = entry.destination {
                        SearchChoices(term: term, omitting: engine)
                    }
                }
                .multilineTextAlignment(.center)
            }
        case .ready(.results(let hits)):
            if case .search(let term, let engine) = entry.destination {
                ResultsView(term: term, engine: engine, hits: hits, entry: entry)
            }
        case .ready(.article(let article)):
            ArticleView(article: article, entry: entry)
        }
    }
}

private struct ResultsView: View {
    @Environment(Workspace.self) private var ui
    let term: String
    let engine: Engine
    let hits: [SearchHit]
    let entry: Entry

    var body: some View {
        ReadingScroll(entry: entry) {
            VStack(alignment: .leading, spacing: 3) {
                Text(engine == .wikipedia ? "Wikipedia · EN" : "HN Search · Algolia")
                    .font(.caption2).foregroundStyle(ui.color)
                Text(term).font(.headline).accessibilityAddTraits(.isHeader)
            }.id(-1)
            if hits.isEmpty {
                Text("No matches. Try a different search.").font(.callout)
            }
            ForEach(hits.indices, id: \.self) { index in
                let hit = hits[index]
                Button { ui.open(.page(hit.link.url)) } label: {
                    SiteRow(title: hit.link.title, detail: hit.detail, symbol: "arrow.up.right")
                }
                .buttonStyle(PressStyle())
                .accessibilityHint(hit.link.url.host ?? "Open link")
                .id(index)
            }
            Button("Edit search") { ui.search(term, engine: engine) }
            SearchChoices(term: term, omitting: engine)
        }
    }
}

private struct ArticleView: View {
    @Environment(Workspace.self) private var ui
    let article: Article
    let entry: Entry

    var body: some View {
        ReadingScroll(entry: entry) {
            VStack(alignment: .leading, spacing: 5) {
                Label(article.url.host ?? "Website", systemImage: "doc.plaintext")
                    .font(.caption2)
                    .foregroundStyle(ui.color)
                    .lineLimit(2)
                Text(article.title)
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
            }
            .id(-1)
            ForEach(article.blocks.indices, id: \.self) { index in
                let block = article.blocks[index]
                if !(index == 0 && block.style == .heading && block.text == article.title && block.links.isEmpty) {
                    ReadingBlock(block: block)
                        .id(index)
                }
            }
            if article.truncated {
                Text("Page shortened for Watch. Continue on iPhone for the rest.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Button("Link options", systemImage: "square.and.arrow.up") {
                ui.panel = .share(article.url)
            }
        }
    }
}

private struct ReadingScroll<Rows: View>: View {
    @Environment(Workspace.self) private var ui
    let entry: Entry
    let rows: Rows
    @State private var position: Int?

    init(entry: Entry, @ViewBuilder rows: () -> Rows) {
        self.entry = entry
        self.rows = rows()
        _position = State(initialValue: entry.position)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                rows
            }
            .scrollTargetLayout()
            .padding(.horizontal, 3)
            .padding(.bottom, 12)
        }
        .scrollPosition(id: $position, anchor: .top)
        .onChange(of: position) { ui.browser.rememberPosition(position, for: entry.id) }
    }
}

private struct ReadingBlock: View {
    @Environment(Workspace.self) private var ui
    let block: Block
    private var preferences: Preferences { ui.browser.library.preferences }

    private var textFont: Font {
        switch preferences.size {
        case .compact: .footnote
        case .standard: .body
        case .large: .title3
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if block.links.count != 1 || block.links.first?.title != block.text {
                content
            }
            if block.links.count == 1, let link = block.links.first {
                Button { ui.open(.page(link.url)) } label: {
                    SiteRow(title: link.title, detail: link.url.host ?? "", symbol: "arrow.up.right")
                }
                .buttonStyle(PressStyle())
            } else if block.links.count > 1 {
                Button { ui.panel = .links(block.links) } label: {
                    Label("\(block.links.count) links", systemImage: "link")
                        .font(.caption.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(ui.color.opacity(0.12), in: Capsule())
                        .foregroundStyle(ui.color)
                }
                .buttonStyle(PressStyle())
            }
        }
        .font(textFont)
        .lineSpacing(2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var content: some View {
        switch block.style {
        case .heading:
            Text(block.text).font(textFont.bold()).foregroundStyle(ui.color)
                .padding(.top, 4).accessibilityAddTraits(.isHeader)
        case .paragraph:
            if !block.text.isEmpty { Text(block.text) }
        case .item:
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("•").foregroundStyle(ui.color).accessibilityHidden(true)
                Text(block.text)
            }
        case .quote:
            Text(block.text)
                .italic()
                .padding(.leading, 9)
                .overlay(alignment: .leading) { Capsule().fill(ui.color).frame(width: 2) }
        case .image(let url):
            if preferences.images != .off {
                ReaderImage(url: url, alt: block.text, automatic: preferences.images == .automatic)
            }
        }
    }
}

struct LinksView: View {
    @Environment(Workspace.self) private var ui
    let links: [SiteLink]

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 6) {
                ForEach(links.indices, id: \.self) { index in
                    let link = links[index]
                    Button { ui.open(.page(link.url)) } label: {
                        SiteRow(title: link.title, detail: link.url.host ?? "", symbol: "arrow.up.right")
                    }
                    .buttonStyle(PressStyle())
                }
            }
        }
        .navigationTitle("Links")
    }
}
