import SwiftUI
import SwiftData

/// Which exercise the logger is open for.
struct LogTarget: Hashable {
    let exercise: Exercise
    let variant: Variant?
}

// MARK: - Between START and FINISH

/// The running workout: each exercise with its sets, a + button to add one,
/// and the rest timer pill. End workout is in the timer card.
struct ActiveWorkoutView: View {
    @Bindable var workout: Workout
    /// Called off before anything was added: back to Home, nothing kept.
    var onCancel: () -> Void
    var onFinish: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(RestTimer.self) private var restTimer
    @State private var showPicker = false
    /// The add-exercise sheet that opened with the workout, before anything was picked.
    @State private var starting = false
    /// Ready-made workouts are offered while the workout is empty as the sheet opens.
    @State private var offersReady = false
    @State private var picked: LogTarget?
    @State private var logging: LogTarget?
    @State private var showTimer = false
    @State private var confirmFinish = false
    @State private var showEnd = false
    @State private var endStyle: EndWorkoutCard.Style = .fromCircle
    /// Workouts that already opened the add-exercise list on start.
    @MainActor static var pickerShown: Set<PersistentIdentifier> = []
    @State private var swipedGroup: ExerciseGroup.Key?
    /// The exercise being swapped for today, while the add-exercise sheet picks its stand-in.
    @State private var swapping: ExerciseGroup?
    @State private var pickingGym = false
    /// The exercise lifted with a long press, and where the finger is (Gorm, 30 Dec).
    @State private var dragging: ExerciseGroup.Key?
    @State private var dragPoint: CGPoint = .zero
    @State private var dragOrder: [ExerciseGroup.Key] = []
    @State private var listTop: CGFloat = 0
    /// Letting go of a lifted row isn't a tap on it.
    @State private var justDropped = false
    private let liftHeight: CGFloat = 64
    @AppStorage(GymStore.listKey) private var gymsData = Data()
    @Query(filter: #Predicate<Plan> { $0.isCurrent }) private var plans: [Plan]

    var body: some View {
        let start = workout.startedAt ?? workout.date
        // Figma "02 Today - Workout 3": the menu stays in the header during a workout; the timer
        // pill sits under it (x 201, y 132), next to Started (y 136) and the elapsed time (y 156).
        ZStack {
        ZStack(alignment: .bottomTrailing) {
            VStack(alignment: .leading, spacing: 0) {
                ScreenHeader(title: "Workout")

                HStack(alignment: .top, spacing: 0) {
                    // Tap Started / the elapsed time: the end card (Gorm, 21 Dec).
                    VStack(alignment: .leading, spacing: 4) {
                    Button { endStyle = .duration; showEnd = true } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Started \(start.formatted(date: .omitted, time: .shortened))")
                                .type(.rounded(16))
                                .lineLimit(1)
                            Text(start, style: .timer)
                                .type(.mono(16))
                                .monospacedDigit()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("End the workout")
                    // The gym under the time (only with gyms): tap it to change it (Gorm, 29 Dec).
                    if !gyms.isEmpty {
                        Button { pickingGym = true } label: {
                            HStack(spacing: 4) {
                                Text(workout.gymName ?? "No gym").type(.rounded(12)).truncationMode(.tail)
                                IconView(.chevronDown, size: 16).frame(height: 12)
                            }
                            .padding(.bottom, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.bottom, -12)
                        .accessibilityLabel("Gym: \(workout.gymName ?? "none")")
                        .accessibilityHint("Change gym")
                    }
                    }
                    .padding(.top, 4)
                    Spacer(minLength: 0)
                    TimerPill { showTimer = true }
                        .opacity(showTimer ? 0 : 1)
                }
                .padding(.top, 12)
                .padding(.bottom, 12)
                Hairline()

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        let groups = workout.groups
                        // Swapped for this gym when the plan workout started (Gorm, 27 Dec).
                        if let note = workout.gymSwapNote {
                            HStack(alignment: .top, spacing: 8) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Not at \(workout.gymName ?? "this gym"), swapped:").type(.rounded(12))
                                    Text(note).paragraph(.rounded(12)).lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 8)
                                IconButton(.close, size: 24, label: "Dismiss") {
                                    withAnimation(CardMotion.open) { workout.gymSwapNote = nil }
                                }
                            }
                            .padding(.vertical, 16)
                            Hairline()
                        }
                        if groups.isEmpty {
                            Text("Tap + to add an exercise.")
                                .type(.rounded(16))
                                .foregroundStyle(Theme.secondaryInk)
                                .padding(.vertical, 24)
                        }
                        VStack(alignment: .leading, spacing: 0) {
                        ForEach(inOrder(groups)) { group in
                            exerciseRow(group, all: groups)
                            Hairline()
                        }
                        }
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("workoutList")).minY } action: { listTop = $0 }
                    }
                    .padding(.bottom, 120)
                }
                .scrollFade()
                .scrollDisabled(dragging != nil)
            }
            .padding(.horizontal, Theme.margin)
            .coordinateSpace(name: "workoutList")
            .overlay(alignment: .topLeading) { liftedRow }
            .sensoryFeedback(.impact, trigger: dragging) { _, new in new != nil }

            // Figma: 80 pt circle at x 297, y 756 with a 40 pt plus.
            Button {
                offersReady = workout.sets.isEmpty && workout.entries.isEmpty
                showPicker = true
            } label: {
                IconView(.plus)
                    .foregroundStyle(Theme.paper)
                    .frame(width: 80, height: 80)
                    .background(Theme.charcoal, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add exercise")
            .padding(.trailing, Theme.margin)
            .padding(.bottom, Theme.bottomInset)

            // Sketch "1 Workout - End pill": 80 pt Accent circle with an X at x 16, y 756.
            Button { endStyle = .fromCircle; showEnd = true } label: {
                IconView(.close)
                    .foregroundStyle(Theme.paper)
                    .frame(width: 80, height: 80)
                    .background(Theme.accent, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("End workout")
            .opacity(showEnd && endStyle == .fromCircle ? 0 : 1)
            .padding(.leading, Theme.margin)
            .padding(.bottom, Theme.bottomInset)
            .frame(maxWidth: .infinity, alignment: .bottomLeading)
        }
        .ignoresSafeArea(edges: .bottom)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .figmaOverlay("workout")
        // Going "deeper": the logger slides in from the right and pushes the list to the left.
        .pushedBack(logging != nil)

        if let target = logging {
            ExerciseLogView(workout: workout, exercise: target.exercise, variant: target.variant,
                            onEndWorkout: {
                                logging = nil
                                onFinish()
                            },
                            onBack: { withAnimation(CardMotion.push) { logging = nil } },
                            onNext: { next in withAnimation(CardMotion.push) { logging = next } })
                .id(target)
                .edgeSwipeBack { withAnimation(CardMotion.push) { logging = nil } }
                .pushedIn()
                .zIndex(1)
        }
        }
        .toolbar(.hidden, for: .navigationBar)
        .ignoresSafeArea(.keyboard)
        .overlay {
            if showPicker {
                AddExerciseSheet(isPresented: $showPicker, fromButton: true) { exercise, variant in
                    starting = false
                    // Stays in the workout even if no set gets logged (left out of the summary).
                    workout.add(exercise, variant: variant, in: context)
                    try? context.save()
                    picked = LogTarget(exercise: exercise, variant: variant)
                } onClosed: {
                    // Open the logger once the picker has gone.
                    if let picked { withAnimation(CardMotion.push) { logging = picked } }
                    picked = nil
                }
                .cancelling(starting ? onCancel : nil)
                .offering(offered) { pick in
                    starting = false
                    switch pick {
                    case .planned(let planned): workout.fill(from: planned, in: context)
                    case .ready(let ready): workout.fill(from: ready, in: context)
                    }
                    try? context.save()
                }
            }
        }
        .overlay {
            if let group = swapping {
                AddExerciseSheet(isPresented: Binding(get: { swapping != nil },
                                                      set: { if !$0 { swapping = nil } })) { exercise, variant in
                    withAnimation(.snappy(duration: 0.3)) {
                        workout.swap(group.exercise, variant: group.variant, to: exercise, variant: variant,
                                     in: context)
                    }
                    try? context.save()
                } onClosed: {}
                .swapping(group.exercise)
            }
        }
        .overlay {
            if pickingGym {
                ChoiceCard(title: "Where are you?",
                           options: gyms.map { gym in ChoiceCard.Option(title: gym.name) { pick(gym) } }
                               + [ChoiceCard.Option(title: "No gym") { pick(nil) }],
                           subtitle: "Uses that gym's plates and exercises") {
                    pickingGym = false
                }
            }
        }
        .overlay {
            if showTimer {
                TimerOverlay(isPresented: $showTimer, pillTop: 132)
            }
            if showEnd {
                EndWorkoutCard(isPresented: $showEnd, style: endStyle, start: start,
                               setCount: workout.sets.filter(\.isDone).count,
                               gymName: workout.gymName, onEnd: onFinish,
                               onDiscard: { confirmFinish = true })
            }
            if confirmFinish {
                let count = workout.sets.filter(\.isDone).count
                ConfirmCard(title: "Discard workout",
                            message: "The \(count) logged \(count == 1 ? "set is" : "sets are") deleted. Nothing is saved to History or Apple Health.",
                            action: "Discard") {
                    confirmFinish = false
                    restTimer.stop()
                    context.delete(workout)
                    try? context.save()
                } onCancel: { confirmFinish = false }
            }
        }
        .onAppear {
            // Right after START, go straight to choosing an exercise.
            // Only the first time this workout is shown: coming back from the menu (which builds
            // the page again) lands on the workout, not on the add-exercise list.
            let id = workout.persistentModelID
            if workout.sets.isEmpty && workout.entries.isEmpty && !Self.pickerShown.contains(id) {
                Self.pickerShown.insert(id)
                starting = true
                offersReady = true
                showPicker = true
            }
        }
    }

    /// The plan's own workouts for the top of the ready-made list; nil when it isn't offered.
    private var offered: [PlanWorkout]? {
        guard offersReady else { return nil }
        guard let plan = plans.first else { return [] }
        return plan.orderedWorkouts.filter { !$0.items.isEmpty }
    }

    /// One exercise: tap to open, swipe for Swap and Delete, long press to move.
    private func exerciseRow(_ group: ExerciseGroup, all groups: [ExerciseGroup]) -> some View {
        Button {
            if dragging != nil || justDropped { return }
            if swipedGroup != nil {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { swipedGroup = nil }
                return
            }
            withAnimation(CardMotion.push) {
                logging = LogTarget(exercise: group.exercise, variant: group.variant)
            }
        } label: {
            // Swipe the title row left: Swap it for today (the plan stays), or take
            // it (and its sets) out of the workout (sketch "14 Workout - Swipe").
            WorkoutGroupBlock(group: group, workout: workout,
                              swipe: .init(open: $swipedGroup, onSwap: { swapping = group },
                                           onDelete: { withAnimation(.snappy(duration: 0.3)) { remove(group) } }),
                              titleOnly: dragging != nil)
                .frame(height: dragging == nil ? nil : liftHeight - 1, alignment: .top)
                .clipped()
        }
        .buttonStyle(.plain)
        .opacity(dragging == group.id ? 0 : 1)
        .simultaneousGesture(lift(group.id, all: groups.map(\.id)))
    }

    /// The list as it stands under the finger while a row is lifted.
    private func inOrder(_ groups: [ExerciseGroup]) -> [ExerciseGroup] {
        guard dragging != nil else { return groups }
        return dragOrder.compactMap { key in groups.first { $0.id == key } }
    }

    /// Long press lifts an exercise: every row folds to its name, and the others make room as it
    /// moves. The plan's own order stays.
    private func lift(_ id: ExerciseGroup.Key, all: [ExerciseGroup.Key]) -> some Gesture {
        LongPressGesture(minimumDuration: 0.45)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named("workoutList")))
            .onChanged { value in
                guard case .second(true, let drag) = value, all.count > 1 else { return }
                if let drag { dragPoint = drag.location }
                if dragging == nil {
                    guard drag != nil else { return }
                    withAnimation(CardMotion.open) {
                        swipedGroup = nil
                        dragOrder = all
                        dragging = id
                    }
                }
                guard dragging == id, let from = dragOrder.firstIndex(of: id) else { return }
                let to = min(max(Int((dragPoint.y - listTop) / liftHeight), 0), dragOrder.count - 1)
                if to != from {
                    withAnimation(CardMotion.open) { dragOrder.insert(dragOrder.remove(at: from), at: to) }
                }
            }
            .onEnded { _ in
                guard dragging == id else { return }
                justDropped = true
                withAnimation(CardMotion.open) {
                    workout.reorder(dragOrder, in: context)
                    dragging = nil
                }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(300))
                    justDropped = false
                }
            }
    }

    /// The lifted exercise as a pill under the finger, as in the plan.
    @ViewBuilder private var liftedRow: some View {
        if let id = dragging, let group = workout.groups.first(where: { $0.id == id }) {
            HStack(spacing: 12) {
                GroupDot(group: group.exercise.category?.name)
                Text(group.shown.base.uppercased()).type(.mono(16)).truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .frame(height: 44)
            .background(Capsule().fill(Theme.background))
            .cardOutline(cornerRadius: 22)
            .shadow(color: .black.opacity(0.16), radius: 16, y: 10)
            .padding(.horizontal, Theme.margin)
            .offset(y: dragPoint.y - 22)
            .allowsHitTesting(false)
        }
    }

    private var gyms: [Gym] { (try? JSONDecoder().decode([Gym].self, from: gymsData)) ?? [] }

    private func pick(_ gym: Gym?) {
        pickingGym = false
        let planned = plans.first?.orderedWorkouts.first { $0.name == workout.planWorkoutName }
        withAnimation(.snappy(duration: 0.3)) { workout.changeGym(to: gym, plan: planned, in: context) }
    }
}

