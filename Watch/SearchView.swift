import SwiftUI

struct SearchView: View {
    @Environment(Workspace.self) private var ui
    let engine: Engine
    @State private var text: String

    init(engine: Engine, initial: String) {
        self.engine = engine
        _text = State(initialValue: initial)
    }

    private var query: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var library: Library { ui.browser.library }
    private var recent: [String] {
        guard !ui.browser.isPrivate else { return [] }
        return Array(library.searches.filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) }.prefix(5))
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 7) {
                TextField("Search or URL", text: $text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                if query.isEmpty {
                    Text(engine == .google ? "Google via system link" : "\(engine.rawValue) on Watch")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else {
                    actions
                }

                let matches = library.suggestions(for: query, includeHistory: !ui.browser.isPrivate)
                if !matches.isEmpty {
                    SectionTitle("On this watch")
                    ForEach(matches, id: \.url) { link in
                        Button { ui.open(.page(link.url)) } label: {
                            SiteRow(title: link.title, detail: link.url.host ?? "")
                        }
                        .buttonStyle(PressStyle())
                    }
                }
                if !recent.isEmpty {
                    SectionTitle("Recent searches")
                    ForEach(recent, id: \.self) { term in
                        Button { text = term } label: {
                            SiteRow(title: term, detail: "", symbol: "clock.arrow.circlepath")
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityHint("Fill search field")
                    }
                }
            }
        }
        .navigationTitle("Search")
        .toolbarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var actions: some View {
        let target = Result { try Address.interpret(query, engine: engine) }
        switch target {
        case .success(.page(let url)):
            Button { ui.open(.page(url)) } label: {
                Label("Open site", systemImage: "arrow.up.right")
            }
            .buttonStyle(.borderedProminent)
            Text(url.host ?? "").font(.caption).foregroundStyle(.secondary)
            Button("Search instead") { ui.open(.search(query, engine)) }
        case .success(.search):
            SearchChoices(term: query, primary: engine)
        case .failure(let error):
            let issue = (error as? BrowserError) ?? .address
            Text(issue.title).font(.headline)
            Text(issue.advice).font(.caption).foregroundStyle(.secondary)
            if query.lowercased().hasPrefix("http://"),
               let secure = try? Address.website("https://" + query.dropFirst(7)) {
                Button("Try HTTPS") { ui.open(.page(secure)) }
            }
        }
    }
}

struct SearchChoices: View {
    @Environment(Workspace.self) private var ui
    let term: String
    var primary: Engine? = nil
    var omitting: Engine? = nil

    var body: some View {
        if let primary {
            Button { ui.open(.search(term, primary)) } label: {
                Label(primary.rawValue, systemImage: primary == .google ? "arrow.up.right" : "magnifyingglass")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .buttonStyle(.borderedProminent)
            if primary == .google {
                Text("System link or iPhone")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
        SectionTitle(primary == .google || omitting == .google ? "Search on Watch" : "Other sources")
        ForEach(Engine.allCases.filter { $0 != primary && $0 != omitting }) { engine in
            Button { ui.open(.search(term, engine)) } label: {
                SiteRow(title: engine.rawValue, detail: engine == .google ? "System link" : "",
                        symbol: engine == .google ? "arrow.up.right" : "magnifyingglass")
            }
            .buttonStyle(PressStyle())
        }
    }
}
