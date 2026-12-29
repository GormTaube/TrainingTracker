import SwiftUI
import SwiftData

/// The screens reachable from the menu.
enum AppScreen: String, CaseIterable, Identifiable {
    case today = "Workout"
    case tracking = "Tracking"
    case plan = "Plan"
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
    @AppStorage("welcomeSeen") private var welcomeSeen = false
    @State private var showWelcome = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context
    @Query(sort: \Workout.date, order: .reverse) private var anyWorkout: [Workout]
    /// The menu is on screen (also while it slides out).
    @State private var menuShown = false
    /// Drives the slide and the icon morph.
    @State private var menuOpen = false

    /// Critically damped: no overshoot, so the menu never pulls away from the right edge.
    private static let slideIn = Animation.spring(response: 0.5, dampingFraction: 1)
    private static let slideOut = Animation.timingCurve(0.45, 0, 0.25, 1, duration: 0.38)

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topTrailing) {
                // Base A shows around the page while it recedes.
                Theme.background.ignoresSafeArea()

                // The page steps back to 92 % and fades a little as the menu slides over it.
                // Pages run to the bottom edge themselves (bottom pills sit 16 pt above it, as in
                // Figma). Ignoring the bottom inset here as well keeps that stable: without it the
                // pill jumped up by the home-indicator inset when the menu started to open.
                current
                    .ignoresSafeArea(.container, edges: .bottom)
                    .environment(\.openMenu, openMenu)
                    .environment(\.showScreen, { screen = $0 })
                    .scaleEffect(menuOpen ? 0.92 : 1)
                    .opacity(menuOpen ? 0.6 : 1)

                if menuShown {
                    AppMenu(current: screen) { picked in
                        if let picked { screen = picked }
                        closeMenu()
                    }
                    // The cards' large soft shadow, cast to the left from the menu's edge.
                    .shadow(color: .black.opacity(0.18), radius: 14, x: -18, y: 0)
                    .shadow(color: .black.opacity(0.08), radius: 40, x: -40, y: 0)
                    .offset(x: menuOpen ? 0 : proxy.size.width + proxy.safeAreaInsets.trailing + 80)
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
        // The whole shell runs to the bottom edge, menu or not, so no page ever sees the
        // home-indicator inset come and go (the Start new / Log set pills jumped when the menu
        // was added or removed). Pages keep their own 16 pt gap to the edge, as in Figma.
        .ignoresSafeArea(.container, edges: .bottom)
        .preference(key: MenuOpenKey.self, value: menuOpen)
        // First run (Gorm, 28 Dec): the splash grows into the welcome page. The page sits under
        // the splash in the splash's own layout, so the splash fading out shows the same picture;
        // then the hares and WERKS move up and the three ways in rise.
        // Decided once at launch, so an import running inside it doesn't pull it away.
        .overlay {
            if showWelcome {
                WelcomeView { choice in
                    welcomeSeen = true
                    switch choice {
                    case .plan: screen = .plan
                    case .start:
                        screen = .today
                        StartRequest.pending = true
                    case .imported, .look: screen = .today
                    }
                    withAnimation(.easeOut(duration: 0.35)) { showWelcome = false }
                }
                .transition(.opacity)
                .zIndex(3)
            }
        }
        // New weights from a scale or another app: at launch and each time the app comes back.
        .task(id: scenePhase) {
            if scenePhase == .active { await BodySync.shared.sync(in: context) }
        }
        .onAppear {
            guard !welcomeSeen else { return }
            if !anyWorkout.isEmpty { welcomeSeen = true; return }
            showWelcome = true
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
        case .tracking: ProfileView()
        case .plan: PlanView()
        case .history: HistoryView()
        case .settings: SettingsView()
        }
    }
}

/// Full-screen charcoal menu (Figma "01 Today - Start 1 - Menu").
struct AppMenu: View {
    let current: AppScreen
    @Query(filter: #Predicate<Workout> { $0.isActive }) private var active: [Workout]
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
                    label(for: screen)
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
        .background(Theme.charcoal.padding(.trailing, -60).ignoresSafeArea())  // spare width past the right edge
        .figmaOverlay("menu")
    }

    /// While a workout runs (Gorm 28 Dec, option A): "Workout" like every other entry, with the
    /// elapsed time in a small sage pill on the right, the rest timer's shape and colour.
    @ViewBuilder private func label(for screen: AppScreen) -> some View {
        if screen == .today, let workout = active.first {
            let start = workout.startedAt ?? workout.date
            HStack(spacing: 0) {
                Text(screen.rawValue).type(.mono(32))
                Spacer(minLength: 8)
                TimelineView(.periodic(from: start, by: 1)) { context in
                    Text(Self.elapsed(from: start, to: context.date))
                        .type(.mono(16))
                        .monospacedDigit()
                        .foregroundStyle(Theme.ink)
                        .frame(width: 128, height: 48)
                        .background(Theme.sage, in: Capsule())
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Workout, in progress")
        } else {
            Text(screen.rawValue).type(.mono(32))
        }
    }

    private static func elapsed(from start: Date, to now: Date) -> String {
        let s = max(0, Int(now.timeIntervalSince(start)))
        return String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
    }
}

/// The Figma menu icon (three 2 pt lines, the middle one shorter) that folds into the close
/// icon: the outer lines meet in the middle and turn 45°, the middle one shrinks away. The
/// top line is two pieces, so the close icon gets its cut where the "\\" line passes under "/".
struct MenuMorphIcon: View {
    var open: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Top line → "\\": x 4–20 + 20–36 closed; 1.6–16.5 and 19–38.4 open (the gap is the cut).
            ZStack(alignment: .topLeading) {
                piece(x: open ? 1.6 : 4, width: open ? 14.9 : 16, leading: true, trailing: open)
                piece(x: open ? 19 : 20, width: open ? 19.4 : 16, leading: false, trailing: true)
            }
            .frame(width: 40, height: 2, alignment: .topLeading)
            .rotationEffect(.degrees(open ? 45 : 0))
            .offset(y: open ? 19 : 9)

            // Middle line shrinks to the right.
            piece(x: 12, width: 24, leading: true, trailing: true)
                .scaleEffect(x: open ? 0.001 : 1, y: 1, anchor: .trailing)
                .opacity(open ? 0 : 1)
                .frame(width: 40, height: 2, alignment: .topLeading)
                .offset(y: 19)

            // Bottom line → "/".
            piece(x: open ? 1.6 : 4, width: open ? 36.8 : 32, leading: true, trailing: true)
                .frame(width: 40, height: 2, alignment: .topLeading)
                .rotationEffect(.degrees(open ? -45 : 0))
                .offset(y: open ? 19 : 29)
        }
        .frame(width: 40, height: 40, alignment: .topLeading)
    }

