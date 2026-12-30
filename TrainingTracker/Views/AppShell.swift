import SwiftUI
import SwiftData

/// The screens reachable from the menu.
enum AppScreen: String, CaseIterable, Identifiable {
    case today = "Home"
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
    /// Home shows the running workout's page instead of its summary block.
    @State private var workoutOpen = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context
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
                    .environment(\.showScreen, { picked in
                        workoutOpen = false
                        screen = picked
                    })
                    .scaleEffect(menuOpen ? 0.92 : 1)
                    .opacity(menuOpen ? 0.6 : 1)

                if menuShown {
                    AppMenu(current: screen, onWorkout: {
                        screen = .today
                        workoutOpen = true
                        closeMenu()
                    }) { picked in
                        if let picked {
                            workoutOpen = false
                            screen = picked
                        }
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
        .onAppear { ExerciseLibrary.addIfEmpty(in: context) }
        // New weights from a scale or another app: at launch and each time the app comes back.
        .task(id: scenePhase) {
            if scenePhase == .active { await BodySync.shared.sync(in: context) }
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
        case .today: TodayView(workoutOpen: $workoutOpen)
        case .tracking: ProfileView()
        case .plan: PlanView()
        case .history: HistoryView()
        case .settings: SettingsView()
        }
    }
}

/// Full-screen charcoal menu (Gorm, 29 Dec: "01 Today - Start 1 - Menu" and "- Exercises Ongoing").
/// Workout isn't an entry any more: while one runs, its timer sits on top and opens it.
struct AppMenu: View {
    let current: AppScreen
    var onWorkout: () -> Void
    @Query(filter: #Predicate<Workout> { $0.isActive }) private var active: [Workout]
    /// Called with the picked screen, or nil when closed.
    var onClose: (AppScreen?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The close icon is RootView's morphing icon, drawn on top of this header.
            ScreenHeader(title: "", lineColor: Theme.paper) {
                Color.clear.frame(width: 40, height: 40)
            }

            // "Workout in progress" at y 136, the pill at y 168, a line at y 244.
            if let workout = active.first {
                Button(action: onWorkout) {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Workout in progress").type(.mono(16))
                        WorkoutPill(start: workout.startedAt ?? workout.date, onCharcoal: true)
                    }
                    .padding(.top, 15)
                    .padding(.bottom, 20)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Workout in progress, open it")
                Hairline(color: Theme.paper)
            }

            // 0.5 pt lines every 124 pt; Mono 32 names centred between them, 1 pt in from the
            // margin. With a workout on top the last entry has no line under it, and on shorter
            // phones the rows share the room there is.
            let screens = AppScreen.allCases
            ForEach(screens) { screen in
                Button { onClose(screen) } label: {
                    Text(screen.rawValue).type(.mono(32))
                        .padding(.leading, 1)
                        .frame(maxWidth: .infinity, minHeight: 56, maxHeight: 123.5, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if active.isEmpty || screen != screens.last {
                    Hairline(color: Theme.paper)
                }
            }
            if active.isEmpty { Spacer(minLength: 0) }
        }
        .foregroundStyle(Theme.paper)
        .padding(.horizontal, Theme.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.charcoal.padding(.trailing, -60).ignoresSafeArea())  // spare width past the right edge
    }
}

/// The running workout's timer across the page (Gorm, 29 Dec): 56 pt, Mono 32. The rest timer
/// while one is set, else the time since the workout started, in sage. Not a button itself.
struct WorkoutPill: View {
    let start: Date
    /// In the charcoal menu the pill is Base A with ink while the rest runs.
    var onCharcoal = false
    @Environment(RestTimer.self) private var timer

    var body: some View {
        let idle = !timer.isActive && !timer.timedOut
        let running: Color = onCharcoal ? Theme.paper : Theme.charcoal
        TimelineView(.animation(paused: !timer.isEnding)) { context in
            let accent = timer.timedOut
                || (timer.isEnding && TimerPill.flashOn(timer: timer, now: context.date))
            let fill: Color = accent ? Theme.accent : idle ? Theme.sage : running
            let text: Color = accent ? Theme.paper : (idle || onCharcoal) ? Theme.charcoal : Theme.paper
            Group {
                if idle { elapsed } else { TimerText(timer: timer) }
            }
            .type(.mono(32))
            .monospacedDigit()
            .foregroundStyle(text)
            .frame(maxWidth: .infinity, minHeight: 56, maxHeight: 56)
            .background(fill, in: Capsule())
            .animation(.easeOut(duration: timer.isEnding ? 0.06 : 0.18), value: fill)
        }
    }

    private var elapsed: some View {
        TimelineView(.periodic(from: start, by: 1)) { context in
            Text(Self.text(from: start, to: context.date))
        }
    }

    private static func text(from start: Date, to now: Date) -> String {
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
