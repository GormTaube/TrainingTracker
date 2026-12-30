import SwiftUI
import SwiftData

/// What was picked from the ready-made list: one of the plan's own workouts, or a ready-made one.
enum ReadyMadePick {
    case planned(PlanWorkout)
    case ready(ReadyMadeWorkout)
}

/// The ready-made workouts (Gorm, 30 Dec), on the charcoal sheet. Your plan's workouts first, then
/// the common ones by kind. Tap one to see its exercises and the button that uses it.
/// Drawn by Claude; not yet redrawn by Gorm.
struct ReadyMadeList: View {
    /// The current plan's workouts, when starting one; empty when adding to a plan.
    var planned: [PlanWorkout] = []
    /// "Start this workout" or "Add to plan".
    let action: String
    var onPick: (ReadyMadePick) -> Void

    @State private var open: String?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !planned.isEmpty {
                        label("Your plan")
                        ForEach(planned) { workout in
                            row(id: "plan \(workout.order)", name: workout.name,
                                lines: workout.orderedItems.map { PlanLine(item: $0) },
                                sets: workout.setCount, proxy) { onPick(.planned(workout)) }
                        }
                        Color.clear.frame(height: 24)
                    }
                    ForEach(ReadyMadeWorkout.sections) { section in
                        label(section.name)
                        ForEach(section.workouts) { workout in
                            row(id: workout.name, name: workout.name,
                                lines: workout.items.map { PlanLine(template: $0) },
                                sets: workout.setCount, proxy) { onPick(.ready(workout)) }
                        }
                        Color.clear.frame(height: 24)
                    }
                }
                .padding(.top, 36)
            }
            .scrollFade()
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).type(.rounded(12)).opacity(0.6).padding(.bottom, 10)
    }

    /// 52 pt row: Mono 16 name, "5 exercises, 14 sets" under it, the groups' dots at the right.
    /// Open: the exercises and a 48 pt pill, while the other rows dim.
    private func row(id: String, name: String, lines: [PlanLine], sets: Int, _ proxy: ScrollViewProxy,
                     use: @escaping () -> Void) -> some View {
        let isOpen = open == id
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(CardMotion.open) { open = isOpen ? nil : id }
                guard !isOpen else { return }
                // Only as far as it takes to show all of it.
                DispatchQueue.main.async {
                    withAnimation(CardMotion.open) { proxy.scrollTo(id) }
                }
            } label: {
                HStack(spacing: 4) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(name).type(.mono(16))
                        Text("\(lines.count) \(lines.count == 1 ? "exercise" : "exercises"), \(sets) sets")
                            .type(.rounded(12))
                    }
                    Spacer(minLength: 8)
                    ForEach(groups(lines), id: \.self) { GroupDot(group: $0) }
                }
                .frame(height: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(isOpen ? "Hides the exercises" : "Shows the exercises")

            if isOpen {
                VStack(alignment: .leading, spacing: 24) {
                    PlanLines(lines: lines)
                        .padding(.horizontal, -16)
                    Button(action, action: use)
                        .buttonStyle(PillButtonStyle(background: Theme.paper, foreground: Theme.charcoal))
                }
                .padding(.top, 12)
                .padding(.bottom, 32)
                .transition(.opacity)
            }
        }
        .id(id)
        .opacity(open == nil || isOpen ? 1 : 0.4)
    }

    private func groups(_ lines: [PlanLine]) -> [String] {
        var names: [String] = []
        for line in lines {
            if let name = line.group, !names.contains(name) { names.append(name) }
        }
        return Array(names.prefix(4))
    }
}

/// "Add workout" on a plan: the same charcoal sheet as Add exercise, with the ready-made workouts
/// and "Make your own" at the bottom, which opens an empty workout as before.
struct AddWorkoutSheet: View {
    @Binding var isPresented: Bool
    var onPick: (ReadyMadeWorkout) -> Void
    /// Called once the sheet has gone.
    var onOwn: () -> Void

    @State private var shown = false

    /// The Add exercise sheet's top edge.
    private static let top: CGFloat = 132

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                Theme.background.opacity(shown ? 0.7 : 0)
                    .onTapGesture { close() }
                sheet
                    .frame(width: proxy.size.width, height: proxy.size.height - Self.top, alignment: .topLeading)
                    .background(alignment: .top) {
                        RoundedRectangle(cornerRadius: 40)
                            .fill(Theme.charcoal)
                            .frame(height: proxy.size.height - Self.top + 60)
                    }
                    .offset(y: Self.top)
                    .offset(y: shown ? 0 : 900)
                    .cardShadow(shown)
            }
        }
        .ignoresSafeArea()
        .onAppear { withAnimation(CardMotion.open) { shown = true } }
    }

    private var sheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text("Add workout").type(.mono(16))
                Spacer(minLength: 8)
                IconButton(.close, label: "Close") { close() }
                    .padding(.trailing, -12)
            }
            .frame(height: 16)
            .padding(.top, 32)
            .buildIn(0, shown: shown)

            ReadyMadeList(action: "Add to plan") { pick in
                if case .ready(let workout) = pick { onPick(workout) }
                close()
            }
            .buildIn(1, shown: shown)

            Button("Make your own") { close(then: onOwn) }
                .buttonStyle(PillButtonStyle(foreground: Theme.paper, outlined: true))
                .padding(.top, 8)
                .padding(.bottom, 32)
                .buildIn(2, shown: shown)
        }
        .padding(.horizontal, 32)
        .foregroundStyle(Theme.paper)
    }

    private func close(then action: (() -> Void)? = nil) {
        withAnimation(CardMotion.close) { shown = false } completion: {
            isPresented = false
            action?()
        }
    }
}
