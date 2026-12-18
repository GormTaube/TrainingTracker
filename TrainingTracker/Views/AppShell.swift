import SwiftUI

/// The screens reachable from the menu.
enum AppScreen: String, CaseIterable, Identifiable {
    case today = "Today"
    case profile = "Profile"
    case exercises = "Exercises"
    case history = "History"
    case settings = "Settings"

    var id: String { rawValue }
}

extension EnvironmentValues {
    /// Opens the full-screen app menu.
    @Entry var openMenu: () -> Void = {}
    /// Switches to another top-level screen.
    @Entry var showScreen: (AppScreen) -> Void = { _ in }
}

/// Shows one screen at a time; the menu replaces the old tab bar.
struct RootView: View {
    @State private var screen: AppScreen = .today
    @State private var menuOpen = false

    var body: some View {
        ZStack {
            current
                .environment(\.openMenu, {
                    withAnimation(.easeOut(duration: 0.2)) { menuOpen = true }
                })
                .environment(\.showScreen, { screen = $0 })

            if menuOpen {
                AppMenu(current: screen) { picked in
                    if let picked { screen = picked }
                    withAnimation(.easeOut(duration: 0.2)) { menuOpen = false }
                }
                .transition(.opacity)
                .zIndex(1)
            }
        }
    }

    @ViewBuilder private var current: some View {
        switch screen {
        case .today: TodayView()
        case .profile: ProfileView()
        case .exercises: ExercisesView()
        case .history: HistoryView()
        case .settings: SettingsView()
        }
    }
}

/// Full-screen charcoal menu (Figma "01 Today - Start 1 - Menu").
struct AppMenu: View {
    let current: AppScreen
    /// Called with the picked screen, or nil when closed.
    var onClose: (AppScreen?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(title: "", lineColor: Theme.paper) {
                IconButton(.close, label: "Close menu") { onClose(nil) }
            }

            // Figma: 0.5 pt lines every 124 pt from y 244; Mono 32 names centred
            // between them, 1 pt in from the margin.
            ForEach(Array(AppScreen.allCases.enumerated()), id: \.element) { index, screen in
                Button { onClose(screen) } label: {
                    Text(screen.rawValue)
                        .type(.mono(32))
                        .padding(.leading, 1)
                        .frame(maxWidth: .infinity,
                               minHeight: index == 0 ? 123 : 123.5,
                               maxHeight: index == 0 ? 123 : 123.5,
                               alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Hairline(color: Theme.paper)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.paper)
        .padding(.horizontal, Theme.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.charcoal.ignoresSafeArea())
        .figmaOverlay("menu")
    }
}