/// One exercise in the workout list: name, trend arrow and its sets.
/// Figma: name 16 pt under the line, first set 16 pt under the name, sets 56 pt apart,
/// 16 pt under the last set to the next line.
struct WorkoutGroupBlock: View {
    let group: ExerciseGroup
    let workout: Workout
    var depth: Namespace.ID? = nil
    var isSource = true
    /// Swap and Delete behind the title row (workout list only).
    var swipe: GroupSwipe? = nil
    /// Just the name, while the exercises are being moved.
    var titleOnly = false

    struct GroupSwipe {
        var open: Binding<ExerciseGroup.ID?>
        var onSwap: () -> Void
        var onDelete: () -> Void
    }

    var body: some View {
        let record = group.recordSet(in: workout)
        // 24 pt from the title row to the first set (Gorm, 20 Dec: a bit more room under the name).
        VStack(alignment: .leading, spacing: 24) {
            // The arrow says the row opens the exercise (Gorm, 20 Dec: no trend arrows).
            titleRow
                .matched("title-\(group.title)", in: depth, isSource: isSource)
            // Planned sets (aim or last time) stay in the logger until they're logged; an exercise
            // with nothing logged yet shows its title only.
            let done = group.sets.filter(\.isDone)
            if !done.isEmpty && !titleOnly {
                VStack(alignment: .leading, spacing: 24) {
                    ForEach(Array(done.enumerated()), id: \.element.persistentModelID) { index, set in
                        SetLine(number: workingSetNumber(index, in: done), set: set, columns: .workout,
                                isRecord: set.persistentModelID == record?.persistentModelID) {
                            // Speech bubble = comment, picture icon = images (Gorm, 29 Dec).
                            HStack(spacing: 8) {
                                if set.notePhoto != nil {
                                    IconView(.image, size: 24).accessibilityLabel("Has a picture")
                                }
                                if !set.notes.isEmpty {
                                    IconView(.comment, size: 24).accessibilityLabel("Has a note")
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(.top, 15.5)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var plainTitleRow: some View {
        let note = workout.note(for: group.exercise, variant: group.variant)
        return ExerciseTitleRow(title: group.shown.base, category: group.exercise.category?.name,
                                lines: group.shown.detail.map { [$0] } ?? []) {
            HStack(spacing: 8) {
                if note?.photo != nil { IconView(.image, size: 24).accessibilityLabel("Has a picture") }
                if note?.text.isEmpty == false { IconView(.comment, size: 24).accessibilityLabel("Has a note") }
                IconView(.arrowRight, size: 24)
            }
        }
    }

    @ViewBuilder private var titleRow: some View {
        if let swipe {
            plainTitleRow.swipeActions(id: group.id, open: swipe.open, onSwap: swipe.onSwap, onDelete: swipe.onDelete)
        } else {
            plainTitleRow
        }
    }
}

/// Exercise name in Mono 16 capitals, equipment and variant in Rounded 12 under it (Gorm, 30 Dec).
struct TwoLineName: View {
    let name: ExerciseName
    init(_ name: ExerciseName) { self.name = name }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name.base.uppercased()).type(.mono(16)).truncationMode(.tail)
            if let detail = name.detail { Text(detail).type(.rounded(12)).truncationMode(.tail) }
        }
    }
}

/// Colour dot at x 18 and the exercise name in Mono 16 capitals at x 42; trailing icon on the
/// right. Lines in Rounded 12 under the name, 8 pt apart. `floats`: they take no room of their own
/// (the logger keeps its rows where they are).
struct ExerciseTitleRow<Trailing: View>: View {
    let title: String
    let category: String?
    var lines: [String] = []
    var floats = false
    @ViewBuilder var trailing: Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                GroupDot(group: category)
                    .padding(.leading, 2)
                Text(title.uppercased())
                    .type(.mono(16))
                    .padding(.leading, 12)
                Spacer(minLength: 8)
                trailing
            }
            if !floats { under }
        }
        .overlay(alignment: .bottomLeading) {
            if floats {
                Color.clear.frame(height: 0).overlay(alignment: .topLeading) { under.padding(.top, 6) }
            }
        }
    }

    @ViewBuilder private var under: some View {
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(line).type(.rounded(12)).truncationMode(.tail)
                }
            }
            .padding(.leading, 26)
            .padding(.trailing, 48)
        }
    }
}

struct TrendArrow: View {
    let trend: Trend
    var size: CGFloat = 24

    var body: some View {
        IconView(icon, size: size)
            .rotationEffect(trend == .down ? .degrees(90) : .zero)
            .accessibilityLabel(label)
    }

    private var icon: AppIcon {
        switch trend {
        case .up, .down: .arrowUpRight
        case .same: .arrowRight
        }
    }

    private var label: String {
        switch trend {
        case .up: "Heavier than last time"
        case .same: "Same as last time"
        case .down: "Lighter than last time"
        }
    }
}

/// Where each part of a set line sits, in points from the content's left edge (Figma x − 16).
/// The workout list and the logger differ by a point or two in the Figma file.
struct SetColumns {
    /// Right edge of the set number.
    var numberRight: CGFloat
    var starX: CGFloat
    var starTop: CGFloat
    /// Right edge of the first big number (weight).
    var firstRight: CGFloat
    /// Right edge of the second big number (reps).
    var secondRight: CGFloat
    /// Gap between a big number and its unit.
    var unitGap: CGFloat = 4

    /// "02 Today - Workout 2": number ends at x 24, star at (42, +4), weight ends at 187, reps at 260.
    static let workout = SetColumns(numberRight: 8, starX: 26, starTop: 4, firstRight: 171, secondRight: 244)
    /// "02 Today - Workout 1 - Exercis": number ends at x 21, star at (42, 0), weight ends at 186, reps at 259.
    static let logger = SetColumns(numberRight: 5, starX: 26, starTop: 0, firstRight: 170, secondRight: 243)
}

/// One set, 32 pt high: number, record star, then the big numbers with small units.
/// Sets not logged yet are faded.
/// The number of the set at `index` counting working sets only.
/// (Outside SetLine: a static on the generic type can't infer `Trailing`.)
func workingSetNumber(_ index: Int, in sets: [SetEntry]) -> Int {
    sets.prefix(index).filter { !$0.isWarmup }.count + 1
}

struct SetLine<Trailing: View>: View {
    let number: Int
    let set: SetEntry
    var columns: SetColumns
    let isRecord: Bool
    @ViewBuilder var trailing: Trailing

    var body: some View {
        let values = self.values
        ZStack(alignment: .topLeading) {
            // Warm-up sets show W and leave the working sets numbered 1, 2, 3.
            if set.isWarmup {
                // Wider than the number column (it was squeezed to a "V"): starts at the margin.
                Text("W")
                    .type(.rounded(12))
                    .foregroundStyle(Theme.ink)
                    .fixedSize()
            } else {
                Text("\(number)")
                    .type(.rounded(12))
                    .foregroundStyle(Theme.ink)
                    .fixedSize()
                    .endingAt(columns.numberRight)
            }
            if isRecord {
                IconView(.star, size: 24)
                    .accessibilityLabel("Record")
                    .at(columns.starX, columns.starTop)
            }
            if let first = values.first {
                BigValue(value: first.value, unit: first.unit, right: columns.firstRight, gap: columns.unitGap)
            }
            if values.count > 1 {
                BigValue(value: values[1].value, unit: values[1].unit, right: columns.secondRight, gap: columns.unitGap)
            }
            trailing
                .trailing(0)
        }
        .frame(maxWidth: .infinity, minHeight: 32, maxHeight: 32, alignment: .topLeading)
        .opacity(set.isDone ? 1 : 0.4)
    }

    /// Up to two numbers with units, in the order weight/distance, then reps/time.
    private var values: [(value: String, unit: String)] {
        let kind = set.exercise?.kind ?? .weightReps
        var result: [(value: String, unit: String)] = []
        if kind.usesWeight { result.append((set.weightKg.oneDecimal, "kg")) }
        if kind.usesDistance { result.append((set.distanceMeters.clean, "m")) }
        if kind.usesReps { result.append(("\(set.reps)", "reps")) }
        if kind.usesTime { result.append((set.seconds.minutesSeconds, "min")) }
        return result
    }
}

extension SetLine where Trailing == EmptyView {
    init(number: Int, set: SetEntry, columns: SetColumns, isRecord: Bool) {
        self.init(number: number, set: set, columns: columns, isRecord: isRecord) { EmptyView() }
    }
}

/// Mono 32 number ending at `right`, with a Rounded 12 unit 2 pt down to its right, like a superscript.
struct BigValue: View {
    let value: String
    let unit: String
    let right: CGFloat
    var gap: CGFloat = 4

    var body: some View {
        ZStack(alignment: .topLeading) {
            Text(value)
                .type(.mono(32))
                .monospacedDigit()
                .endingAt(right)
            Text(unit)
                .type(.rounded(12))
                .at(right + gap, 2)
        }
    }
}

// MARK: - Logging one exercise

