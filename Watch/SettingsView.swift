import SwiftUI

struct SettingsView: View {
    @Environment(Workspace.self) private var ui
    @State private var confirming = false

    var body: some View {
        @Bindable var browser = ui.browser
        List {
            Section {
                Picker("Search", selection: $browser.library.preferences.engine) {
                    ForEach(Engine.allCases) { engine in
                        Text(engine.rawValue).tag(engine)
                    }
                }
            } footer: {
                Text("Google uses a system link. Wikipedia and Hacker News show results here.")
            }
            Section {
                Picker("Text size", selection: $browser.library.preferences.size) {
                    ForEach(ReadingSize.allCases) { size in
                        Text(size.rawValue).tag(size)
                    }
                }
                Picker("Images", selection: $browser.library.preferences.images) {
                    ForEach(ImagePolicy.allCases) { policy in
                        Text(policy.rawValue).tag(policy)
                    }
                }
                Toggle("Haptics", isOn: $browser.library.preferences.haptics)
            } footer: {
                Text("Images may contact other sites. Tap to load gives you control.")
            }
            Section {
                Button("Clear browsing data", role: .destructive) { confirming = true }
                    .alert("Clear browsing data?", isPresented: $confirming) {
                        Button("Clear", role: .destructive) {
                            browser.clearBrowsingData()
                            ui.panel = nil
                            ui.pulse(.success)
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("This closes all tabs and deletes visits and searches. Favorites and settings are kept.")
                    }
            }
            NavigationLink("About Kite") {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionTitle("Reader")
                        Text("Kite reads text, links and selected images from public HTTPS pages. Use a system link for video, forms or interactive sites.")
                        SectionTitle("Privacy")
                        Text("Kite keeps history and favorites on this watch. Sites you contact see your requests. Sharing or opening a link can save it outside Kite.")
                        SectionTitle("Credits")
                        Text("Search by Wikipedia and HN Search by Algolia. HTML parsed with SwiftSoup.")
                        NavigationLink("SwiftSoup license") {
                            ScrollView {
                                Text(license)
                                    .font(.caption2)
                            }.navigationTitle("License")
                        }
                    }.font(.caption)
                }
                .navigationTitle("About")
            }
        }
        .navigationTitle("Settings")
    }

    private var license: String {
        guard let url = Bundle.main.url(forResource: "SwiftSoup", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return "See the SwiftSoup repository." }
        return text
    }
}
