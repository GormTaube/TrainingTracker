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
/// The menu slides in from the right over the whole screen while the header's menu icon
/// morphs into the close icon (and back on close).
struct RootView: View {
    @State private var screen: AppScreen = .today
    /// The menu is on screen (also while it slides out).
    @State private var menuShown = false
    /// Drives the slide and the icon morph.
    @State private var menuOpen = false

    private static let slideIn = Animation.spring(response: 0.5, dampingFraction: 0.86)
    private static let slideOut = Animation.timingCurve(0.45, 0, 0.25, 1, duration: 0.38)

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topTrailing) {
                current
                    .environment(\.openMenu, openMenu)
                    .environment(\.showScreen, { screen = $0 })

                if menuShown {
                    AppMenu(current: screen) { picked in
                        if let picked { screen = picked }
                        closeMenu()
                    }
                    .offset(x: menuOpen ? 0 : proxy.size.width + proxy.safeAreaInsets.trailing)
                    .zIndex(1)

                    // One icon on top of both: menu (ink) → close (paper), in step with the slide.
                    Button(action: closeMenu) {
                        MenuMorphIcon(open: menuOpen)
                            .foregroundStyle(menuOpen ? Theme.paper : Theme.ink)
                            .frame(width: 40, height: 40)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close menu")
                    .padding(.top, 64 - Theme.safeTop)
                    .padding(.trailing, Theme.margin)
                    .zIndex(2)
                }
            }
        }
    }

    private func openMenu() {
        menuShown = true
        DispatchQueue.main.async {
            withAnimation(Self.slideIn) { menuOpen = true }
        }
    }

    private func closeMenu() {
        withAnimation(Self.slideOut) {
            menuOpen = false
        } completion: {
            menuShown = false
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
            // The close icon is RootView's morphing icon, drawn on top of this header.
            ScreenHeader(title: "", lineColor: Theme.paper) {
                Color.clear.frame(width: 40, height: 40)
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

/// The Figma menu icon (three 2 pt lines, the middle one shorter) that folds into the close
/// icon: the outer lines meet in the middle and turn 45°, the middle one shrinks away.
struct MenuMorphIcon: View {
    var open: Bool

    var body: some View {
        ZStack {
            bar(width: 32, y: open ? 0 : -10, angle: open ? 45 : 0, stretch: open ? 1.15 : 1)
            bar(width: 24, y: 0, angle: 0, stretch: open ? 0 : 1)
                .offset(x: 4)
                .opacity(open ? 0 : 1)
            bar(width: 32, y: open ? 0 : 10, angle: open ? -45 : 0, stretch: open ? 1.15 : 1)
        }
        .frame(width: 40, height: 40)
    }

    private func bar(width: CGFloat, y: CGFloat, angle: Double, stretch: CGFloat) -> some View {
        Capsule()
            .frame(width: width, height: 2)
            .scaleEffect(x: stretch, y: 1, anchor: width == 24 ? .trailing : .center)
            .rotationEffect(.degrees(angle))
            .offset(y: y)
    }
}
