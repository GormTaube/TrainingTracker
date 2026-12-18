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

/// Full-screen charcoal menu.
struct AppMenu: View {
    let current: AppScreen
    /// Called with the picked screen, or nil when closed.
    var onClose: (AppScreen?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Same geometry as ScreenHeader: hairline at y 120, rows 124 pt apart.
            VStack(spacing: 14) {
                HStack {
                    Spacer()
                    Button { onClose(nil) } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 28, weight: .ultraLight))
                            .padding(.trailing, 6)
                            .frame(width: 44, height: 44, alignment: .trailing)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close menu")
                }
                .frame(height: 44)
                Hairline(color: Theme.paper)
            }
            .padding(.top, 2)

            ForEach(AppScreen.allCases) { screen in
                Button { onClose(screen) } label: {
                    Text(screen.rawValue)
                        .font(Theme.title)
                        .padding(.leading, 2)
                        .frame(maxWidth: .infinity, minHeight: 123, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Hairline(color: Theme.paper.opacity(0.5))
            }
            Spacer()
        }
        .foregroundStyle(Theme.paper)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.charcoal.ignoresSafeArea())
    }
}
