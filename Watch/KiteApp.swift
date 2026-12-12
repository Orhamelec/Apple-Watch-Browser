import SwiftUI
import WatchKit
import Observation

@main
struct KiteApp: App {
    @State private var workspace = Workspace()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(workspace)
                .tint(workspace.color)
        }
    }
}

enum Panel: Identifiable, Hashable {
    case search(Engine, String)
    case favorites, history, tabs, settings, tools
    case links([SiteLink])
    case share(URL)

    var id: Self { self }
}

@Observable @MainActor
final class Workspace {
    let browser = Browser()
    var panel: Panel?
    var color: Color { browser.isPrivate ? .lilac : .lagoon }

    func search(_ text: String = "", engine: Engine? = nil) {
        panel = .search(engine ?? browser.library.preferences.engine, text)
    }

    func open(_ destination: Destination) {
        panel = nil
        browser.open(destination)
        pulse(.click)
    }

    func pulse(_ type: WKHapticType) {
        if browser.library.preferences.haptics { WKInterfaceDevice.current().play(type) }
    }
}

private struct RootView: View {
    @Environment(Workspace.self) private var ui
    @Environment(\.scenePhase) private var phase

    var body: some View {
        @Bindable var ui = ui
        @Bindable var browser = ui.browser
        NavigationStack {
            HomeView()
                .navigationDestination(isPresented: $browser.showingPage) {
                    PageView()
                }
        }
        .privacySensitive()
        .sheet(item: $ui.panel) { panel in
            NavigationStack {
                panelContent(panel)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close", systemImage: "xmark") { ui.panel = nil }
                                .labelStyle(.iconOnly)
                        }
                    }
            }
            .privacySensitive()
        }
        .alert("Kite", isPresented: Binding(
            get: { browser.storageIssue != nil },
            set: { if !$0 { browser.storageIssue = nil } }
        )) {
            Button("OK") { browser.storageIssue = nil }
        } message: {
            Text(browser.storageIssue ?? "")
        }
        .onChange(of: browser.showingPage) {
            if !browser.showingPage { browser.stop() }
        }
        .onChange(of: phase) {
            if phase == .background { browser.stop() }
        }
    }

    @ViewBuilder
    private func panelContent(_ panel: Panel) -> some View {
        switch panel {
        case .search(let engine, let text): SearchView(engine: engine, initial: text)
        case .favorites: FavoritesView()
        case .history: HistoryView()
        case .tabs: TabsView()
        case .settings: SettingsView()
        case .tools: PageTools()
        case .links(let links): LinksView(links: links)
        case .share(let url): ShareView(url: url)
        }
    }
}

extension Color {
    static let lagoon = Color(red: 0.39, green: 0.94, blue: 0.82)
    static let lilac = Color(red: 0.80, green: 0.70, blue: 1)
    static let ink = Color(red: 0.08, green: 0.11, blue: 0.13)
}

struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.68 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

struct SectionTitle: View {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 5)
            .accessibilityAddTraits(.isHeader)
    }
}

struct SiteRow: View {
    let title: String
    let detail: String
    var symbol = "globe"

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .foregroundStyle(Color.accentColor)
                .imageScale(.small)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.medium)).lineLimit(2)
                if !detail.isEmpty {
                    Text(detail).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(minHeight: 44)
        .background(Color.ink, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .contentShape(Rectangle())
    }
}

struct IconAction: View {
    @Environment(\.isEnabled) private var enabled
    let name: String
    let symbol: String
    var color: Color = .accentColor
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(color)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color.ink, in: Capsule())
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(name)
    }
}