/// Weight and reps steppers, Log set, and the sets so far.
/// Tap a logged set to change it; press and hold to delete it.
struct ExerciseLogView: View {
    let workout: Workout
    let exercise: Exercise
    let variant: Variant?
    var onEndWorkout: () -> Void
    /// Set when shown over the workout list (the "deeper" step); otherwise Back pops navigation.
    var onBack: (() -> Void)? = nil
    /// Opens another exercise's logger (Next exercise, once the planned sets are done).
    var onNext: ((LogTarget) -> Void)? = nil
    var depth: Namespace.ID? = nil

    /// The starting values are known before the first frame, so the plate stack is drawn at its
    /// weight from the start and slides in with the page (filling it in on appear made the
    /// plates jump in mid-slide on Gorm's phone, 21 Dec).
    init(workout: Workout, exercise: Exercise, variant: Variant?, onEndWorkout: @escaping () -> Void,
         onBack: (() -> Void)? = nil, onNext: ((LogTarget) -> Void)? = nil, depth: Namespace.ID? = nil) {
        self.onNext = onNext
        self.workout = workout
        self.exercise = exercise
        self.variant = variant
        self.onEndWorkout = onEndWorkout
        self.onBack = onBack
        self.depth = depth
        let start = Self.startingValues(workout: workout, exercise: exercise, variant: variant)
        _weight = State(initialValue: start.weight)
        _reps = State(initialValue: start.reps)
        _seconds = State(initialValue: start.seconds)
        _distance = State(initialValue: start.distance)
        _barKg = State(initialValue: GymSettings.barKg(for: exercise.name))
        _stackOn = State(initialValue: UserDefaults.standard.bool(forKey: "logger.plateStack"))
    }

    /// Same order as `loadStartingValues`: the next planned set, the last set today, the aim,
    /// then last time's first set.
    static func startingValues(workout: Workout, exercise: Exercise, variant: Variant?)
        -> (weight: Double, reps: Int, seconds: Int, distance: Double) {
        let group = workout.group(exercise, variant)
        let previous = exercise.previousSets(variant: variant, before: workout)
        if let set = group.sets.first(where: { !$0.isDone }) ?? group.sets.last {
            return (set.weightKg, set.reps, set.seconds, set.distanceMeters)
        }
        if let aim = exercise.suggestion(variant: variant, before: workout) {
            let kg = aim.weightKg > 0 ? aim.weightKg : previous.first?.weightKg ?? 0
            return (kg, aim.reps, 0, 0)
        }
        if let set = previous.first {
            return (set.weightKg, set.reps, set.seconds, set.distanceMeters)
        }
        // Never done (Gorm, 30 Dec): a light weight and 8 reps to adjust from.
        let kind = exercise.kind
        let startKg: Double = kind.usesWeight ? StartingWeights.weight(for: exercise, variant: variant, reps: 8) : 0
        let startReps: Int = kind.usesReps ? 8 : 0
        let startSeconds: Int = kind.usesDistance ? 600 : (kind.usesTime ? 30 : 0)
        let startMeters: Double = kind.usesDistance ? 1000 : 0
        return (startKg, startReps, startSeconds, startMeters)
    }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    /// The set row swiped open to show its Delete button.
    @State private var swipedSet: PersistentIdentifier?
    @Environment(RestTimer.self) private var restTimer

    @State private var weight: Double = 0
    @State private var reps = 0
    @State private var seconds = 0
    @State private var distance: Double = 0
    @State private var editing: SetEntry?
    @State private var didLoad = false
    @State private var showAim = false
    @State private var showImport = false
    /// Before the iPhone asks about notifications, at the first logged set.
    @State private var explainSignal = false
    @State private var holdsScreen = false
    /// The plate stack under the title (barbell lifts); Gorm's sketches keep it on or off for all.
    @AppStorage("logger.plateStack") private var showStack = false
    /// What's drawn. An @AppStorage change reaches the view outside withAnimation, so the
    /// toggle flips this @State (animated) and stores the choice alongside.
    @State private var stackOn = false
    @State private var showPlateWarning = false
    @State private var showPlateList = false
    /// The stepper being typed into; everything else dims (Gorm's sketch, 21 Dec).
    @State private var typingField: String?
    /// Read so the stack redraws when the gym's plates change (Update weight stack).
    @AppStorage(GymSettings.platesKey) private var gymPlates = ""
    @AppStorage(GymSettings.plateCountsKey) private var gymPlateCounts = ""
    @AppStorage(GymSettings.collarKey) private var gymCollar = 0.0
    /// Gyms (plates changed from the warning card land on the current gym).
    @AppStorage(GymStore.listKey) private var gymsData = Data()
    /// The bar this exercise is loaded on (tap the bar weight to swap it).
    @State private var barKg = GymSettings.barKg
    @State private var showTimer = false
    /// Plan workout with every planned set logged: the sage end card, once per workout.
    @State private var showAllDone = false
    @MainActor static var askedToEnd: Set<PersistentIdentifier> = []
    @State private var noteSet: SetEntry?
    /// The note card for the whole exercise (speech bubble on the Sets row).
    @State private var exerciseNoteShown = false
    /// The machine setting banner opened into its card, and the card behind Edit.
    @State private var showSetting = false
    @State private var editSetting = false

    /// Weight step for the − and + buttons: the exercise's own, or the gym's for its kit.
    private var weightStep: Double { exercise.step }

