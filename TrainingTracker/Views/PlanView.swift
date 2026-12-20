import SwiftUI
import SwiftData

// MARK: - Plan (sketch "05 Exercises 3", 20 Dec)

/// Current setup (opens the plan) and the pre-made splits (each opens a preview with
/// "Use this split").
struct PlanView: View {
    @Query(filter: #Predicate<Plan> { $0.isCurrent }, sort: \Plan.createdAt, order: .reverse)
    private var current: [Plan]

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
                        } else {
                            VStack(alignment: .leading, spacing: 0) {
                                Text("Current setup").type(.rounded(12))
                                Text("No plan set").type(.mono(16)).padding(.top, 16)
                                Text("Pick a split below to start from").type(.rounded(12)).padding(.top, 8)
                            }
                            .padding(.top, 23)
                        }

                        // Label 44 pt under the row, splits in Mono 16 32 pt apart.
                        Text("Pre-made splits").type(.rounded(12))
                            .padding(.top, 44)
                        VStack(alignment: .leading, spacing: 16) {
                            ForEach(SplitTemplate.all) { template in
                                NavigationLink {
                                    SplitPreviewView(template: template)
                                } label: {
                                    Text(template.name).type(.mono(16))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .contentShape(Rectangle())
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

/// What a split holds before it is used: cadence, what it is for, and each workout's base
/// exercises. "Use this split" copies it into the current plan (asking for maxes first when
/// nothing is logged yet).
struct SplitPreviewView: View {
    let template: SplitTemplate

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Plan> { $0.isCurrent }) private var current: [Plan]
    @State private var confirmReplace = false
    @State private var showWizard = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(leading: { BackButton() }, trailing: { EmptyView() })
            ScrollView {
                VStack(alignment: .leading, spacing: 29) {
                    PlanField(label: "Split") { Text(template.name).type(.mono(16)) }
                    PlanField(label: "Cadence") { Text(template.cadence.label).type(.mono(16)) }
                    Text(template.about)
                        .font(Theme.rounded(16))
                        .lineSpacing(4)
                    PlanField(label: "Workouts") {
                        VStack(alignment: .leading, spacing: 24) {
                            ForEach(template.days, id: \.name) { day in
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(day.name).type(.mono(16))
                                    ForEach(day.items, id: \.exercise) { item in
                                        HStack(spacing: 0) {
                                            GroupDot(group: item.category)
                                            Text(item.exercise).type(.rounded(12)).padding(.leading, 12)
                                            Spacer(minLength: 8)
                                            Text("\(item.sets) × \(item.reps)").type(.rounded(12))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.top, 23)
                .padding(.bottom, 120)
            }

            Button("Use this split") {
                if !current.isEmpty { confirmReplace = true } else { use() }
            }
            .buttonStyle(PillButtonStyle())
            .padding(.bottom, Theme.bottomInset)
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .ignoresSafeArea(edges: .bottom)
        .toolbar(.hidden, for: .navigationBar)
        .overlay {
            if confirmReplace, let plan = current.first {
                ConfirmCard(title: "Replace current plan",
                            message: "\(plan.name) stops being your plan and \(template.name) takes its place. Logged workouts stay.",
                            action: "Replace") {
                    confirmReplace = false
                    use()
                } onCancel: { confirmReplace = false }
            }
        }
        .fullScreenCover(isPresented: $showWizard) {
            StartingWeightsView { saved in
                showWizard = false
                if saved { make() }
            }
        }
    }

    private func use() {
        if StartingWeights.needsWizard(in: context) { showWizard = true } else { make() }
    }

    private func make() {
        let old = current
        Plan.make(from: template, in: context)
        for plan in old { context.delete(plan) }
        try? context.save()
        dismiss()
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
                            ForEach(plan.orderedWorkouts) { workout in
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
/// steppers, swipe it left to remove it, + to add an exercise from the add-exercise sheet.
struct PlanWorkoutView: View {
    @Bindable var workout: PlanWorkout

    @Environment(\.modelContext) private var context
    @State private var expanded: PersistentIdentifier?
    @State private var swiped: PersistentIdentifier?
    @State private var showPicker = false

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
                        ForEach(workout.orderedItems) { item in
                            itemRow(item)
                                .swipeToDelete(id: item.persistentModelID, open: $swiped) {
                                    withAnimation(CardMotion.open) {
                                        context.delete(item)
                                        try? context.save()
                                    }
                                }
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
                    Text("\(item.sets) × \(item.reps)").type(.mono(16))
                }
                .frame(height: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if isOpen {
                HStack(spacing: 0) {
                    stepper("Sets", value: item.sets) { item.sets = max(1, item.sets + $0) }
                    Spacer(minLength: 16)
                    stepper("Reps", value: item.reps) { item.reps = max(1, item.reps + $0) }
                }
                .padding(.leading, 24)
                .padding(.bottom, 16)
                .transition(.opacity.combined(with: .offset(y: -8)))
            }
        }
        .background(Theme.background)
    }

    private func stepper(_ label: String, value: Int, change: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 8) {
            Text(label).type(.rounded(12))
            IconButton(.minus, size: 40, label: "Fewer \(label.lowercased())") { change(-1) }
            Text("\(value)").type(.mono(16)).frame(minWidth: 24)
            IconButton(.plus, size: 40, label: "More \(label.lowercased())") { change(1) }
        }
    }
}
