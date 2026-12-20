import SwiftUI
import SwiftData

// MARK: - Plan (sketch "05 Exercises 3", 20 Dec)

/// Current setup (opens the plan), "My splits" (edited splits the user named) and the
/// pre-made splits; each split opens a preview to change and use.
struct PlanView: View {
    @Query(filter: #Predicate<Plan> { $0.isCurrent }, sort: \Plan.createdAt, order: .reverse)
    private var current: [Plan]
    @Query(filter: #Predicate<Plan> { $0.isSaved && !$0.isCurrent }, sort: \Plan.createdAt)
    private var mine: [Plan]
    @Environment(\.modelContext) private var context

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                ScreenHeader(title: "Plan")
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if let plan = current.first {
                            NavigationLink {
                                PlanEditView(plan: plan)
                            } label: {
                                InfoRow(label: "Current setup", value: plan.name, detail: plan.cadence.label)
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 23)
                            WeekStrip(plan: plan)
                                .padding(.top, 32)
                        } else {
                            VStack(alignment: .leading, spacing: 0) {
                                Text("Current setup").type(.rounded(12))
                                Text("No plan set").type(.mono(16)).padding(.top, 16)
                                Text("Pick a split below to start from").type(.rounded(12)).padding(.top, 8)
                            }
                            .padding(.top, 23)
                        }

                        // Label 44 pt under the row, splits in Mono 16 32 pt apart.
                        if !mine.isEmpty {
                            Text("My splits").type(.rounded(12))
                                .padding(.top, 44)
                            VStack(alignment: .leading, spacing: 16) {
                                ForEach(mine) { plan in
                                    NavigationLink {
                                        SplitPreviewView(source: .saved(plan))
                                    } label: {
                                        splitRow(plan.name)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.top, 19)
                        }
                        Text("Pre-made splits").type(.rounded(12))
                            .padding(.top, 44)
                        VStack(alignment: .leading, spacing: 16) {
                            ForEach(SplitTemplate.all) { template in
                                NavigationLink {
                                    SplitPreviewView(source: .template(template))
                                } label: {
                                    splitRow(template.name)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.top, 19)
                    }
                    .padding(.bottom, 40)
                }
            }
            .padding(.horizontal, Theme.margin)
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { Plan.clearDrafts(in: context) }
        }
    }

    /// Split name (Mono 16), no arrow (Gorm, 20 Dec: only the current setup row has one).
    private func splitRow(_ name: String) -> some View {
        Text(name).type(.mono(16))
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 16)
            .contentShape(Rectangle())
    }
}