    var body: some View {
        let group = workout.group(exercise, variant)
        let record = group.recordSet(in: workout)
        let aim = exercise.suggestion(variant: variant, before: workout)
        let kind = exercise.kind
        let previous = exercise.previousSets(variant: variant, before: workout).filter { !$0.isWarmup }
        let compact = isCompact(group)
        // On a short screen the plates icon under the crosshair would touch the first compact row.
        let rowsTop: CGFloat = compact && aim != nil && usesPlates && !stackOn ? 64 : 52

        // Figma "02 Today - Workout 1 - Exercis".
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(leading: {
                IconButton(.arrowLeft, label: "Back") { if let onBack { onBack() } else { dismiss() } }
            }, trailing: {
                if !isPast {
                    TimerPill { showTimer = true }
                        .opacity(showTimer ? 0 : 1)
                        .matched("pill", in: depth, isSource: true)
                }
            })
            .typingDim(typingField != nil)

            // Sketch "Machine Setting - Image": 8 pt under the line, everything below moves down.
            settingBanner(group)

            // Gorm (28 Dec): weight and reps stay put; only Sets and its rows scroll, up under the
            // divider above Sets (with the shared top fade). The last logged set is always in
            // view: on open and after each log the list scrolls so it sits just above the pills.
            VStack(alignment: .leading, spacing: 0) {
            ExerciseTitleRow(title: group.shown.base, category: exercise.category?.name,
                             lines: underName(group, previous: previous), floats: true) {
                if aim != nil {
                    IconButton(.target, label: "Aim") { showAim = true }
                } else if usesPlates {
                    plateToggle
                }
            }
            // With an aim the plates icon sits under the crosshair (y 180).
            .overlay(alignment: .topTrailing) {
                if aim != nil && usesPlates {
                    plateToggle.offset(y: 36)
                }
            }
            .matched("title-\(group.title)", in: depth, isSource: true)
            .padding(.top, 23)
            .typingDim(typingField != nil)

            // Sketch "16 Logger - Plates Calculator ON": the bar and one side's plates, 128 pt
            // that push everything under them down.
            if usesPlates && stackOn {
                let _ = (gymPlates, gymPlateCounts, gymCollar, gymsData)
                let load = plateLoad
                PlateStack(load: load, onBarTap: swapBar)
                    .overlay(alignment: .topTrailing) {
                        if !plateExact(load) {
                            IconButton(.warning, label: "The plates can't make this weight") {
                                showPlateWarning = true
                            }
                            .foregroundStyle(Theme.accent)
                            .offset(y: PlateWarningOverlay.iconTop - 160)
                            .transition(.scale(scale: 0.6).combined(with: .opacity))
                        }
                    }
                    // In once the rows have made room, out before they grow back into it.
                    .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.26).delay(0.18)),
                                            removal: .opacity.animation(.easeOut(duration: 0.13))))
                    .typingDim(typingField != nil)
            }

            // Labels at y 212 and 324, line at 436. Compact: 40 pt rows at 212 and 260, line at 316.
            VStack(spacing: compact ? 8 : 28) {
                if kind.usesWeight {
                    // Gorm (27 Dec): lb stacks carry kg and lb labels, but the steps are lb
                    // (20, 23, 27, 30 kg). So kg stays the number, rounded like the stack's label,
                    // − / + move in lb, and the exact kg is saved (same pin next time).
                    let lb = GymSettings.usesLb(for: exercise.name)
                    let pounds = (weight / GymSettings.kgPerLb * 2).rounded() / 2
                    let added = kind == .bodyweightReps
                    let fullLabel: String = added ? "Added weight" : (perSide ? "Weight per side" : "Weight")
                    let shortLabel: String? = added ? "Added" : (perSide ? "Per side" : nil)
                    StepperField(label: fullLabel,
                                 value: lb ? weight.rounded().oneDecimal : weight.oneDecimal,
                                 onMinus: {
                                     if lb { weight = max(0, pounds - GymSettings.lbStep) * GymSettings.kgPerLb }
                                     else { weight = max(0, weight - weightStep) }
                                 },
                                 onPlus: {
                                     if lb { weight = (pounds + GymSettings.lbStep) * GymSettings.kgPerLb }
                                     else { weight += weightStep }
                                 },
                                 active: $typingField,
                                 onCommit: { text in
                                     if let value = Double(text.replacingOccurrences(of: ",", with: ".")), value >= 0 {
                                         // Typed kg on a lb stack snaps to the nearest lb step.
                                         weight = lb ? (value / GymSettings.kgPerLb / GymSettings.lbStep).rounded()
                                             * GymSettings.lbStep * GymSettings.kgPerLb : value
                                     }
                                 },
                                 compact: compact, compactLabel: shortLabel,
                                 unit: "kg",
                                 note: lb ? pounds.clean + " lb" : nil,
                                 onUnit: lb || GymSettings.equipment(for: exercise.name) == .machine
                                     ? { GymSettings.setLb(!lb, for: exercise.name) } : nil)
                }
                if kind.usesReps {
                    StepperField(label: "Reps", value: "\(reps)",
                                 onMinus: { reps = max(0, reps - 1) },
                                 onPlus: { reps += 1 },
                                 keyboard: .numberPad,
                                 active: $typingField,
                                 onCommit: { text in
                                     if let value = Int(text), value >= 0 { reps = value }
                                 },
                                 compact: compact)
                }
                if kind.usesDistance {
                    StepperField(label: "Distance (m)", value: distance.clean,
                                 onMinus: { distance = max(0, distance - 100) },
                                 onPlus: { distance += 100 },
                                 compact: compact, compactLabel: "Metres")
                }
                if kind.usesTime {
                    StepperField(label: "Time", value: seconds.minutesSeconds,
                                 onMinus: { seconds = max(0, seconds - 15) },
                                 onPlus: { seconds += 15 },
                                 compact: compact)
                }
            }
            .padding(.top, rowsTop)
            .padding(.bottom, compact ? 16 : 28)
            }

            Hairline()
                .typingDim(typingField != nil)

            ScrollViewReader { proxy in
            ScrollView {
            VStack(alignment: .leading, spacing: 0) {

            // Figma: "Sets" at y 460, 24 pt import icon ending at x 377, top at y 456.
            HStack(spacing: 0) {
                Text("Sets")
                    .type(.rounded(16))
                    .padding(.leading, 1)
                Spacer(minLength: 0)
                exerciseNoteButton
                if aim != nil || !previous.isEmpty || kind.usesWeight {
                    IconButton(.import, glyph: 24, label: "Import sets") { showImport = true }
                }
            }
            // 24 pt icons in 40 pt targets, the last one still ending at the margin.
            .padding(.trailing, -8)
            .frame(height: 16)
            .padding(.top, 23.5)
            .padding(.bottom, 32)

            VStack(spacing: 24) {
                ForEach(Array(group.sets.enumerated()), id: \.element.persistentModelID) { index, set in
                    setRow(set, index: index, group: group, record: record)
                        .id(set.persistentModelID)
                }
            }
            .padding(.bottom, 16)
            }
            .typingDim(typingField != nil)
            // The scroll area spans the full width so the edit plate isn't clipped at the margin.
            .padding(.horizontal, Theme.margin)
            }
            .padding(.horizontal, -Theme.margin)
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .scrollFade()
            .onAppear { scrollToLastLogged(group, proxy, animated: false) }
            .onChange(of: group.sets.filter(\.isDone).count) { scrollToLastLogged(group, proxy, animated: true) }
            }

            // Gorm (28 Dec, option B): once every planned set of this exercise is logged, the big
            // pill moves on (Next exercise, or Finish workout on the last one) and an outlined
            // "Log extra set" sits above it.
            if plannedDone(group) {
                VStack(spacing: 8) {
                    // Both pills 80 pt (Gorm 28 Dec: don't mix sizes).
                    Button("Log extra set") { logSet(group) }
                        .buttonStyle(PillButtonStyle.largeSecondary)
                        .disabled(!canLog)
                        .opacity(canLog ? 1 : 0.4)
                    if let next = nextTarget {
                        Button("Next exercise") { onNext?(next) }
                            .buttonStyle(PillButtonStyle.large)
                    } else {
                        Button("Finish workout") { showAllDone = true }
                            .buttonStyle(PillButtonStyle.large)
                    }
                }
                .padding(.top, 8)
                .typingDim(typingField != nil)
                .transition(.opacity)
            } else {
                Button(editing == nil ? "Log set" : "Update set") { logSet(group) }
                    .buttonStyle(PillButtonStyle.large)
                    .disabled(!canLog)
                    .opacity(canLog ? 1 : 0.4)
                    .padding(.top, 8)
                    .typingDim(typingField != nil)
            }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.86), value: compact)
        .padding(.horizontal, Theme.margin)
        // Tapping anywhere outside the number ends typing (keeps what was typed).
        .background {
            Color.clear.contentShape(Rectangle())
                .onTapGesture { if typingField != nil { typingField = nil } }
        }
        .padding(.bottom, Theme.bottomInset)
        .ignoresSafeArea(edges: .bottom)
        // The keyboard comes up over the page instead of pushing it up (Gorm, 21 Dec).
        .ignoresSafeArea(.keyboard)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .figmaOverlay("logger")
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { if !isPast, !holdsScreen { holdsScreen = true; ScreenAwake.hold() } }
        .onDisappear { if holdsScreen { holdsScreen = false; ScreenAwake.release() } }
        .onAppear {
            barKg = GymSettings.barKg(for: exercise.name)
            guard !didLoad else { return }
            didLoad = true
            loadStartingValues(group: group, aim: aim)
        }
        .overlay {
            if showAim, let aim {
                AimOverlay(isPresented: $showAim,
                           title: group.title, aim: aim,
                           previous: exercise.previousSets(variant: variant, before: workout),
                           perSide: perSide,
                           onAddSets: { addAimSets(aim) })
            }
            if showTimer {
                TimerOverlay(isPresented: $showTimer)
            }
            if showAllDone {
                EndWorkoutCard(isPresented: $showAllDone, style: .allSetsDone,
                               start: workout.startedAt ?? workout.date,
                               setCount: workout.sets.filter(\.isDone).count,
                               gymName: workout.gymName, onEnd: onEndWorkout)
            }
            if explainSignal {
                ConfirmCard(title: "Rest signal",
                            message: "Get a signal when your rest is over, also with the phone locked. The iPhone asks for your OK next.",
                            action: "Turn on", cancel: "Not now") {
                    explainSignal = false
                    Task {
                        if await RestSignal.ask() == .on { restTimer.signalRunningRest() }
                    }
                } onCancel: { explainSignal = false }
            }
            if showImport {
                ChoiceCard(title: "Import sets", options: importOptions(aim: aim, previous: previous),
                           subtitle: "Add predefined sets to your exercise") {
                    showImport = false
                }
            }
            if showPlateWarning {
                PlateWarningOverlay(isPresented: $showPlateWarning, target: weight,
                                    load: plateLoad,
                                    onUse: { kg in withAnimation(.spring(response: 0.5, dampingFraction: 0.86)) { weight = kg } },
                                    onUpdateStack: { showPlateList = true })
            }
        }
        .overlay { noteCards(group) }
        .fullScreenCover(isPresented: $showPlateList) { PlatesView() }
    }

    private var perSide: Bool { variant?.isPerSide ?? false }

    /// Gorm (29 Dec): with the plates, the machine setting and the extra pill on, the set list
    /// had no room left. Weight and reps shrink to 40 pt rows and the banner to one line whenever
    /// the plates show, and on short screens when fewer than three rows would fit.
    private func isCompact(_ group: ExerciseGroup) -> Bool {
        if usesPlates && stackOn { return true }
        let kind = exercise.kind
        let steppers = [kind.usesWeight, kind.usesReps, kind.usesDistance, kind.usesTime].filter { $0 }.count
        // The list is 311 pt high with two steppers on the 852 pt frame.
        var list = 311 + UIScreen.main.bounds.height - 852 + CGFloat(2 - steppers) * 112
        if bannerSetting(group) != nil { list -= 88 }
        if plannedDone(group) { list -= 88 }
        return list < 160
    }

    /// Their own functions: the body is about as much as the type checker takes.
    @ViewBuilder private func settingBanner(_ group: ExerciseGroup) -> some View {
        if let setting = bannerSetting(group) {
            MachineSettingBanner(setting: setting, slim: isCompact(group)) {
                typingField = nil
                showSetting = true
            }
            .opacity(showSetting ? 0 : 1)
            .padding(.top, 8)
            .typingDim(typingField != nil)
            .transition(.opacity.combined(with: .offset(y: -16)))
        }
    }

    /// Gorm (29 Dec): a note, or a machine setting, before any set is logged.
    private var exerciseNoteButton: some View {
        let content = exerciseNote
        let icon: AppIcon = content.text.isEmpty ? (content.photo == nil ? .commentAdd : .image) : .comment
        return IconButton(icon, glyph: 24, label: "Note for the exercise") {
            typingField = nil
            exerciseNoteShown = true
        }
        .foregroundStyle(icon == .commentAdd ? Theme.ink : Theme.accent)
    }

    /// What the card opens with: this workout's note, else the setting saved at this gym, else
    /// empty with "Machine setting" ticked.
    private var exerciseNote: (text: String, photo: Photo?, ticked: Bool, wasSetting: Bool) {
        let setting = exercise.ownSetting(in: workout)
        if let note = workout.note(for: exercise, variant: variant) {
            let same = setting != nil && setting?.text == note.text
            return (note.text, note.photo, same, same)
        }
        return (setting?.text ?? "", setting?.photo, true, setting != nil)
    }

    @ViewBuilder private var exerciseNoteCard: some View {
        if exerciseNoteShown {
            let now = exerciseNote
            NotePictureCard(title: "Add notes", placeholder: "Note for this exercise",
                            settingNote: settingNote, text: now.text,
                            thumbnail: now.photo?.thumbnailData, isSetting: now.ticked) { text, picture, asSetting in
                withAnimation(CardMotion.shrink) {
                    workout.saveNote(text, picture: picture, kept: now.photo, asSetting: asSetting,
                                     wasSetting: now.wasSetting, for: exercise, variant: variant, in: context)
                    try? context.save()
                }
            } onClosed: { exerciseNoteShown = false }
        }
    }

    @ViewBuilder private func noteCards(_ group: ExerciseGroup) -> some View {
        exerciseNoteCard
        // The set's note with a picture, and "Machine setting" (sketch "Comment PopUp").
        if let set = noteSet {
            let wasSetting = set.isMachineSetting
            NotePictureCard(title: "Add notes", placeholder: "Note for this set",
                            settingNote: settingNote, text: set.notes,
                            thumbnail: set.notePhoto?.thumbnailData, isSetting: wasSetting) { text, picture, asSetting in
                withAnimation(CardMotion.shrink) {
                    set.saveNote(text, picture: picture, asSetting: asSetting, wasSetting: wasSetting, in: context)
                    try? context.save()
                }
            } onClosed: { noteSet = nil }
        }
        if showSetting, let setting = bannerSetting(group) {
            MachineSettingCard(setting: setting, slim: isCompact(group)) {
                showSetting = false
                editSetting = true
            } onHide: {
                withAnimation(CardMotion.shrink) {
                    showSetting = false
                    exercise.showsMachineSetting = false
                }
                try? context.save()
            } onClosed: { showSetting = false }
        }
        if editSetting, let setting = bannerSetting(group) {
            MachineSettingEditCard(setting: setting) { editSetting = false }
        }
    }

    /// The banner under the header. It steps away once the planned sets are logged: the two big
    /// pills need the room.
    private func bannerSetting(_ group: ExerciseGroup) -> MachineSetting? {
        guard !isPast, !plannedDone(group), exercise.showsMachineSetting,
              let setting = exercise.machineSetting(gymID: workout.gymID) else { return nil }
        return setting
    }

    private var settingNote: String {
        guard let gym = workout.gymName, !gym.isEmpty else { return "Show the next time this machine is used." }
        return "Show the next time this machine is used at \(gym)."
    }

    /// Nothing done is nothing to log: 0 reps, or no time and no distance.
    private var canLog: Bool {
        exercise.kind.usesReps ? reps > 0 : seconds > 0 || distance > 0
    }

    /// Opened from a finished workout's Edit mode (History) to fix its sets.
    private var isPast: Bool { !workout.isActive }

    /// This exercise came with planned sets and all of them are logged (live workouts only).
    private func plannedDone(_ group: ExerciseGroup) -> Bool {
        !isPast && editing == nil && onNext != nil && workout.planWorkoutName != nil
            && !group.sets.isEmpty && group.sets.allSatisfy(\.isDone)
    }

    /// The next exercise in the list that still has planned sets, else the first such one above.
    private var nextTarget: LogTarget? {
        let groups = workout.groups
        let here = groups.firstIndex { $0.exercise.persistentModelID == exercise.persistentModelID
            && $0.variant?.persistentModelID == variant?.persistentModelID } ?? -1
        let open = { (g: ExerciseGroup) in g.sets.contains { !$0.isDone } }
        let after = groups.indices.filter { $0 > here }.map { groups[$0] }.first(where: open)
        let before = groups.indices.filter { $0 < here }.map { groups[$0] }.first(where: open)
        return (after ?? before).map { LogTarget(exercise: $0.exercise, variant: $0.variant) }
    }

    /// Barbell lifts get the plate calculator.
    private var usesPlates: Bool { exercise.equipment == .barbell && exercise.kind.usesWeight }

    /// Plates icon: shows or hides the stack (Plates Off while it shows).
    private var plateToggle: some View {
        IconButton(stackOn ? .platesOff : .plates, label: stackOn ? "Hide plates" : "Show plates") {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.86)) { stackOn.toggle() }
            showStack = stackOn
        }
    }

    /// The bar and plates make the weight exactly.
    private func plateExact(_ load: PlateLoad) -> Bool {
        weight >= load.empty - 0.0001 && abs(load.total - weight) < 0.001
    }

    private var plateLoad: PlateLoad { PlateLoad.make(target: weight, bar: barKg) }

    /// Next bar (gym's, 20, 15, 10), remembered for this exercise.
    private func swapBar() {
        let options = GymSettings.barOptions
        let next = options[((options.firstIndex(of: barKg) ?? -1) + 1) % options.count]
        GymSettings.setBarKg(next, for: exercise.name)
        withAnimation(.spring(response: 0.5, dampingFraction: 0.86)) { barKg = next }
    }

    /// Next planned set, else the last set today, else the aim, else last time's first set.
    private func loadStartingValues(group: ExerciseGroup, aim: Suggestion?) {
        if let planned = group.sets.first(where: { !$0.isDone }) {
            load(planned)
        } else if let last = group.sets.last {
            load(last)
        } else if let aim {
            reps = aim.reps
            if aim.weightKg > 0 { weight = aim.weightKg }
            else if let previous = exercise.previousSets(variant: variant, before: workout).first { weight = previous.weightKg }
        } else if let previous = exercise.previousSets(variant: variant, before: workout).first {
            load(previous)
        }
    }

    private func load(_ set: SetEntry) {
        weight = set.weightKg
        reps = set.reps
        seconds = set.seconds
        distance = set.distanceMeters
    }

    /// Under the name: equipment and variant, then last time's sets (Gorm, 30 Dec). With the
    /// plates on they share one line, clear of the bar.
    private func underName(_ group: ExerciseGroup, previous: [SetEntry]) -> [String] {
        var lines: [String] = []
        if let detail = group.shown.detail { lines.append(detail) }
        if let last = Exercise.lastLine(previous) { lines.append(last) }
        guard usesPlates && stackOn, !lines.isEmpty else { return lines }
        return [lines.joined(separator: " · ")]
    }

    /// Tap the number: a working set becomes a warm-up (W) and back (Gorm, 30 Dec).
    private func toggleWarmUp(_ set: SetEntry) {
        withAnimation(.snappy(duration: 0.2)) { set.isWarmup.toggle() }
        try? context.save()
    }

    private func edit(_ set: SetEntry) {
        if editing?.persistentModelID == set.persistentModelID {
            editing = nil
        } else {
            editing = set.isDone ? set : nil
            load(set)
        }
    }

    /// Updates the set being edited, or logs the next planned set, or adds a new one.
    /// Starts the rest timer for new sets.
    /// One set in the logger: tap to edit, swipe or long press to delete.
    /// (Its own function: inline, the modifier chain was too much for the type checker.)
    private func setRow(_ set: SetEntry, index: Int, group: ExerciseGroup, record: SetEntry?) -> some View {
        SetLine(number: workingSetNumber(index, in: group.sets), set: set, columns: .logger,
                isRecord: set.persistentModelID == record?.persistentModelID) {
            // Gorm (29 Dec): speech bubble = comment, picture icon = images. Both open the note.
            // A picture without text shows the picture icon alone.
            HStack(spacing: 8) {
                if set.notePhoto != nil {
                    IconButton(.image, size: 24, label: "Picture") { noteSet = set }
                        .foregroundStyle(Theme.accent)
                }
                if !set.notes.isEmpty || set.notePhoto == nil {
                    IconButton(set.notes.isEmpty ? .commentAdd : .comment, size: 24, label: "Note") {
                        noteSet = set
                    }
                    .foregroundStyle(set.notes.isEmpty ? Theme.ink : Theme.accent)
                }
            }
        }
        // Gorm (28 Dec): the set being edited sits on a sage plate with 8 pt of room around it.
        .background {
            if editing?.persistentModelID == set.persistentModelID {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Theme.sage.opacity(0.6))
                    .padding(.horizontal, -8)
                    .padding(.vertical, -8)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if swipedSet != nil {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { swipedSet = nil }
            } else {
                edit(set)
            }
        }
        // The number's own 40 pt target, left of the record star.
        .overlay(alignment: .topLeading) {
            Button { toggleWarmUp(set) } label: {
                Color.clear.frame(width: 40, height: 40).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .offset(x: -12, y: -8)
            .accessibilityLabel(set.isWarmup ? "Warm-up set" : "Set \(workingSetNumber(index, in: group.sets))")
            .accessibilityHint("Switches between warm-up and working set")
        }
        // The last set stays (Gorm, 20 Dec: no dead end with an empty exercise).
        .swipeToDelete(id: set.persistentModelID, open: $swipedSet, enabled: group.sets.count > 1 || isPast) {
            withAnimation(.snappy(duration: 0.3)) { delete(set) }
        }
        .contextMenu {
            if group.sets.count > 1 {
                Button("Delete set", systemImage: "trash", role: .destructive) { delete(set) }
            }
        }
    }

    private func scrollToLastLogged(_ group: ExerciseGroup, _ proxy: ScrollViewProxy, animated: Bool) {
        guard let last = group.sets.last(where: { $0.isDone }) else { return }
        let id = last.persistentModelID
        DispatchQueue.main.async {
            if animated { withAnimation(.smooth) { proxy.scrollTo(id, anchor: UnitPoint(x: 0.5, y: 0.75)) } }
            else { proxy.scrollTo(id, anchor: UnitPoint(x: 0.5, y: 0.75)) }
        }
    }

    private func logSet(_ group: ExerciseGroup) {
        if let set = editing {
            store(into: set)
            editing = nil
            return
        }
        var warmUp = false
        if let planned = group.sets.first(where: { !$0.isDone }) {
            warmUp = planned.isWarmup
            let before = planned.weightKg
            store(into: planned)
            planned.isDone = true
            // Gorm (30 Dec): a changed weight carries over to the sets left that were planned the
            // same. Warm-ups keep their own weights.
            if !isPast, !planned.isWarmup, weight != before {
                for set in group.sets where !set.isDone && !set.isWarmup && set.weightKg == before {
                    set.weightKg = weight
                }
            }
            planned.completedAt = isPast ? (workout.finishedAt ?? workout.date) : .now
        } else {
            let set = SetEntry(workout: workout, exercise: exercise, variant: variant, order: workout.nextOrder,
                               weightKg: weight, reps: reps, seconds: seconds, distanceMeters: distance,
                               isDone: true)
            set.completedAt = isPast ? (workout.finishedAt ?? workout.date) : .now
            context.insert(set)
        }
        try? context.save()
        // Fixing a finished workout from History: no rest timer, no end card.
        if isPast {
            if let next = workout.group(exercise, variant).sets.first(where: { !$0.isDone }) { load(next) }
            return
        }
        RestActivity.exercise = exercise.shown.base.uppercased()
        // At most a minute after a warm-up (Gorm, 30 Dec).
        restTimer.start(seconds: warmUp ? min(60, exercise.defaultRestSeconds) : exercise.defaultRestSeconds)

        Task {
            guard await RestSignal.needsExplaining() else { return }
            UserDefaults.standard.set(true, forKey: RestSignal.explainedKey)
            explainSignal = true
        }

        // Move on to the next planned set's numbers, if there is one.
        if let next = workout.group(exercise, variant).sets.first(where: { !$0.isDone }) {
            load(next)
        }

        // Gorm (21 Dec): a plan workout offers to end once every planned set is logged.
        let id = workout.persistentModelID
        if workout.planWorkoutName != nil, !workout.sets.isEmpty, workout.sets.allSatisfy(\.isDone),
           !Self.askedToEnd.contains(id) {
            Self.askedToEnd.insert(id)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { showAllDone = true }
        }
    }

    private func store(into set: SetEntry) {
        set.weightKg = weight
        set.reps = reps
        set.seconds = seconds
        set.distanceMeters = distance
    }

    private func delete(_ set: SetEntry) {
        if editing?.persistentModelID == set.persistentModelID { editing = nil }
        context.delete(set)
        try? context.save()
    }

    /// Importing replaces the sets still planned, so a second import doesn't pile up sets.
    /// Logged sets stay.
    /// Planned working sets go; planned warm-ups stay in front of the imported sets.
    private func removePlannedSets() {
        for set in workout.group(exercise, variant).sets where !set.isDone && !set.isWarmup {
            context.delete(set)
        }
    }

    /// "Aim sets" and "Last sets", whichever there is.
    /// Sketch "16 Logger - Import Sets": Warm-up sets, Last logged, Aim sets. One that can't be
    /// used now stays in the list, dimmed, and the card says why.
    private func importOptions(aim: Suggestion?, previous: [SetEntry]) -> [ChoiceCard.Option] {
        var options: [ChoiceCard.Option] = []
        let group = workout.group(exercise, variant)
        if exercise.kind.usesWeight {
            var note: String? = nil
            if group.sets.contains(where: \.isWarmup) {
                note = "Warm-up sets are already in."
            } else if warmUpRamp().isEmpty {
                // Nothing lighter to ramp up with (the empty bar, or no weight yet).
                if exercise.equipment == .barbell {
                    let bar = barKg.formatted(.number.locale(.werks))
                    note = "Set a working weight above the empty bar (\(bar) kg) first."
                } else {
                    note = "Set a working weight first."
                }
            }
            options.append(ChoiceCard.Option(title: "Warm-up sets", note: note) {
                addWarmUps()
                showImport = false
            })
        }
        options.append(ChoiceCard.Option(title: "Last logged", note: previous.isEmpty ? "Nothing logged before." : nil) {
            addLastSets(previous)
            showImport = false
        })
        options.append(ChoiceCard.Option(title: "Aim sets", note: aim == nil ? "No aim yet." : nil) {
            if let aim { addAimSets(aim) }
            showImport = false
        })
        return options
    }

    /// Adds warm-up sets (W) before the working sets, ramping up to the weight in the stepper
    /// (or the heaviest planned set).
    private func warmUpRamp() -> [(weightKg: Double, reps: Int)] {
        let sets = workout.group(exercise, variant).sets
        let working = max(weight, sets.filter { !$0.isDone }.map(\.weightKg).max() ?? 0)
        return WarmUp.sets(working: working, equipment: exercise.equipment, step: weightStep, bar: barKg)
    }

    private func addWarmUps() {
        let sets = workout.group(exercise, variant).sets
        let ramp = warmUpRamp()
        guard !ramp.isEmpty else { return }
        let first = sets.map(\.order).min() ?? workout.nextOrder
        for (index, warm) in ramp.enumerated() {
            context.insert(SetEntry(workout: workout, exercise: exercise, variant: variant,
                                    order: first - ramp.count + index,
                                    weightKg: warm.weightKg, reps: warm.reps, isWarmup: true))
        }
        try? context.save()
        if let firstWarm = ramp.first {
            weight = firstWarm.weightKg
            reps = firstWarm.reps
        }
        editing = nil
    }

    /// Adds last session's working sets, weight and reps as they were, as planned sets.
    private func addLastSets(_ previous: [SetEntry]) {
        removePlannedSets()
        for set in previous {
            context.insert(SetEntry(workout: workout, exercise: exercise, variant: variant, order: workout.nextOrder,
                                    weightKg: set.weightKg, reps: set.reps, seconds: set.seconds,
                                    distanceMeters: set.distanceMeters))
        }
        try? context.save()
        if let first = previous.first { load(first) }
        editing = nil
    }

    /// Adds the aim's sets (as many as last time's working sets) as planned sets.
    private func addAimSets(_ aim: Suggestion) {
        let count = max(1, exercise.previousSets(variant: variant, before: workout).filter { !$0.isWarmup }.count)
        let aimWeight = aim.weightKg > 0 ? aim.weightKg : weight
        removePlannedSets()
        for _ in 0..<count {
            context.insert(SetEntry(workout: workout, exercise: exercise, variant: variant, order: workout.nextOrder,
                                    weightKg: aimWeight, reps: aim.reps))
        }
        try? context.save()
        weight = aimWeight
        reps = aim.reps
        editing = nil
        showAim = false
    }
}