    /// A 2 pt line from x to x + width, with rounded ends where asked.
    private func piece(x: CGFloat, width: CGFloat, leading: Bool, trailing: Bool) -> some View {
        UnevenRoundedRectangle(topLeadingRadius: leading ? 1 : 0, bottomLeadingRadius: leading ? 1 : 0,
                               bottomTrailingRadius: trailing ? 1 : 0, topTrailingRadius: trailing ? 1 : 0)
            .frame(width: width, height: 2)
            .offset(x: x)
    }
}

/// First-run page (Gorm, 28 Dec: "Splash grows into welcome"). Starts as the splash: hares
/// 324 × 404 at (35, 202), WERKS Mono 16 at (64, 616). Then the hares shrink to half at the top
/// left, WERKS doubles to Mono 32 under them with the tagline, and the line, the two InfoRows and
/// Start a workout rise in one after another. All other parts are the Workout page's.
struct WelcomeView: View {
    enum Choice { case imported, plan, start, look }
    var onDone: (Choice) -> Void

    @Query private var workouts: [Workout]
    @State private var grown = false
    @State private var rows = false

    var body: some View {
        NavigationStack {
            ZStack(alignment: .topLeading) {
                Theme.background
                Image("hares")
                    .resizable()
                    .renderingMode(.template)
                    .frame(width: grown ? 162 : 324, height: grown ? 202 : 404)
                    .offset(x: grown ? 8 : 35, y: grown ? 76 : 202)
                VStack(alignment: .leading, spacing: grown ? 12 : 4) {
                    Text("WERKS").type(.mono(16))
                        .scaleEffect(grown ? 2 : 1, anchor: .topLeading)
                        .frame(height: grown ? 32 : 16, alignment: .topLeading)
                    Text("Labor omnia vincit").type(.rounded(12))
                }
                .offset(x: grown ? 16 : 64, y: grown ? 304 : 616)

                Group {
                    IconButton(.close, label: "Close") { onDone(.look) }
                        .offset(x: 337, y: 64)
                        .rise(0, rows)
                    Hairline()
                        .frame(width: 361)
                        .offset(x: 16, y: 376)
                        .rise(0, rows)
                    Text("Log your sets, follow a plan and see what you lift grow.")
                        .type(.rounded(16))
                        .frame(width: 361, alignment: .leading)
                        .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                        .offset(x: 16, y: 400)
                        .rise(1, rows)
                    NavigationLink {
                        // Back from Import: with workouts in, the welcome has done its job.
                        ImportView()
                            .onDisappear { if !workouts.isEmpty { onDone(.imported) } }
                    } label: {
                        InfoRow(label: "Have a history?", value: "Import training data",
                                detail: "FitNotes 2 workouts and body tracker, CSV-format")
                    }
                    .buttonStyle(.plain)
                    .frame(width: 361)
                    .offset(x: 16, y: 472)
                    .rise(2, rows)
                    Button { onDone(.plan) } label: {
                        InfoRow(label: "Want a program?", value: "Set up a plan",
                                detail: "Pick a split and WERKS sets your starting weights")
                    }
                    .buttonStyle(.plain)
                    .frame(width: 361)
                    .offset(x: 16, y: 576)
                    .rise(3, rows)
                    Button("Start a workout") { onDone(.start) }
                        .buttonStyle(PillButtonStyle())
                        .frame(width: 361)
                        .offset(x: 16, y: 788)
                        .rise(4, rows)
                }
            }
            .foregroundStyle(Theme.ink)
            .frame(width: 393, height: 852, alignment: .topLeading)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background)
            .ignoresSafeArea()
            .toolbar(.hidden, for: .navigationBar)
            .task {
                // The splash stays 1.2 s and fades for 0.4 s; then grow.
                try? await Task.sleep(for: .seconds(1.7))
                withAnimation(.spring(response: 0.9, dampingFraction: 0.88)) { grown = true }
                try? await Task.sleep(for: .seconds(0.45))
                rows = true
            }
        }
    }
}

private extension View {
    /// Rises 24 pt and fades in, staggered 0.08 s per step.
    func rise(_ step: Int, _ shown: Bool) -> some View {
        opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 24)
            .animation(.spring(response: 0.6, dampingFraction: 0.86).delay(Double(step) * 0.08), value: shown)
    }
}