/// "This week": Monday to Sunday, a 32 pt dot a day under its letter. Ink = trained,
/// sage = a planned workout, outline = rest; today has an accent ring. Below: the next
/// planned workout and its day.
struct WeekStrip: View {
    let plan: Plan
    @Query(filter: #Predicate<Workout> { !$0.isActive }, sort: \Workout.date) private var workouts: [Workout]

    var body: some View {
        let days = plan.week(workouts: workouts.map(\.date))
        VStack(alignment: .leading, spacing: 0) {
            Text("This week").type(.rounded(12))
            HStack(spacing: 0) {
                ForEach(days) { day in
                    VStack(spacing: 8) {
                        Text(day.date.formatted(.dateTime.weekday(.narrow).locale(.werks)))
                            .type(.rounded(12))
                        dot(day)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(label(day))
                }
            }
            .padding(.top, 16)
            if let next = days.first(where: { $0.state == .planned }), let name = next.workout {
                Text("Next: \(name) \(next.isToday ? "today" : Cadence.dayText(next.date))")
                    .type(.rounded(12))
                    .padding(.top, 16)
            }
        }
    }

    private func dot(_ day: PlanDay) -> some View {
        ZStack {
            switch day.state {
            case .done: Circle().fill(Theme.ink)
            case .planned: Circle().fill(Theme.sage)
            case .rest: Circle().strokeBorder(Theme.ink.opacity(0.25), lineWidth: 1)
            }
            if day.isToday {
                Circle().strokeBorder(Theme.accent, lineWidth: 2).padding(-4)
            }
        }
        .frame(width: 32, height: 32)
    }

    private func label(_ day: PlanDay) -> String {
        let date = day.date.formatted(.dateTime.weekday(.wide).locale(.werks))
        switch day.state {
        case .done: return "\(date), trained"
        case .planned: return "\(date), \(day.workout ?? "workout") planned"
        case .rest: return "\(date), rest"
        }
    }
}

/// Label (Rounded 12) with its value 19 pt below, as on the plan edit sketch.
private struct PlanField<Content: View>: View {
    let label: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 19) {
            Text(label).type(.rounded(12))
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Split preview

/// A pre-made split or one of "My splits" before it is used. It works on a draft copy, so each
/// workout can be opened and changed (sets, reps, exercises) and the cadence picked. Untouched:
/// "Use this split". Changed: "Save" (sage) and "Save and use", both asking for a name first; the
/// named copy goes under "My splits" on the Plan page. Nothing logged yet: maxes first.
struct SplitPreviewView: View {
    enum Source {
        case template(SplitTemplate)
        case saved(Plan)
    }

    let source: Source

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.showScreen) private var showScreen
    @Query(filter: #Predicate<Plan> { $0.isCurrent }) private var current: [Plan]
    @State private var draft: Plan?
    @State private var original = ""
    @State private var confirmReplace = false
    @State private var confirmRemove = false
    @State private var showWizard = false
    /// Set while the name card is up: true when the split is used after saving.
    @State private var naming: Bool?

    private var saved: Plan? {
        if case .saved(let plan) = source { return plan }
        return nil
    }

    private var edited: Bool { draft.map { $0.signature != original } ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(leading: { BackButton() }, trailing: { EmptyView() })
            ScrollView {
                if let draft { content(draft) }
            }

            if edited {
                Button("Save") { ask(thenUse: false) }
                    .buttonStyle(PillButtonStyle(background: Theme.sage, foreground: Theme.ink))
                Button("Save and use") { ask(thenUse: true) }
                    .buttonStyle(PillButtonStyle())
                    .padding(.top, 16)
                    .padding(.bottom, Theme.bottomInset)
            } else {
                Button("Use this split") { tryUse() }
                    .buttonStyle(PillButtonStyle())
                    .padding(.bottom, Theme.bottomInset)
            }
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .ignoresSafeArea(edges: .bottom)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear(perform: makeDraft)
        .overlay {
            if let thenUse = naming {
                NotesCard(title: "Name your split", placeholder: "Name",
                          text: saved?.name ?? "My \(draft?.name ?? "split")",
                          action: thenUse ? "Save and use" : "Save", singleLine: true) { name in
                    save(as: name)
                    if thenUse { tryUse() }
                } onClosed: { naming = nil }
            }
        }
        .overlay {
            if confirmReplace, let plan = current.first {
                ConfirmCard(title: "Replace current plan",
                            message: "\(plan.name) stops being your plan. \(draft?.name ?? "This split") starts today with \(draft?.orderedWorkouts.first?.name ?? "its first workout"). Logged workouts stay.",
                            action: "Replace and start") {
                    confirmReplace = false
                    use()
                } onCancel: { confirmReplace = false }
            }
            if confirmRemove, let saved {
                ConfirmCard(title: "Remove from my splits",
                            message: "\(saved.name) is removed. Your current plan and logged workouts stay.",
                            action: "Remove") {
                    confirmRemove = false
                    context.delete(saved)
                    try? context.save()
                    dismiss()
                } onCancel: { confirmRemove = false }
            }
        }
        .fullScreenCover(isPresented: $showWizard) {
            StartingWeightsView { done in
                showWizard = false
                if done { make() }
            }
        }
    }

    private func content(_ draft: Plan) -> some View {
        VStack(alignment: .leading, spacing: 29) {
            PlanField(label: saved == nil ? "Split" : "My split") {
                HStack(spacing: 0) {
                    Text(draft.name).type(.mono(16))
                    Spacer(minLength: 8)
                    if edited {
                        Text("Edited").type(.rounded(12)).foregroundStyle(Theme.accent)
                    }
                }
            }
            PlanField(label: "Cadence") {
                Menu {
                    Picker("Cadence", selection: Bindable(draft).cadenceRaw) {
                        ForEach(Cadence.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                } label: {
                    Text(draft.cadence.label).type(.mono(16))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if case .template(let template) = source {
                Text(template.about)
                    .font(Theme.rounded(16))
                    .lineSpacing(4)
            } else if draft.split != draft.name {
                Text("Made from \(draft.split)").type(.rounded(12))
            }
            VStack(alignment: .leading, spacing: 19) {
                HStack(spacing: 0) {
                    Text("Workouts").type(.rounded(12))
                    Spacer(minLength: 8)
                    Text("Tap a workout to change it").type(.rounded(12))
                }
                VStack(alignment: .leading, spacing: 24) {
                    ForEach(draft.orderedWorkouts) { workout in
                        NavigationLink {
                            PlanWorkoutView(workout: workout)
                        } label: {
                            workoutBlock(workout)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if saved != nil {
                Button { confirmRemove = true } label: {
                    Text("Remove from my splits").type(.mono(16))
                        .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 23)
        .padding(.bottom, 40)
    }

    /// Workout name (Mono 16) with an arrow, its exercises below with sets × reps.
    private func workoutBlock(_ workout: PlanWorkout) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                Text(workout.name).type(.mono(16))
                Spacer(minLength: 8)
                IconView(.arrowRight, size: 24)
            }
            .frame(height: 16)
            ForEach(workout.orderedItems) { item in
                HStack(spacing: 0) {
                    GroupDot(group: item.exercise?.category?.name)
                    Text(item.title).type(.rounded(12)).padding(.leading, 12)
                    Spacer(minLength: 8)
                    Text("\(item.sets) × \(item.repsText)").type(.rounded(12))
                }
            }
        }
        .contentShape(Rectangle())
    }

    private func makeDraft() {
        guard draft == nil else { return }
        let made: Plan
        switch source {
        case .template(let template): made = Plan.make(from: template, in: context, current: false)
        case .saved(let plan): made = plan.duplicate(in: context)
        }
        try? context.save()
        draft = made
        original = made.signature
    }

    private func ask(thenUse: Bool) {
        withAnimation(CardMotion.open) { naming = thenUse }
    }

    /// Stores the draft under "My splits" (replacing the split it was opened from) and keeps
    /// editing a fresh draft of it.
    private func save(as name: String) {
        guard let draft else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let keep = draft.duplicate(in: context, name: trimmed.isEmpty ? "My \(draft.split)" : trimmed,
                                   isSaved: true)
        if let saved { context.delete(saved) }
        draft.name = keep.name
        try? context.save()
        original = draft.signature
    }

    private func tryUse() {
        if !current.isEmpty { confirmReplace = true } else { use() }
    }

    private func use() {
        if StartingWeights.needsWizard(in: context) { showWizard = true } else { make() }
    }

    /// The split becomes the plan and starts right away: back to the Plan page's root and
    /// over to the Workout page, where its first workout is Today.
    private func make() {
        guard let draft else { return }
        draft.makeCurrent(in: context)
        self.draft = nil
        dismiss()
        showScreen(.today)
    }
}

// MARK: - Setup wizard

/// Asked once when a split is chosen and nothing is logged yet: best single lifts for bench,
/// squat and deadlift. Laid out like Tracking (Gorm, 20 Dec): label and "Best single lift" in
/// Rounded 12, the weight in Mono 32 with − and + beside it, a line under the rows. At the
/// bottom "Skip" (sage) and "Use these weights".
struct StartingWeightsView: View {
    /// true when the plan should be made (weights used or skipped), false when cancelled.
    var onDone: (Bool) -> Void

    @State private var bench = max(StartingWeights.bench, 60)
    @State private var squat = max(StartingWeights.squat, 80)
    @State private var deadlift = max(StartingWeights.deadlift, 100)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(title: "Your maxes") {
                IconButton(.close, label: "Cancel") { onDone(false) }
            }
            VStack(alignment: .leading, spacing: 32) {
                row("Bench press", $bench)
                row("Squat", $squat)
                row("Deadlift", $deadlift)
            }
            .padding(.top, 29.5)
            Hairline().padding(.top, 34)
            Text("Nothing is logged yet, so the plan sets its starting weights from these. You can change any weight as you train.")
                .font(Theme.rounded(12))
                .frame(maxWidth: 280, alignment: .leading)
                .padding(.top, 24)
            Spacer(minLength: 24)
            Button("Skip") { onDone(true) }
                .buttonStyle(PillButtonStyle(background: Theme.sage, foreground: Theme.ink))
            Button("Use these weights") {
                StartingWeights.save(bench: bench, squat: squat, deadlift: deadlift)
                onDone(true)
            }
            .buttonStyle(PillButtonStyle())
            .padding(.top, 16)
            .padding(.bottom, Theme.bottomInset)
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .ignoresSafeArea(edges: .bottom)
    }

    private func row(_ label: String, _ value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                Text(label).type(.rounded(12))
                Spacer(minLength: 8)
                Text("Best single lift").type(.rounded(12))
            }
            HStack(spacing: 0) {
                Text(value.wrappedValue.formatted(.number.locale(.werks).precision(.fractionLength(1))) + "kg")
                    .type(.mono(32))
                    .contentTransition(.numericText())
                    .animation(.snappy, value: value.wrappedValue)
                Spacer(minLength: 8)
                IconButton(.minus, label: "Less") { value.wrappedValue = max(0, value.wrappedValue - 2.5) }
                IconButton(.plus, label: "More") { value.wrappedValue += 2.5 }
                    .padding(.leading, 24)
            }
            .frame(height: 32)
        }
    }
}

// MARK: - Plan edit (sketch "05 Exercises 4")

struct PlanEditView: View {
    @Bindable var plan: Plan

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var confirmStop = false
    @State private var opened: PlanWorkout?
    @State private var dragging: PersistentIdentifier?
    @State private var dragOffset: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(leading: { BackButton() }, trailing: { EmptyView() })
            ScrollView {
                VStack(alignment: .leading, spacing: 29) {
                    PlanField(label: "Split") { Text(plan.split).type(.mono(16)) }
                    PlanField(label: "Cadence") {
                        Menu {
                            Picker("Cadence", selection: $plan.cadenceRaw) {
                                ForEach(Cadence.allCases) { Text($0.label).tag($0.rawValue) }
                            }
                        } label: {
                            Text(plan.cadence.label).type(.mono(16))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    PlanField(label: "Name the plan") {
                        TextField("Name", text: $plan.name)
                            .font(Theme.mono(16))
                            .frame(height: 16)
                    }
                    PlanField(label: "Workouts") {
                        VStack(alignment: .leading, spacing: 16) {
                            let list = plan.orderedWorkouts
                            ForEach(Array(list.enumerated()), id: \.element.persistentModelID) { index, workout in
                                let lifted = dragging == workout.persistentModelID
                                NavigationLink {
                                    PlanWorkoutView(workout: workout)
                                } label: {
                                    HStack(spacing: 0) {
                                        Text(workout.name).type(.mono(16))
                                        if workout.persistentModelID == plan.next?.persistentModelID {
                                            Text("Next").type(.rounded(12))
                                                .foregroundStyle(Theme.accent)
                                                .padding(.leading, 12)
                                        }
                                        Spacer(minLength: 8)
                                        Text("\(workout.items.count) exercises").type(.rounded(12))
                                            .padding(.trailing, 16)
                                        IconView(.arrowRight, size: 24)
                                    }
                                    .frame(height: 16)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .background(Theme.background.padding(-8))
                                .scaleEffect(lifted ? 1.03 : 1)
                                .shadow(color: .black.opacity(lifted ? 0.18 : 0), radius: lifted ? 14 : 0, y: lifted ? 8 : 0)
                                .offset(y: workoutOffset(index: index, lifted: lifted, list: list))
                                .zIndex(lifted ? 1 : 0)
                                .simultaneousGesture(reorderWorkout(workout, index: index, count: list.count))
                            }
                            Button(action: addWorkout) {
                                HStack(spacing: 8) {
                                    IconView(.plus, size: 16)
                                    Text("Add more").type(.rounded(12))
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 8)
                        }
                    }
                    Button { confirmStop = true } label: {
                        Text("Stop using this plan").type(.mono(16))
                            .foregroundStyle(Theme.accent)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 24)
                }
                .padding(.top, 23)
                .padding(.bottom, 60)
            }
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $opened) { PlanWorkoutView(workout: $0) }
        .onDisappear { try? context.save() }
        .overlay {
            if confirmStop {
                ConfirmCard(title: "Stop using this plan",
                            message: "\(plan.name) and its workouts are removed. Logged workouts stay.",
                            action: "Remove") {
                    confirmStop = false
                    context.delete(plan)
                    try? context.save()
                    dismiss()
                } onCancel: { confirmStop = false }
            }
        }
    }

    /// Long press a workout to lift it, drag to change the rotation; "Next" stays on the
    /// same workout.
    private let pitch: CGFloat = 32

    private func workoutTarget(from: Int, count: Int) -> Int {
        min(max(from + Int((dragOffset / pitch).rounded()), 0), count - 1)
    }

    private func workoutOffset(index: Int, lifted: Bool, list: [PlanWorkout]) -> CGFloat {
        if lifted { return dragOffset }
        guard let dragging, let from = list.firstIndex(where: { $0.persistentModelID == dragging }) else { return 0 }
        let to = workoutTarget(from: from, count: list.count)
        if from < to, index > from, index <= to { return -pitch }
        if from > to, index >= to, index < from { return pitch }
        return 0
    }

    private func reorderWorkout(_ workout: PlanWorkout, index: Int, count: Int) -> some Gesture {
        LongPressGesture(minimumDuration: 0.45)
            .sequenced(before: DragGesture(minimumDistance: 0))
            .onChanged { value in
                guard case .second(true, let drag) = value else { return }
                if dragging == nil {
                    withAnimation(CardMotion.open) { dragging = workout.persistentModelID }
                }
                dragOffset = drag?.translation.height ?? 0
            }
            .onEnded { _ in
                guard dragging == workout.persistentModelID else { return }
                let to = workoutTarget(from: index, count: count)
                let nextID = plan.next?.persistentModelID
                withAnimation(CardMotion.open) {
                    var list = plan.orderedWorkouts
                    let moved = list.remove(at: index)
                    list.insert(moved, at: to)
                    for (order, entry) in list.enumerated() { entry.order = order }
                    if let i = list.firstIndex(where: { $0.persistentModelID == nextID }) { plan.nextIndex = i }
                    dragging = nil
                    dragOffset = 0
                }
                try? context.save()
            }
    }

    private func addWorkout() {
        let workout = PlanWorkout(name: "Workout \(plan.workouts.count + 1)",
                                  order: (plan.workouts.map(\.order).max() ?? -1) + 1)
        context.insert(workout)
        workout.plan = plan
        try? context.save()
        opened = workout
    }
}

// MARK: - Plan workout

/// One workout of a plan: its name, then the base exercises with sets × reps. Tap a row for
/// steppers, swipe it left to remove it, long press and drag it to reorder, + to add an
/// exercise from the add-exercise sheet.
struct PlanWorkoutView: View {
    @Bindable var workout: PlanWorkout

    @Environment(\.modelContext) private var context
    @State private var expanded: PersistentIdentifier?
    @State private var swiped: PersistentIdentifier?
    @State private var showPicker = false
    /// Row lifted by a long press, and how far it has been dragged.
    @State private var dragging: PersistentIdentifier?
    @State private var dragOffset: CGFloat = 0

    private let rowHeight: CGFloat = 48

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(leading: { BackButton() }, trailing: {
                IconButton(.plus, label: "Add exercise") { showPicker = true }
            })
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    TextField("Name", text: $workout.name)
                        .font(Theme.mono(32))
                        .padding(.top, 23)
                    Text("\(workout.items.count) exercises, \(workout.setCount) sets")
                        .type(.rounded(12))
                        .padding(.top, 12)
                    VStack(alignment: .leading, spacing: 0) {
                        let items = workout.orderedItems
                        ForEach(Array(items.enumerated()), id: \.element.persistentModelID) { index, item in
                            let lifted = dragging == item.persistentModelID
                            itemRow(item)
                                .swipeToDelete(id: item.persistentModelID, open: $swiped) {
                                    withAnimation(CardMotion.open) {
                                        context.delete(item)
                                        try? context.save()
                                    }
                                }
                                .scaleEffect(lifted ? 1.03 : 1)
                                .shadow(color: .black.opacity(lifted ? 0.18 : 0), radius: lifted ? 14 : 0, y: lifted ? 8 : 0)
                                .offset(y: rowOffset(index: index, lifted: lifted, items: items))
                                .zIndex(lifted ? 1 : 0)
                                .simultaneousGesture(reorder(item, index: index, count: items.count))
                        }
                    }
                    .padding(.top, 24)
                    if workout.items.isEmpty {
                        Text("No exercises yet. Tap + to add one.")
                            .font(Theme.rounded(16))
                            .opacity(0.6)
                            .padding(.top, 24)
                    }
                }
                .padding(.bottom, 60)
            }
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sensoryFeedback(.impact, trigger: dragging) { _, new in new != nil }
        .onDisappear { try? context.save() }
        .overlay {
            if showPicker {
                AddExerciseSheet(isPresented: $showPicker) { exercise, variant in
                    let item = PlanItem(exercise: exercise, variant: variant,
                                        order: (workout.items.map(\.order).max() ?? -1) + 1,
                                        sets: 3, reps: 10)
                    context.insert(item)
                    item.workout = workout
                    try? context.save()
                } onClosed: {}
            }
        }
    }

    /// The lifted row follows the finger; the rows it passes slide one row the other way.
    private func rowOffset(index: Int, lifted: Bool, items: [PlanItem]) -> CGFloat {
        if lifted { return dragOffset }
        guard let dragging, let from = items.firstIndex(where: { $0.persistentModelID == dragging }) else { return 0 }
        let to = target(from: from, count: items.count)
        if from < to, index > from, index <= to { return -rowHeight }
        if from > to, index >= to, index < from { return rowHeight }
        return 0
    }

    private func target(from: Int, count: Int) -> Int {
        min(max(from + Int((dragOffset / rowHeight).rounded()), 0), count - 1)
    }

    /// Long press (0.45 s) lifts the row, then a drag moves it; letting go drops it in place.
    private func reorder(_ item: PlanItem, index: Int, count: Int) -> some Gesture {
        LongPressGesture(minimumDuration: 0.45)
            .sequenced(before: DragGesture(minimumDistance: 0))
            .onChanged { value in
                guard case .second(true, let drag) = value else { return }
                if dragging == nil {
                    withAnimation(CardMotion.open) {
                        expanded = nil
                        swiped = nil
                        dragging = item.persistentModelID
                    }
                }
                dragOffset = drag?.translation.height ?? 0
            }
            .onEnded { _ in
                guard dragging == item.persistentModelID else { return }
                let to = target(from: index, count: count)
                withAnimation(CardMotion.open) {
                    var list = workout.orderedItems
                    let moved = list.remove(at: index)
                    list.insert(moved, at: to)
                    for (order, entry) in list.enumerated() { entry.order = order }
                    dragging = nil
                    dragOffset = 0
                }
                try? context.save()
            }
    }

    /// Dot, name in capitals and "3 × 10" (Mono 16); open: sets and reps steppers below.
    private func itemRow(_ item: PlanItem) -> some View {
        let id = item.persistentModelID
        let isOpen = expanded == id
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(CardMotion.open) { expanded = isOpen ? nil : id }
            } label: {
                HStack(spacing: 0) {
                    GroupDot(group: item.exercise?.category?.name)
                    Text(item.title.uppercased()).type(.mono(16))
                        .lineLimit(1)
                        .padding(.leading, 12)
                    Spacer(minLength: 8)
                    Text("\(item.sets) × \(item.repsText)").type(.mono(16))
                }
                .frame(height: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if isOpen {
                // Sets on one line; reps and the top of an optional range ("Up to") on the next.
                VStack(alignment: .leading, spacing: 4) {
                    stepper("Sets", value: "\(item.sets)") { item.sets = max(1, item.sets + $0) }
                    HStack(spacing: 0) {
                        stepper("Reps", value: "\(item.reps)") { item.reps = max(1, item.reps + $0) }
                        Spacer(minLength: 16)
                        stepper("Up to", value: item.hasRange ? "\(item.repsMax)" : "–") { change in
                            if change > 0 {
                                item.repsMax = max(item.repsMax, item.reps) + 1
                            } else {
                                item.repsMax = item.repsMax - 1 <= item.reps ? 0 : item.repsMax - 1
                            }
                        }
                    }
                    Text(item.hasRange
                         ? "Weight goes up once every set reaches \(item.repsMax) reps."
                         : "Weight goes up once every set reaches \(item.reps) reps.")
                        .type(.rounded(12))
                        .opacity(0.6)
                }
                .padding(.leading, 24)
                .padding(.bottom, 16)
                .transition(.opacity.combined(with: .offset(y: -8)))
            }
        }
        .background(Theme.background)
    }

    private func stepper(_ label: String, value: String, change: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 8) {
            Text(label).type(.rounded(12)).frame(minWidth: 32, alignment: .leading)
            IconButton(.minus, size: 32, label: "Fewer \(label.lowercased())") { change(-1) }
            Text(value).type(.mono(16)).frame(minWidth: 24)
            IconButton(.plus, size: 32, label: "More \(label.lowercased())") { change(1) }
        }
    }
}