/// "Weight" label, − and + buttons around a big number. Tap the number to type it.
/// Figma: label (Rounded 16) at x 17; 56 pt − at x 17 and + ending at x 377, 28 pt under the label top;
/// Mono 64 value ending at x 285, 24 pt under the label top.
struct StepperField: View {
    let label: String
    let value: String
    var onMinus: () -> Void
    var onPlus: () -> Void
    var keyboard: UIKeyboardType = .decimalPad
    /// Which stepper is being typed into: the others dim (set here, cleared by the page to end).
    var active: Binding<String?>? = nil
    /// Gorm (21 Dec): tap the number to type a new one in place: the number stays, with an
    /// Accent cursor at its end, and the rest of the page dims.
    var onCommit: ((String) -> Void)? = nil
    /// One 40 pt row (label, minus, Mono 32, plus) when the set list needs the height.
    var compact = false
    /// Shorter label for the compact row.
    var compactLabel: String? = nil
    /// Weight only (Gorm, 27 Dec: some stacks step in pounds). The unit of the big number.
    var unit: String? = nil
    /// Small text after the label: the lb on a pound stack ("50 lb"). Tapping it calls onUnit.
    var note: String? = nil
    var onUnit: (() -> Void)? = nil

    @State private var editing = false
    @State private var draft = ""
    @State private var selection: TextSelection?
    @FocusState private var focused: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            labelLayout {
                Text(compact ? compactLabel ?? label : label).type(.rounded(16))
                if let onUnit {
                    // Tap to switch the stack between kg steps and lb steps for this exercise.
                    Button(action: onUnit) {
                        Text(note ?? "kg steps").type(.rounded(12)).opacity(0.6)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(note.map { "Stack in pounds, \($0)" } ?? "Stack in kilograms")
                    .accessibilityHint("Switches between kilogram and pound steps for this exercise")
                }
            }
            .at(1, compact ? (onUnit == nil ? 12 : 4) : 0)
            IconButton(.minus, size: compact ? 40 : 56, label: "Less", action: onMinus)
                .at(compact ? 97 : 1, compact ? 0 : 28)
            number
                // Scaled, not set in a smaller size, so it shrinks smoothly on its right edge.
                .scaleEffect(compact ? 0.5 : 1, anchor: .trailing)
                .endingAt(269, compact ? -12 : 24)
            IconButton(.plus, size: compact ? 40 : 56, label: "More", action: onPlus)
                .trailing(0, compact ? 0 : 28)
        }
        .frame(maxWidth: .infinity, minHeight: compact ? 40 : 84, maxHeight: compact ? 40 : 84, alignment: .topLeading)
        .typingDim((active?.wrappedValue).map { $0 != label } ?? false)
        .onChange(of: focused) { _, isFocused in
            if !isFocused && editing { commit() }
            // Focusing can drop the selection: set it again while nothing is typed yet.
            if isFocused && draft == value { selection = TextSelection(range: draft.startIndex..<draft.endIndex) }
        }
        .onChange(of: active?.wrappedValue) { _, now in
            if editing && now != label { focused = false }
        }
    }

    /// The kg / lb switch sits beside the label, or under it in the compact row.
    private var labelLayout: AnyLayout {
        compact ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
    }

    @ViewBuilder private var number: some View {
        if editing {
            TextField(value, text: $draft, selection: $selection)
                .type(.mono(64))
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .keyboardType(keyboard)
                .tint(Theme.accent)
                .focused($focused)
                .frame(width: 220)
                .onSubmit { focused = false }
                .onAppear { focused = true }
                .toolbar {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("Done") { focused = false }
                    }
                }
        } else {
            Text(value)
                .type(.mono(64))
                .monospacedDigit()
                .minimumScaleFactor(0.5)
                .contentShape(Rectangle())
                .onTapGesture {
                    guard onCommit != nil else { return }
                    draft = value
                    // Gorm (30 Dec): the first tap selects the whole number, so typing replaces it.
                    // A second tap is the text field's own and places the cursor.
                    selection = TextSelection(range: draft.startIndex..<draft.endIndex)
                    editing = true
                    active?.wrappedValue = label
                }
                .accessibilityAddTraits(onCommit == nil ? [] : .isButton)
                .accessibilityHint(onCommit == nil ? "" : "Type a new value")
        }
    }

    private func commit() {
        let text = draft.trimmingCharacters(in: .whitespaces)
        editing = false
        if active?.wrappedValue == label { active?.wrappedValue = nil }
        if !text.isEmpty && text != value { onCommit?(text) }
    }
}

