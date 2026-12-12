import SwiftUI

struct FavoritesView: View {
    @Environment(Workspace.self) private var ui

    var body: some View {
        List {
            NavigationLink {
                FavoriteEditor()
            } label: {
                Label("Add favorite", systemImage: "plus")
            }
            ForEach(ui.browser.library.favorites) { favorite in
                NavigationLink {
                    FavoriteEditor(existing: favorite)
                } label: {
                    VStack(alignment: .leading) {
                        Text(favorite.title).lineLimit(2)
                        Text(favorite.url.host ?? "").font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Favorites")
    }
}

struct FavoriteEditor: View {
    @Environment(Workspace.self) private var ui
    @Environment(\.dismiss) private var dismiss
    let existing: Favorite?
    @State private var title: String
    @State private var address: String
    @State private var issue: String?
    @State private var confirming = false

    init(existing: Favorite? = nil, page: Entry? = nil) {
        self.existing = existing
        _title = State(initialValue: existing?.title ?? page?.title ?? "")
        _address = State(initialValue: existing?.url.absoluteString ?? page?.destination.url.absoluteString ?? "")
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 7) {
                TextField("Name", text: $title)
                TextField("Website", text: $address)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                if let issue {
                    Text(issue).font(.caption).foregroundStyle(.orange)
                }
                Button("Save", action: save)
                    .buttonStyle(.borderedProminent)
                    .disabled(address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if let existing,
                   let index = ui.browser.library.favorites.firstIndex(where: { $0.id == existing.id }) {
                    let count = ui.browser.library.favorites.count
                    Text("Position \(index + 1) of \(count)").font(.caption).foregroundStyle(.secondary)
                    HStack {
                        IconAction(name: "Move earlier", symbol: "arrow.up") {
                            ui.browser.library.move(existing, by: -1)
                            ui.pulse(.click)
                        }.disabled(index == 0)
                        IconAction(name: "Move later", symbol: "arrow.down") {
                            ui.browser.library.move(existing, by: 1)
                            ui.pulse(.click)
                        }.disabled(index == count - 1)
                    }
                    Button("Remove", role: .destructive) { confirming = true }
                        .alert("Remove favorite?", isPresented: $confirming) {
                            Button("Remove", role: .destructive) {
                                ui.browser.library.remove(existing)
                                ui.pulse(.success)
                                dismiss()
                            }
                            Button("Cancel", role: .cancel) {}
                        }
                }
            }
        }
        .navigationTitle(existing == nil ? "Add" : "Edit")
    }

    private func save() {
        do {
            let item = Favorite(id: existing?.id ?? UUID(), title: title, url: try Address.website(address))
            try ui.browser.library.save(item)
            ui.pulse(.success)
            dismiss()
        } catch let error as FavoriteError {
            issue = error.rawValue
        } catch {
            issue = BrowserError.from(error).advice
        }
    }
}

struct HistoryView: View {
    @Environment(Workspace.self) private var ui
    @State private var confirming = false
    private var library: Library { ui.browser.library }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 6) {
                if library.searches.isEmpty && library.visits.isEmpty {
                    Text("No history yet").foregroundStyle(.secondary)
                }
                if !library.searches.isEmpty {
                    SectionTitle("Searches")
                    ForEach(library.searches, id: \.self) { term in
                        HStack(spacing: 4) {
                            Button { ui.search(term) } label: {
                                SiteRow(title: term, detail: "", symbol: "magnifyingglass")
                            }.buttonStyle(PressStyle())
                            removeButton("Delete search \(term)") { ui.browser.library.delete(term) }
                        }
                    }
                    Button("Clear searches", role: .destructive) { confirming = true }
                        .alert("Clear all searches?", isPresented: $confirming) {
                            Button("Clear", role: .destructive) { ui.browser.library.clearSearches() }
                            Button("Cancel", role: .cancel) {}
                        }
                }
                if !library.visits.isEmpty {
                    SectionTitle("Websites")
                    ForEach(library.visits) { visit in
                        HStack(spacing: 4) {
                            Button { ui.open(.page(visit.url)) } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(visit.title).font(.callout).lineLimit(2).foregroundStyle(.primary)
                                    Text(visit.url.host ?? "").lineLimit(1)
                                    Text(visit.date, format: .relative(presentation: .named))
                                }
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(8)
                                .background(Color.ink, in: RoundedRectangle(cornerRadius: 14))
                            }.buttonStyle(PressStyle())
                            removeButton("Delete visit to \(visit.title)") { ui.browser.library.delete(visit) }
                        }
                    }
                }
            }
        }
        .navigationTitle("History")
    }

    private func removeButton(_ label: String, action: @escaping () -> Void) -> some View {
        IconAction(name: label, symbol: "trash", color: .red, action: action).frame(width: 44)
    }
}

struct TabsView: View {
    @Environment(Workspace.self) private var ui
    private var browser: Browser { ui.browser }

    var body: some View {
        ScrollView {
            VStack(spacing: 7) {
                if browser.tabs.count < Browser.tabLimit {
                    Button {
                        browser.newTab()
                        ui.panel = nil
                        ui.pulse(.click)
                    } label: {
                        Label("New tab", systemImage: "plus")
                    }
                }
                ForEach(browser.tabs) { tab in
                    HStack(spacing: 4) {
                        Button {
                            browser.select(tab.id)
                            ui.panel = nil
                        } label: {
                            SiteRow(title: tab.current?.title ?? "Home",
                                    detail: tab.current?.destination.url.host ?? "",
                                    symbol: tab.id == browser.tab.id ? "checkmark.circle.fill" : "square")
                        }
                        .buttonStyle(PressStyle())
                        IconAction(name: "Close \(tab.current?.title ?? "tab")", symbol: "xmark", color: .secondary) {
                            browser.close(tab.id)
                            ui.pulse(.click)
                        }.frame(width: 44)
                    }
                }
                Button {
                    browser.togglePrivate()
                    ui.panel = nil
                    ui.pulse(.click)
                } label: {
                    Label(browser.isPrivate ? "End private" : "Go private", systemImage: "lock.fill")
                }
                .tint(Color.lilac)
                Text(browser.isPrivate ? "Ending closes every private tab." : "Private tabs leave no search or page history in Kite.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
        .navigationTitle(browser.isPrivate ? "Private" : "Tabs")
    }
}