// MARK: - Aim card

/// Today's suggested weight and reps, with a button that adds them as planned sets.
/// Figma "02 Today - Workout 1 - Overlay - Aim": sage card 361 × 390 at y 128, radius 40.
///
/// It grows out of the target icon (40 pt at x 337, y 132; the card shares its right edge),
/// with the same motion as the timer card: see `CardMotion`.
struct AimOverlay: View {
    @Binding var isPresented: Bool
    let title: String
    let aim: Suggestion
    let previous: [SetEntry]
    let perSide: Bool
    var onAddSets: () -> Void

    @State private var expanded = false

    var body: some View {
        GeometryReader { proxy in
            card(width: proxy.size.width - 2 * Theme.margin)
        }
        .figmaOverlay("aim")
        .onAppear {
            withAnimation(CardMotion.grow) { expanded = true }
        }
    }

    private func card(width cardWidth: CGFloat) -> some View {
        ZStack(alignment: .topTrailing) {
            // The header stays sharp; only the page under its line (y 121) fades.
            Theme.background.opacity(expanded ? 0.7 : 0)
                .padding(.top, 121 - Theme.safeTop)
                .ignoresSafeArea(edges: .bottom)
                .contentShape(Rectangle())
                .onTapGesture { close() }

            ZStack(alignment: .topLeading) {
                IconButton(.close, label: "Close") { close() }
                    .trailing(20, 20)
                    .buildIn(0, shown: expanded)
                Group {
                    Text("Aim for")
                        .type(.mono(16))
                        .at(32, 32)
                    // Gorm (19 Dec): a 253 × 44 box, 16 pt clear of the X; long names wrap to a
                    // second line and everything below stays put.
                    Text(title.uppercased())
                        .type(.mono(16))
                        .lineSpacing(4)
                        .lineLimit(2)
                        .truncationMode(.tail)
                        .frame(width: 253, height: 44, alignment: .topLeading)
                        .at(32, 52)
                }
                .buildIn(1, shown: expanded)

                ZStack(alignment: .topLeading) {
                    if aim.weightKg > 0 {
                        aimValue(aim.weightKg.oneDecimal, unit: perSide ? "kg/side" : "kg", top: 110)
                    }
                    aimValue("\(aim.reps)", unit: "reps", top: 174)
                }
                .buildIn(2, shown: expanded)

                VStack(alignment: .leading, spacing: 0) {
                    Text(aim.reason)
                    if let date = previous.first?.workout?.date {
                        Text("Last · \(date.werksShort) – \(previous.map(\.summary).joined(separator: ", "))")
                    }
                }
                .font(Theme.rounded(12)).tracking(0.24)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(height: 24, alignment: .top)
                .padding(.trailing, 32)
                .at(32, 246)
                .buildIn(3, shown: expanded)

                Button("Add sets") { close(then: onAddSets) }
                    .buttonStyle(CardPillStyle())
                    .padding(.horizontal, 32)
                    .padding(.top, 310)
                    .buildIn(4, shown: expanded)
            }
            .frame(width: cardWidth, height: 390, alignment: .topLeading)
            // The plate: the icon's 40 pt circle → the card, anchored at its top-right corner.
            .frame(width: expanded ? cardWidth : 40,
                   height: expanded ? 390 : 40,
                   alignment: .topTrailing)
            .foregroundStyle(Theme.ink)
            .background(Theme.sage)
            .clipShape(RoundedRectangle(cornerRadius: expanded ? 40 : 20))
            .cardOutline(cornerRadius: expanded ? 40 : 20, shown: expanded)
            .cardShadow(expanded)
            .opacity(expanded ? 1 : 0)
            .animation(.linear(duration: 0.14).delay(expanded ? 0 : 0.3), value: expanded)
            .padding(.top, (expanded ? 128 : 132) - Theme.safeTop)
            .padding(.trailing, Theme.margin)
        }
    }

    private func close(then next: @escaping () -> Void = {}) {
        withAnimation(CardMotion.close) {
            expanded = false
        } completion: {
            isPresented = false
            next()
        }
    }

    /// Mono 64 number ending at card x 184, unit (Rounded 16) 6 pt down to its right.
    private func aimValue(_ value: String, unit: String, top: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Text(value)
                .type(.mono(64))
                .monospacedDigit()
                .endingAt(184)
            Text(unit)
                .type(.rounded(16))
                .at(188, 6)
        }
        .padding(.top, top)
    }
}

/// The motion shared by the cards that grow out of something on the page (timer, aim):
/// one spring for the plate, content that builds in with a short stagger, and a quicker,
/// calmer close where the content goes first.
/// The add-exercise list, grown out of the 80 pt + button like the aim card grows out of its icon:
/// a charcoal circle opens from the button to the full screen on the aim card's spring, the plus
/// rises to the close button's spot and turns into the x (135°), and the list builds in.
/// Closing runs it all back into the button.
struct PickerReveal: View {
    @Binding var isPresented: Bool
    var onPick: (Exercise, Variant?) -> Void
    var onClosed: () -> Void

    @State private var expanded = false
    @State private var settled = false

    /// Figma: the + button is an 80 pt circle at x 297, y 756; the close icon sits at x 337, y 64.
    private static let fab = CGPoint(x: 337, y: 796)
    private static let closeSpot = CGPoint(x: 357, y: 84)

    var body: some View {
        GeometryReader { proxy in
            // Screen coordinates with the safe area included, like the Figma frame.
            let top = proxy.safeAreaInsets.top
            let size = CGSize(width: proxy.size.width,
                              height: proxy.size.height + top + proxy.safeAreaInsets.bottom)
            let fab = CGPoint(x: size.width - (393 - Self.fab.x), y: size.height - (852 - Self.fab.y))
            let spot = CGPoint(x: size.width - (393 - Self.closeSpot.x), y: top + Self.closeSpot.y - Theme.safeTop)
            let full = 2 * hypot(max(fab.x, size.width - fab.x), max(fab.y, size.height - fab.y))
            ZStack(alignment: .topLeading) {
                // The layer is shifted up by the top inset, so the picker gets that inset back
                // here and its header sits at the same height as every other screen.
                ExercisePickerView(onPick: onPick, onClose: close, hideClose: !settled)
                    .padding(.top, top)
                    .padding(.bottom, proxy.safeAreaInsets.bottom)
                    .opacity(expanded ? 1 : 0)
                    .offset(y: expanded ? 0 : 14)
                    .blur(radius: expanded ? 0 : 3)
                    .animation(expanded ? .easeOut(duration: 0.3).delay(0.14) : .easeIn(duration: 0.14),
                               value: expanded)
                    .frame(width: size.width, height: size.height)
                    .background(Theme.charcoal)
                    .mask(alignment: .topLeading) {
                        Circle()
                            .frame(width: expanded ? full : 80, height: expanded ? full : 80)
                            .position(fab)
                    }
                // The + that becomes the x.
                IconView(.plus)
                    .foregroundStyle(Theme.paper)
                    .rotationEffect(.degrees(expanded ? 135 : 0))
                    .position(expanded ? spot : fab)
                    // No overshoot: on the card spring the x flew past the close button's spot
                    // and dropped back, so it looked like it jumped when the real one took over.
                    .animation(.spring(response: 0.5, dampingFraction: 1), value: expanded)
                    .opacity(settled ? 0 : 1)
                    .allowsHitTesting(false)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .offset(y: -top)
        }
        .onAppear {
            withAnimation(CardMotion.grow) { expanded = true } completion: { settled = true }
        }
    }

    private func close() {
        settled = false
        withAnimation(CardMotion.close) {
            expanded = false
        } completion: {
            isPresented = false
            onClosed()
        }
    }
}

extension View {
    /// matchedGeometryEffect when a namespace is given; nothing otherwise.
    @ViewBuilder
    func matched(_ id: String, in namespace: Namespace.ID?, isSource: Bool) -> some View {
        if let namespace {
            matchedGeometryEffect(id: id, in: namespace, isSource: isSource)
        } else {
            self
        }
    }
}

extension ActiveWorkoutView {
    /// Takes an exercise out of the live workout: its entry and every set logged for it.
    func remove(_ group: ExerciseGroup) {
        for entry in workout.entries where entry.exercise?.persistentModelID == group.exercise.persistentModelID
            && entry.variant?.persistentModelID == group.variant?.persistentModelID {
            context.delete(entry)
        }
        for set in group.sets { context.delete(set) }
        if let note = workout.note(for: group.exercise, variant: group.variant) { context.delete(note) }
        try? context.save()
    }
}

/// Drag from the left edge to go back from a deeper page; the page follows the finger.
private struct EdgeSwipeBack: ViewModifier {
    var onBack: () -> Void
    @State private var drag: CGFloat = 0
    @State private var fromEdge = false

    /// No overlay strip at the edge: it sat over the back arrow (x 16) and swallowed taps
    /// (Gorm, 21 Dec). The drag watches the whole page and only counts if it starts at the edge.
    func body(content: Content) -> some View {
        content
            .offset(x: drag)
            .simultaneousGesture(
                DragGesture(minimumDistance: 8, coordinateSpace: .global)
                    .onChanged { value in
                        if drag == 0 && !fromEdge {
                            fromEdge = value.startLocation.x < 20
                                && value.translation.width > abs(value.translation.height)
                        }
                        guard fromEdge else { return }
                        drag = max(0, value.translation.width)
                    }
                    .onEnded { value in
                        defer { fromEdge = false }
                        guard fromEdge else { return }
                        if value.translation.width > 100 || value.predictedEndTranslation.width > 220 {
                            onBack()
                            withAnimation(CardMotion.push) { drag = 0 }
                        } else {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { drag = 0 }
                        }
                    }
            )
    }
}

extension View {
    /// Dimmed and out of the way while a number is typed in the logger.
    func typingDim(_ dimmed: Bool) -> some View {
        opacity(dimmed ? 0.35 : 1)
            .allowsHitTesting(!dimmed)
            .animation(.easeOut(duration: 0.2), value: dimmed)
    }

    func edgeSwipeBack(_ onBack: @escaping () -> Void) -> some View {
        modifier(EdgeSwipeBack(onBack: onBack))
    }
}

extension View {
    /// The page underneath while going deeper: it slides a third of the way out to the left
    /// and dims a little, like a navigation push. Both pages move together.
    func pushedBack(_ deep: Bool) -> some View {
        visualEffect { content, proxy in
            content.offset(x: deep ? -proxy.size.width / 3 : 0)
        }
        .overlay {
            Color.black.opacity(deep ? 0.08 : 0)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
    }

    /// The deeper page: slides in from the right edge, and back out to the right.
    func pushedIn() -> some View {
        background(Theme.background.ignoresSafeArea())
            .compositingGroup()
            .shadow(color: .black.opacity(0.12), radius: 12, x: -4, y: 0)
            .transition(.move(edge: .trailing))
    }
}

enum CardMotion {
    /// Plate, clock and page fade: critically-ish damped, a hint of overshoot.
    static let open = Animation.spring(response: 0.5, dampingFraction: 0.8)
    /// Gorm (28 Dec): every card that grows out of something (End workout circle, timer pill,
    /// + button, aim) uses this one spring: the End workout card's, with a touch more give.
    static let grow = Animation.spring(response: 0.5, dampingFraction: 0.74)
    /// And shrinks back into it on this one: no overshoot.
    static let shrink = Animation.spring(response: 0.42, dampingFraction: 1)
    /// Going deeper and back (horizontal slide): no overshoot, so the pages never bounce apart.
    static let push = Animation.spring(response: 0.42, dampingFraction: 1)
    /// Closing: ease-in-out, 0.36 s, after the content has faded (0.05 s).
    static let close = Animation.timingCurve(0.45, 0, 0.25, 1, duration: 0.36).delay(0.05)

    // Liquid version (after iOS's glass sheets): the pill or icon drips down first on a bouncier
    // spring and widens a beat later; on close the width pinches in first and the height follows,
    // so it pulls back into its source like a drop.
    /// Height, corner radius and clock: bouncier.
    static let drip = Animation.spring(response: 0.42, dampingFraction: 0.62)
    /// Width: calmer, 50 ms behind.
    static let widen = Animation.spring(response: 0.5, dampingFraction: 0.8).delay(0.05)
    /// Closing width: quick pinch.
    static let pinch = Animation.timingCurve(0.5, 0, 0.3, 1, duration: 0.26).delay(0.04)
    /// Closing height: follows, with a hint of overshoot as it lands.
    static let retract = Animation.timingCurve(0.45, 0, 0.2, 1.15, duration: 0.36).delay(0.08)
}

extension View {
    /// Content on a growing card: fades, unblurs and settles 10 pt upwards, 110 ms after the
    /// plate starts plus 38 ms per row. On close it all goes at once in 120 ms.
    func buildIn(_ index: Int, shown: Bool) -> some View {
        opacity(shown ? 1 : 0)
            .blur(radius: shown ? 0 : 5)
            .scaleEffect(shown ? 1 : 0.985)
            .offset(y: shown ? 0 : 8)
            .animation(shown
                       ? .easeOut(duration: 0.32).delay(0.11 + 0.038 * Double(index))
                       : .easeIn(duration: 0.12),
                       value: shown)
    }

    /// Floating card shadow, measured from the Figma renders: a tight dark contact shadow
    /// right under the edge, a medium one that carries most of the depth, and a faint wide one.
    /// The card is flattened first, so only the plate's silhouette casts the shadow:
    /// without it SwiftUI shadows every child (text, icons, the outline) on top of the plate.
    func cardShadow(_ lifted: Bool = true) -> some View {
        compositingGroup()
            .shadow(color: .black.opacity(lifted ? 0.3 : 0), radius: 1.5, x: 0, y: 2.5)
            .shadow(color: .black.opacity(lifted ? 0.18 : 0), radius: 14, x: 0, y: 18)
            .shadow(color: .black.opacity(lifted ? 0.04 : 0), radius: 40, x: 0, y: 40)
    }

    /// The 1 pt Base A outline the Figma cards have, inside the card's edge.
    func cardOutline(cornerRadius: CGFloat, shown: Bool = true) -> some View {
        overlay(
            RoundedRectangle(cornerRadius: cornerRadius)
                .strokeBorder(Theme.paper.opacity(shown ? 1 : 0), lineWidth: 1)
                .allowsHitTesting(false)
        )
    }
}

/// The page under a floating card, faded to 30 % (Base A at 70 % on top). Tap to close.
/// Swipe a row left to reveal a Delete button; swipe back or tap elsewhere to close.
/// Only one row is open at a time (`open` holds its id).
private struct SwipeToDelete<ID: Hashable>: ViewModifier {
    let id: ID
    @Binding var open: ID?
    let onDelete: () -> Void
    /// When set, a sage "Swap" pill sits left of Delete and the row slides further.
    var onSwap: (() -> Void)? = nil
    /// false: no swipe. Kept inside the modifier so the row keeps its identity and height
    /// when it flips (an if/else outside rebuilt the row and moved it by 4 pt).
    var enabled: Bool = true
    @State private var drag: CGFloat = 0

    /// Sketch "02 Logger - Delete": a 114 × 40 Accent pill with the bin, flush with the margin.
    /// With Swap (sketch "14 Workout - Swipe"): two 84 × 34 pills 9 pt apart (swap icon on sage,
    /// bin on Accent). Gorm (20 Dec): the row slides the full width of the pills plus an 8 pt gap
    /// (122 / 185) and dims to 30 %.
    private var buttonWidth: CGFloat { onSwap == nil ? 114 + 8 : 84 + 9 + 84 + 8 }
    private var pillWidth: CGFloat { onSwap == nil ? 114 : 84 }
    private var pillHeight: CGFloat { onSwap == nil ? 40 : 34 }

    func body(content: Content) -> some View {
        let isOpen = open == id
        let base: CGFloat = isOpen ? -buttonWidth : 0
        let limit: CGFloat = -buttonWidth - 40
        let offset: CGFloat = min(0, max(limit, base + drag))
        let reveal: CGFloat = min(1, -offset / buttonWidth)
        let dim: Double = 1 - 0.7 * Double(reveal)
        ZStack(alignment: .trailing) {
            content
                .opacity(dim)
                .offset(x: offset)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 16)
                        .onChanged { value in
                            guard enabled, abs(value.translation.width) > abs(value.translation.height) else { return }
                            drag = value.translation.width
                        }
                        .onEnded { value in
                            guard enabled else { return }
                            let end = (isOpen ? -buttonWidth : 0) + value.predictedEndTranslation.width
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                open = end < -buttonWidth / 2 ? id : (isOpen ? nil : open)
                                drag = 0
                            }
                        }
                )

            Button(action: onDelete) {
                IconView(.delete, size: 24)
                    .foregroundStyle(Theme.paper)
                    .frame(width: pillWidth, height: pillHeight)
                    .background(Theme.accent, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete")
            .opacity(Double(reveal))
            .scaleEffect(0.85 + 0.15 * reveal, anchor: .trailing)
            .allowsHitTesting(isOpen)

            if let onSwap {
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { open = nil }
                    onSwap()
                } label: {
                    IconView(.swap, size: 24)
                        .foregroundStyle(Theme.ink)
                        .frame(width: pillWidth, height: pillHeight)
                        .background(Theme.sage, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Swap for today")
                .padding(.trailing, pillWidth + 9)
                .opacity(Double(reveal))
                .scaleEffect(0.85 + 0.15 * reveal, anchor: .trailing)
                .allowsHitTesting(isOpen)
            }
        }
        .onChange(of: open) { _, _ in drag = 0 }
    }
}

extension View {
    /// enabled false: no swipe at all (the last set of an exercise, the last workout of a plan).
    @ViewBuilder
    func swipeToDelete<ID: Hashable>(id: ID, open: Binding<ID?>, enabled: Bool = true,
                                     onDelete: @escaping () -> Void) -> some View {
        modifier(SwipeToDelete(id: id, open: open, onDelete: onDelete, enabled: enabled))
    }

    /// Swipe left for Swap (sage) and Delete (accent).
    func swipeActions<ID: Hashable>(id: ID, open: Binding<ID?>, onSwap: @escaping () -> Void,
                                    onDelete: @escaping () -> Void) -> some View {
        modifier(SwipeToDelete(id: id, open: open, onDelete: onDelete, onSwap: onSwap))
    }
}

struct OverlayDim: View {
    var onTap: () -> Void

    var body: some View {
        Theme.background.opacity(0.7)
            .ignoresSafeArea()
            .onTapGesture(perform: onTap)
    }
}


// MARK: - Rest timer

/// Charcoal pill showing the rest countdown: 176 × 56, Mono 32. Tap to open the timer card.
struct TimerPill: View {
    var action: () -> Void
    @Environment(RestTimer.self) private var timer

    var body: some View {
        // Not set: sage with Primary text. Running or paused: Primary. Last three seconds: flashes
        // Accent / Primary, faster each second (2, 3, then 5 flashes a second), starting on Accent
        // with each beep. Ran out: Accent until the next rest starts.
        let notSet = !timer.isActive && !timer.timedOut
        TimelineView(.animation(paused: !timer.isEnding)) { context in
            let fill: Color = timer.timedOut ? Theme.accent
                : timer.isEnding ? (Self.flashOn(timer: timer, now: context.date) ? Theme.accent : Theme.charcoal)
                : notSet ? Theme.sage : Theme.charcoal
            Button(action: action) {
                TimerText(timer: timer)
                    .type(.mono(32))
                    .monospacedDigit()
                    .foregroundStyle(notSet ? Theme.ink : Theme.paper)
                    .frame(width: 176, height: 56)
                    .background(fill, in: Capsule())
                    .animation(.easeOut(duration: timer.isEnding ? 0.06 : 0.18), value: fill)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Rest timer")
        }
    }

    /// True for the Accent half of each flash in the last three seconds.
    static func flashOn(timer: RestTimer, now: Date) -> Bool {
        guard let end = timer.endDate else { return true }
        let left = end.timeIntervalSince(now)
        guard left > 0 else { return true }
        let rate: Double = left > 2 ? 2 : left > 1 ? 3 : 5          // flashes a second
        let into = 1 - (left - floor(left))                           // time since the last beep
        return Int(into * rate * 2) % 2 == 0
    }
}

/// Countdown while running, time left while paused, 0:00 otherwise.
struct TimerText: View {
    let timer: RestTimer

    var body: some View {
        if let end = timer.endDate {
            Text(timerInterval: Date.now...max(end, .now), countsDown: true)
        } else {
            Text((timer.pausedSeconds ?? 0).minutesSeconds)
        }
    }
}

/// Timer controls and the End workout button, grown out of the timer pill.
/// Figma "02 Today - Workout 1 - Overlay - Timer Settings": charcoal card 361 × 560 at y 56, radius 40.
///
/// Opening is one motion: the plate starts exactly where the pill is (176 × 56 at x 201, y 56;
/// both share the top edge and the right edge at x 377) and grows to the card, the clock moves
/// to the middle and scales from 32 to 96 pt, the page fades and the shadow builds up, and the
/// controls fade in as the plate grows over them. Closing runs the same motion backwards.
struct TimerOverlay: View {
    @Binding var isPresented: Bool
    /// Figma y of the pill it grows from: 56 in the logger header, 132 on the workout list.
    var pillTop: CGFloat = 56

    @Environment(RestTimer.self) private var timer
    @AppStorage("defaultRestSeconds") private var defaultRest = 120
    @State private var expanded = false
    /// Width runs on its own spring, a beat behind the height (see CardMotion.drip).
    @State private var wide = false

    private static let pill = CGSize(width: 176, height: 56)
    private static let cardHeight: CGFloat = 560
    /// Figma y 56 against a safe-area top of 59.
    private static let top = 56 - Theme.safeTop

    var body: some View {
        GeometryReader { proxy in
            let cardWidth = proxy.size.width - 2 * Theme.margin
            ZStack(alignment: .topTrailing) {
                Theme.background.opacity(expanded ? 0.7 : 0)
                    .ignoresSafeArea()
                    .onTapGesture(perform: close)

                // The plate: pill → card, anchored at its top-right corner.
                ZStack(alignment: .topLeading) {
                    controls
                        .frame(width: cardWidth, height: Self.cardHeight, alignment: .topLeading)
                }
                .frame(width: wide ? cardWidth : Self.pill.width,
                       height: expanded ? Self.cardHeight : Self.pill.height,
                       alignment: .topTrailing)
                // Gorm (21 Dec): the card follows the pill: flashes in the last three seconds,
                // Accent once the rest has run out.
                .background {
                    TimelineView(.animation(paused: !timer.isEnding)) { context in
                        let fill: Color = timer.timedOut ? Theme.accent
                            : timer.isEnding ? (TimerPill.flashOn(timer: timer, now: context.date) ? Theme.accent : Theme.charcoal)
                            : Theme.charcoal
                        fill.animation(.easeOut(duration: timer.isEnding ? 0.06 : 0.18), value: fill)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: expanded ? 40 : Self.pill.height / 2))
                .cardOutline(cornerRadius: expanded ? 40 : Self.pill.height / 2, shown: expanded)
                .cardShadow(expanded)
                .padding(.top, expanded ? Self.top : pillTop - Theme.safeTop)
                .padding(.trailing, Theme.margin)

                // The clock: one 96 pt text, a third of the size in the pill.
                TimerText(timer: timer)
                    .type(.mono(96))
                    .monospacedDigit()
                    .fixedSize()
                    .scaleEffect(expanded ? 1 : 1 / 3)
                    .position(expanded
                              ? CGPoint(x: proxy.size.width / 2, y: Self.top + 104 + 48)
                              : CGPoint(x: proxy.size.width - Theme.margin - Self.pill.width / 2,
                                        y: pillTop - Theme.safeTop + Self.pill.height / 2))
                    .allowsHitTesting(false)

                // End workout moved to the Accent circle on the workout list (Gorm, 21 Dec).
            }
            .foregroundStyle(Theme.paper)
        }
        .figmaOverlay("timer")
        .onAppear {
            // Gorm (28 Dec): toned down to the shared grow (was the liquid drip + widen).
            withAnimation(CardMotion.grow) {
                expanded = true
                wide = true
            }
        }
    }

    private func close() {
        close(then: {})
    }

    /// Runs the motion backwards, then removes the overlay so the real pill shows again.
    private func close(then next: @escaping () -> Void) {
        withAnimation(CardMotion.shrink) {
            wide = false
            expanded = false
        } completion: {
            isPresented = false
            next()
        }
    }

    /// Everything on the card except the clock, in card coordinates.
    private var controls: some View {
        ZStack(alignment: .topLeading) {
            Group {
                Text("TIMER")
                    .type(.mono(16))
                    .at(32, 32)
                IconButton(.close, label: "Close", action: close)
                    .trailing(20, 20)
            }
            .buildIn(0, shown: expanded)

            IconButton(.stop, size: 56, label: "Stop") { timer.stop() }
                .at(32, 232)
                .buildIn(1, shown: expanded)
            Group {
                if timer.isPaused {
                    Button { timer.resume() } label: {
                        Image(systemName: "play")
                            .font(.system(size: 30, weight: .ultraLight))
                            .frame(width: 56, height: 56)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Resume")
                } else {
                    IconButton(.pause, size: 56, label: "Pause") { timer.pause() }
                }
            }
            .centered(232)
            .buildIn(1, shown: expanded)
            IconButton(.reset, size: 56, label: "Restart") {
                if timer.totalSeconds > 0 { timer.reset() } else { timer.start(seconds: defaultRest) }
            }
            .trailing(32, 232)
            .buildIn(1, shown: expanded)

            Text("Change")
                .type(.rounded(16))
                .at(32, 312)
                .buildIn(2, shown: expanded)
            changeRow(sign: 1)
                .padding(.top, 352)
                .buildIn(3, shown: expanded)
            changeRow(sign: -1)
                .padding(.top, 456)
                .buildIn(4, shown: expanded)
        }
    }

    /// 24 pt + or − at card x 32, then "15" ending at x 219 and "60" ending at x 329 (Mono 64).
    /// Adding time with no timer running starts one.
    private func changeRow(sign: Int) -> some View {
        ZStack(alignment: .topLeading) {
            IconView(sign > 0 ? .plus : .minus, size: 24)
                .at(32, 10)
            ForEach([15, 60], id: \.self) { step in
                let right: CGFloat = step == 15 ? 219 : 329
                Button {
                    let change = sign * step
                    if !timer.isActive {
                        if change > 0 { timer.start(seconds: change) }
                    } else {
                        timer.add(change)
                    }
                } label: {
                    Text("\(step)")
                        .type(.mono(64))
                        .frame(width: 78, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(sign > 0 ? "Add \(step) seconds" : "Remove \(step) seconds")
                .padding(.leading, right - 78)
            }
        }
    }
}

// MARK: - Formatting

extension Double {
    /// "37.5", "20.0"
    /// Gorm (27 Dec): always one decimal ("20.0"), two only when needed ("21.25", 1.25 kg plates).
    var oneDecimal: String { formatted(.number.locale(.werks).precision(.fractionLength(1...2))) }
    /// Whole number with a thin space between thousands: "9 840" (28 Dec review).
    var grouped: String {
        formatted(.number.locale(.werks).precision(.fractionLength(0))).replacingOccurrences(of: ",", with: "\u{2009}")
    }
}

extension Date {
    private static func werks(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.setLocalizedDateFormatFromTemplate(format)
        return f
    }
    private static let weekdayDay = werks("EEEdMMM")
    private static let dayMonth = werks("dMMM")
    private static let dayMonthYear = werks("dMMMyyyy")

    private var isThisYear: Bool { Calendar.current.isDate(self, equalTo: .now, toGranularity: .year) }
    /// One date style (28 Dec review): "Thu 22 Oct" this year, "22 Oct 2025" before.
    var werksDay: String {
        (isThisYear ? Self.weekdayDay : Self.dayMonthYear).string(from: self).replacingOccurrences(of: ",", with: "")
    }
    /// "22 Oct" this year, "22 Oct 2025" before.
    var werksShort: String { (isThisYear ? Self.dayMonth : Self.dayMonthYear).string(from: self) }
    /// "Thu 22 Oct" without the year, for places that show the year apart.
    var werksWeekday: String { Self.weekdayDay.string(from: self).replacingOccurrences(of: ",", with: "") }
}

extension BinaryInteger {
    /// "2 236 569" with thin spaces (28 Dec review).
    var grouped: String {
        Int(self).formatted(.number.locale(.werks)).replacingOccurrences(of: ",", with: "\u{2009}")
    }
}

extension Int {
    /// "1:05"
    var minutesSeconds: String { "\(self / 60):" + String(format: "%02d", self % 60) }
}
