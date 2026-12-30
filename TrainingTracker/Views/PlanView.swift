import SwiftUI
import SwiftData

// MARK: - Plan (sketches "Plan section", 20 Dec)

/// "Current plan" (opens the plan), this week's circles with the next workout (or a picked
/// day) below, then "My splits" and "Pre-made plans"; each split opens a preview to change and use.
struct PlanView: View {
    @Query(filter: #Predicate<Plan> { $0.isCurrent }, sort: \Plan.createdAt, order: .reverse)
    private var current: [Plan]
    @Query(filter: #Predicate<Plan> { $0.isSaved && !$0.isCurrent }, sort: \Plan.createdAt)
    private var mine: [Plan]
    @Query(filter: #Predicate<Workout> { !$0.isActive }) private var workouts: [Workout]
    @Query(filter: #Predicate<Workout> { $0.isActive }) private var running: [Workout]
    @Environment(\.modelContext) private var context
    @Environment(\.showScreen) private var showScreen

    /// A workout is due today and none is running (Gorm, 30 Dec: start it from here too).
    private var isDue: Bool {
        guard let plan = current.first, let next = plan.next, !next.items.isEmpty, running.isEmpty else { return false }
        return !plan.isRestDay(workouts: workouts.map(\.date))
    }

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
                                InfoRow(label: "Current plan", value: plan.name, detail: plan.cadence.label)
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 23)
                            WeekStrip(plan: plan)
                                .padding(.top, 34)
                        } else {
                            VStack(alignment: .leading, spacing: 0) {
                                Text("Current plan").type(.rounded(12))
                                Text("No plan set").type(.mono(16)).padding(.top, 16)
                                Text("Pick a split below to get going").type(.rounded(12)).padding(.top, 8)
                            }
                            .padding(.top, 23)
                        }

                        // Splits only while no plan is in use (Gorm, 20 Dec): stop the plan to pick another.
                        if current.isEmpty {
                            // Label 44 pt under the block above, splits in Mono 16 32 pt apart.
                            Text("My splits").type(.rounded(12))
                                .padding(.top, 44)
                            VStack(alignment: .leading, spacing: 24) {
                                ForEach(mine) { plan in
                                    NavigationLink {
                                        SplitPreviewView(source: .saved(plan))
                                    } label: {
                                        splitRow(plan.name, workouts: plan.workouts.count, cadence: plan.cadence)
                                    }
                                    .buttonStyle(.plain)
                                }
                                NavigationLink {
                                    SplitPreviewView(source: .blank)
                                } label: {
                                    HStack(spacing: 8) {
                                        IconView(.plus, size: 16)
                                        Text("Make your own").type(.rounded(12))
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.top, 19)
                            Text("Pre-made plans").type(.rounded(12))
                                .padding(.top, 44)
                            VStack(alignment: .leading, spacing: 24) {
                                ForEach(SplitTemplate.all) { template in
                                    NavigationLink {
                                        SplitPreviewView(source: .template(template))
                                    } label: {
                                        splitRow(template.name, workouts: template.days.count, cadence: template.cadence)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.top, 19)
                        }
                        }
                    .padding(.bottom, 40)
                }
                .scrollFade()
                if isDue {
                    Button("Start a workout") {
                        StartRequest.pending = true
                        showScreen(.today)
                    }
                    .buttonStyle(PillButtonStyle(height: 56))
                    .padding(.top, 8)
                    .padding(.bottom, Theme.bottomInset)
                }
            }
            .ignoresSafeArea(.container, edges: .bottom)
            .padding(.horizontal, Theme.margin)
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { Plan.clearDrafts(in: context) }
        }
    }

    /// Split name (Mono 16), no arrow (Gorm, 20 Dec: only the current plan row has one), and
    /// under it "2 workouts, every other day" (Gorm, 30 Dec).
    private func splitRow(_ name: String, workouts: Int, cadence: Cadence) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(name).type(.mono(16))
            Text("\(workouts) \(workouts == 1 ? "workout" : "workouts"), \(cadence.label.lowercased())")
                .type(.rounded(12))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// "This week": Monday to Sunday as 44 pt circles, edge to edge, the day letter 10 pt below.
/// Ink = trained, sage = a planned workout (once the plan has started), outline = rest; DateMark
/// for today and the picked day. Today is picked on entering (Gorm, 29 Dec); other rest days can't
/// be picked. Below: that day, with what was trained or the workout planned for it. On a rest day
/// today, "Rest day" and the next workout.
struct WeekStrip: View {
    let plan: Plan
    @Query(filter: #Predicate<Workout> { !$0.isActive }, sort: \Workout.date) private var workouts: [Workout]
    /// nil = today.
    @State private var picked: Date?

    var body: some View {
        let days = plan.week(workouts: workouts.map(\.date))
        // From the chosen start day on (Gorm, 30 Dec), not first after the first workout.
        let started = !plan.notStarted(on: .now)
        VStack(alignment: .leading, spacing: 0) {
            Text("This week").type(.rounded(12))
            HStack(spacing: DateMark.gutter) {
                ForEach(days) { day in
                    Button { pick(day, started: started) } label: {
                        VStack(spacing: 10) {
                            circle(day, started: started)
                            Text(day.date.formatted(.dateTime.weekday(.narrow).locale(.werks)))
                                .type(.rounded(12))
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(label(day, started: started))
                }
            }
            .padding(.top, 19)
            detail(days, started: started)
                .padding(.top, 36)
                .id(picked)
                .transition(.opacity)
        }
        .animation(CardMotion.open, value: picked)
    }

    private func isPicked(_ day: PlanDay) -> Bool {
        guard let picked else { return day.isToday }
        return day.date == picked
    }

    private func circle(_ day: PlanDay, started: Bool) -> some View {
        let status: DateMark.Status = day.state == .done ? .logged
            : (day.state == .planned && started) ? .planned : .none
        return DateMark(status: status, isToday: day.isToday, isSelected: isPicked(day))
    }

    /// Trained days show their workout, planned days theirs; an empty day does nothing.
    private func pick(_ day: PlanDay, started: Bool) {
        if day.isToday || picked == day.date { picked = nil; return }
        guard day.state == .done || (day.state == .planned && started) else { return }
        picked = day.date
    }

    @ViewBuilder
    private func detail(_ days: [PlanDay], started: Bool) -> some View {
        if let day = days.first(where: isPicked),
           day.state == .done || (day.state == .planned && started) {
            VStack(alignment: .leading, spacing: 0) {
                Text(Self.dayTitle(day.date)).type(.rounded(12))
                if day.state == .done, let workout = workouts.last(where: { Calendar.current.isDate($0.date, inSameDayAs: day.date) }) {
                    Text(HistoryCalendarView.name(of: workout)).type(.mono(16)).padding(.top, 20)
                    PlanLines(lines: workout.groups.map(PlanLine.init(group:)))
                        .padding(.top, 20)
                } else if let name = day.workout {
                    Text(name).type(.mono(16)).padding(.top, 20)
                    PlanLines(lines: plan.orderedWorkouts.first { $0.name == name }?.orderedItems.map(PlanLine.init(item:)) ?? [])
                        .padding(.top, 20)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                if started, let today = days.first(where: \.isToday) {
                    Text(Self.dayTitle(today.date)).type(.rounded(12))
                    Text("Rest day").type(.mono(16)).padding(.top, 20)
                }
                nextUp(days, started: started)
                    .padding(.top, started ? 36 : 0)
            }
        }
    }

    @ViewBuilder
    private func nextUp(_ days: [PlanDay], started: Bool) -> some View {
        if let next = days.first(where: { $0.state == .planned }), let name = next.workout {
            VStack(alignment: .leading, spacing: 0) {
                Text("Next:").type(.rounded(12))
                if started {
                    Text("\(name) \(next.isToday ? "today" : Cadence.dayText(next.date))")
                        .type(.mono(16)).padding(.top, 20)
                    PlanLines(lines: plan.orderedWorkouts.first { $0.name == name }?.orderedItems.map(PlanLine.init(item:)) ?? [])
                        .padding(.top, 20)
                } else {
                    Text(name).type(.mono(16)).padding(.top, 20)
                    Text("Starts \((plan.startsAt ?? next.date).werksDay)").type(.rounded(12)).padding(.top, 8)
                }
            }
        }
    }

    /// "Wednesday 23 Oct".
    static func dayTitle(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = .werks
        formatter.dateFormat = "EEEE d MMM"
        return formatter.string(from: date)
    }

    private func label(_ day: PlanDay, started: Bool) -> String {
        let date = day.date.formatted(.dateTime.weekday(.wide).locale(.werks))
        switch day.state {
        case .done: return "\(date), trained"
        case .planned where started: return "\(date), \(day.workout ?? "workout") planned"
        default: return date
        }
    }
}

/// One exercise line in a workout list: group dot 16 pt in, name and "4 x 8" in Rounded 12.
struct PlanLine: Identifiable {
    let id = UUID()
    let group: String?
    let title: String
    let detail: String

    init(item: PlanItem) {
        group = item.exercise?.category?.name
        title = item.title
        detail = "\(item.sets) x \(item.repsText)"
    }

    /// One of a ready-made workout's exercises, before anything is made from it.
    init(template item: SplitTemplate.Item) {
        group = item.category
        title = item.exercise
        detail = "\(item.sets) x \(item.reps)"
    }

    /// A logged exercise: working sets x the reps done most often.
    init(group logged: ExerciseGroup) {
        group = logged.exercise.category?.name
        title = logged.title
        let sets = logged.sets.filter { $0.isDone && !$0.isWarmup }
        let counts = Dictionary(grouping: sets.map(\.reps), by: { $0 }).mapValues(\.count)
        let reps = counts.max { $0.value == $1.value ? $0.key < $1.key : $0.value < $1.value }?.key ?? 0
        detail = "\(sets.count) x \(reps)"
    }
}

struct PlanLines: View {
    let lines: [PlanLine]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(lines) { line in
                HStack(spacing: 0) {
                    GroupDot(group: line.group)
                    Text(line.title).type(.rounded(12)).lineLimit(1).padding(.leading, 8)
                    Spacer(minLength: 8)
                    Text(line.detail).type(.rounded(12))
                }
                .frame(height: 12)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 16)
    }
}

/// Mono size for a name in the 361 pt title line: 32, smaller for long names (down to 18).
func titleSize(_ name: String) -> CGFloat {
    max(18, min(32, (361 / (CGFloat(max(name.count, 1)) * 0.62)).rounded(.down)))
}

/// Background fade over the last 66 pt of a list, so rows slide "under" the bottom pills.
struct BottomFade: View {
    var body: some View {
        LinearGradient(stops: [.init(color: Theme.background.opacity(0), location: 0),
                               .init(color: Theme.background, location: 0.85)],
                       startPoint: .top, endPoint: .bottom)
            .frame(height: 66)
            .allowsHitTesting(false)
    }
}

/// Label (Rounded 12) with its value 19 pt below.
struct PlanField<Content: View>: View {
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

/// Cadence in Mono 16; a tap opens the choices.
struct CadenceMenu: View {
    @Binding var raw: String

    var body: some View {
        Menu {
            Picker("Cadence", selection: $raw) {
                ForEach(Cadence.allCases) { Text($0.label).tag($0.rawValue) }
            }
        } label: {
            Text((Cadence(rawValue: raw) ?? .everyOtherDay).label).type(.mono(16))
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// "+ Add workout" / "+ Add exercise": 16 pt plus, Rounded 12, 8 pt apart.
struct AddRow: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                IconView(.plus, size: 16)
                Text(title).type(.rounded(12))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Split preview

/// A pre-made split or one of "My splits" before it is used (sketch "01 Plan - Split preview"):
/// the name in Mono 32, cadence, and every workout with its exercises. It works on a draft copy,
/// so each workout can be opened and changed and workouts added. Untouched: "Use this split".
/// Changed: "Save" (sage) and "Save and use", both asking for a name first; the named copy goes
/// under "My splits" on the Plan page. Nothing logged yet: maxes first.
struct SplitPreviewView: View {
    enum Source {
        case template(SplitTemplate)
        case saved(Plan)
        /// "Make your own" (Gorm, 30 Dec): an empty plan, one workout at a time.
        case blank
    }

    let source: Source

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.showScreen) private var showScreen
    @Query(filter: #Predicate<Plan> { $0.isCurrent }) private var current: [Plan]
    @State private var draft: Plan?
    @State private var original = ""
    /// Set while the "Use this split" card is up: true when it grew out of the pill.
    @State private var using: Bool?
    @State private var startOffset = 0
    @State private var firstIndex = 0
    @State private var confirmRemove = false
    @State private var showWizard = false
    @State private var added: PlanWorkout?
    @State private var addingWorkout = false
    /// Set while the name card is up: true when the split is used after saving.
    @State private var naming: Bool?
    @State private var asking = false
    /// Saving from "Save changes?": the page closes once the split has its name.
    @State private var leaving = false
    @State private var savedAndLeaving = false

    private var saved: Plan? {
        if case .saved(let plan) = source { return plan }
        return nil
    }

    private var isBlank: Bool { if case .blank = source { return true } else { return false } }

    /// Changed since it was opened. Your own plan counts once it has an exercise.
    private var edited: Bool {
        guard let draft else { return false }
        if isBlank, !draft.workouts.contains(where: { !$0.items.isEmpty }) { return false }
        return draft.signature != original
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(leading: {
                IconButton(.arrowLeft, label: "Back") { if edited { asking = true } else { dismiss() } }
            }, trailing: { EmptyView() })
            ScrollView {
                if let draft { content(draft) }
            }
            .scrollFade()
            .overlay(alignment: .bottom) { BottomFade() }

            if edited {
                Button("Save and use") { ask(thenUse: true) }
                    .buttonStyle(PillButtonStyle())
                Button("Save") { ask(thenUse: false) }
                    .buttonStyle(PillButtonStyle.secondary)
                    .padding(.top, 8)
                    .padding(.bottom, Theme.bottomInset)
            } else if draft?.workouts.contains(where: { !$0.items.isEmpty }) == true {
                Button("Use this split") { tryUse(fromPill: true) }
                    .buttonStyle(PillButtonStyle())
                    .padding(.bottom, saved == nil ? Theme.bottomInset : 0)
                // Gorm (28 Dec): removing is its own outlined bottom pill, growing into an
                // Accent confirm card.
                if saved != nil {
                    Button("Remove from my splits") { confirmRemove = true }
                        .buttonStyle(PillButtonStyle.secondary)
                        .padding(.top, 8)
                        .padding(.bottom, Theme.bottomInset)
                }
            }
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .ignoresSafeArea(edges: .bottom)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear(perform: makeDraft)
        .navigationDestination(item: $added) { PlanWorkoutView(workout: $0, isNew: true) }
        .overlay {
            if addingWorkout, let draft {
                AddWorkoutSheet(isPresented: $addingWorkout) { ready in
                    withAnimation(CardMotion.open) { _ = ready.make(in: context, for: draft) }
                    try? context.save()
                } onOwn: { addWorkout(to: draft) }
            }
        }
        .overlay {
            if let thenUse = naming {
                NotesCard(title: "Name your split", placeholder: "Name",
                          text: isBlank ? draft?.name ?? "My plan" : saved?.name ?? "My \(draft?.name ?? "split")",
                          action: "Save", singleLine: true) { name in
                    save(as: name)
                    savedAndLeaving = leaving
                    if thenUse { tryUse(fromPill: false) }
                } onClosed: {
                    naming = nil
                    leaving = false
                    if savedAndLeaving { dismiss() }
                }
            }
        }
        .overlay {
            if let fromPill = using, let draft {
                useCard(draft, fromPill: fromPill)
            }
            if confirmRemove, let saved {
                ConfirmCard(title: "Remove from my splits",
                            message: "\(saved.name) is removed. Your current plan and logged workouts stay.",
                            action: "Remove", fromPill: true, accent: true) {
                    confirmRemove = false
                    context.delete(saved)
                    try? context.save()
                    dismiss()
                } onCancel: { confirmRemove = false }
            }
            if asking {
                SaveChangesCard(message: "The changes to \(draft?.name ?? "this split") aren’t saved yet.") {
                    asking = false
                    leaving = true
                    ask(thenUse: false)
                } onDrop: {
                    asking = false
                    dismiss()
                } onStay: { asking = false }
            }
        }
        .fullScreenCover(isPresented: $showWizard) {
            StartingWeightsView { done in
                showWizard = false
                if done { make() }
            }
        }
    }

    /// Name Mono 32 24 pt under the line; "Cadence" 30 pt below it; "Workouts" 29 pt below that;
    /// workouts 32 pt apart; "Add workout" 32 pt under the last.
    private func content(_ draft: Plan) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(draft.name).type(.mono(titleSize(draft.name)))
                .frame(height: 32, alignment: .leading)
                .padding(.top, 24)
            PlanField(label: "Cadence") {
                CadenceMenu(raw: Bindable(draft).cadenceRaw)
            }
            .padding(.top, 30)
            PlanField(label: "Workouts") {
                VStack(alignment: .leading, spacing: 32) {
                    ForEach(draft.orderedWorkouts) { workout in
                        NavigationLink {
                            PlanWorkoutView(workout: workout)
                        } label: {
                            workoutBlock(workout)
                        }
                        .buttonStyle(.plain)
                    }
                    AddRow(title: "Add workout") { addingWorkout = true }
                }
            }
            .padding(.top, 29)
        }
        .padding(.bottom, 40)
    }

    /// Workout name (Mono 16) with an arrow, its exercises 16 pt below.
    private func workoutBlock(_ workout: PlanWorkout) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 0) {
                Text(workout.name).type(.mono(16))
                Spacer(minLength: 8)
                IconView(.arrowRight, size: 24)
            }
            .frame(height: 16)
            PlanLines(lines: workout.orderedItems.map(PlanLine.init(item:)))
        }
        .contentShape(Rectangle())
    }

    private func addWorkout(to plan: Plan) {
        let workout = PlanWorkout(name: "", order: (plan.workouts.map(\.order).max() ?? -1) + 1)
        context.insert(workout)
        workout.plan = plan
        try? context.save()
        added = workout
    }

    private func makeDraft() {
        guard draft == nil else { return }
        let made: Plan
        switch source {
        case .template(let template): made = Plan.make(from: template, in: context, current: false)
        case .saved(let plan): made = plan.duplicate(in: context)
        case .blank:
            made = Plan(name: "My plan", split: "My plan", cadence: .everyOtherDay, isCurrent: false)
            context.insert(made)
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

    /// Gorm (28 Dec): using a split asks first, on a card with when it starts and which
    /// workout comes first; it replaces the current plan when there is one.
    private func tryUse(fromPill: Bool) {
        startOffset = 0
        firstIndex = 0
        using = fromPill
    }

    private func useCard(_ draft: Plan, fromPill: Bool) -> some View {
        let workouts = draft.orderedWorkouts
        let old = current.first
        let message = old.map { "\($0.name) stops being your plan. Logged workouts stay." }
            ?? "\(draft.name) becomes your plan. Home follows it from the day it starts."
        return ConfirmCard(title: old == nil ? "Use this split" : "Replace current plan",
                           message: message,
                           action: old == nil ? "Start plan" : "Replace and start",
                           fromPill: fromPill,
                           pillLift: fromPill && saved != nil ? 56 : 0) {
            FormStepper(title: "Starts", value: Self.startText(startOffset),
                        onMinus: { startOffset = max(0, startOffset - 1) },
                        onPlus: { startOffset = min(13, startOffset + 1) })
            if workouts.count > 1 {
                FormStepper(title: "First workout",
                            value: workouts[min(firstIndex, workouts.count - 1)].name,
                            onMinus: { firstIndex = (firstIndex + workouts.count - 1) % workouts.count },
                            onPlus: { firstIndex = (firstIndex + 1) % workouts.count })
            }
        } onConfirm: {
            using = nil
            use()
        } onCancel: { using = nil }
    }

    static func startText(_ offset: Int) -> String {
        switch offset {
        case 0: return "Today"
        case 1: return "Tomorrow"
        default:
            let day = Calendar.current.date(byAdding: .day, value: offset, to: .now) ?? .now
            return day.werksDay
        }
    }

    private func use() {
        if StartingWeights.needsWizard(in: context) { showWizard = true } else { make() }
    }

    /// The split becomes the plan from the chosen day, starting with the chosen workout, and
    /// the user lands back on the Plan page (Gorm, 28 Dec: not pushed over to Workout).
    private func make() {
        guard let draft else { return }
        // Today counts from this moment, a later day from its midnight: only workouts after it move
        // the cadence, so the chosen day is always a workout day (Gorm, 30 Dec).
        let calendar = Calendar.current
        let start = startOffset == 0 ? Date.now
            : calendar.date(byAdding: .day, value: startOffset, to: calendar.startOfDay(for: .now))
        draft.makeCurrent(in: context, startsAt: start, firstIndex: firstIndex)
        self.draft = nil
        dismiss()
    }
}

// MARK: - Setup wizard

/// Asked once when a split is chosen and nothing is logged yet: best single lifts for bench,
/// squat and deadlift (sketch "03 Plan - Your maxes"): label in Rounded 12, the weight in Mono 32
/// with − and + at the right, rows 96 pt apart, a note under them. At the bottom "Skip" (sage)
/// and "Use these weights", 8 pt apart.
struct StartingWeightsView: View {
    /// true when the plan should be made (weights used or skipped), false when cancelled.
    var onDone: (Bool) -> Void

    /// Empty until filled in (Gorm, 30 Dec); 0 = not known.
    @State private var bench = StartingWeights.bench
    @State private var squat = StartingWeights.squat
    @State private var deadlift = StartingWeights.deadlift

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(title: "Your maxes") {
                IconButton(.close, label: "Cancel") { onDone(false) }
            }
            VStack(alignment: .leading, spacing: 31) {
                MaxRow(label: "Bench press, heaviest single lift", kg: $bench)
                MaxRow(label: "Squat, heaviest single lift", kg: $squat)
                MaxRow(label: "Deadlift, heaviest single lift", kg: $deadlift)
            }
            .padding(.leading, 16)
            .padding(.top, 23)
            VStack(alignment: .leading, spacing: 12) {
                Text("The plan works out your first weights from these. Fill in the ones you know.")
                Text("Without them you start light, and can change any weight as you train.")
            }
            .font(Theme.rounded(12)).tracking(0.24)
            .frame(maxWidth: 240, alignment: .leading)
            .padding(.leading, 16)
            .padding(.top, 54)
            Spacer(minLength: 24)
            VStack(spacing: 8) {
                let known = bench > 0 || squat > 0 || deadlift > 0
                Button("Use these weights") {
                    StartingWeights.save(bench: bench, squat: squat, deadlift: deadlift)
                    onDone(true)
                }
                .buttonStyle(PillButtonStyle())
                .disabled(!known)
                .opacity(known ? 1 : 0.4)
                Button("Skip") { onDone(true) }
                    .buttonStyle(PillButtonStyle.secondary)
            }
            .padding(.bottom, Theme.bottomInset)
            .hiddenWhileTyping()
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .ignoresSafeArea(edges: .bottom)
    }
}

/// Label (Rounded 12), the weight in Mono 32 21 pt below (tap to type, "Not set" while empty),
/// − and + at the right. From empty, + starts at the empty bar.
private struct MaxRow: View {
    let label: String
    @Binding var kg: Double

    @State private var editing = false
    @State private var draft = ""
    @State private var selection: TextSelection?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 21) {
            Text(label).type(.rounded(12))
            HStack(spacing: 0) {
                if editing {
                    TextField(label, text: $draft, selection: $selection)
                        .type(.mono(32))
                        .keyboardType(.decimalPad)
                        .tint(Theme.accent)
                        .focused($focused)
                        .onAppear { focused = true }
                        .onChange(of: focused) { _, now in
                            if now { selectAll() } else { commit() }
                        }
                        .toolbar {
                            ToolbarItemGroup(placement: .keyboard) {
                                if focused {
                                    Spacer()
                                    Button("Done") { focused = false }
                                }
                            }
                        }
                } else {
                    Text(kg > 0 ? kg.oneDecimal + "kg" : "Not set")
                        .type(.mono(32))
                        .opacity(kg > 0 ? 1 : 0.3)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: kg)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            draft = kg > 0 ? kg.oneDecimal : ""
                            selectAll()
                            editing = true
                        }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint("Type a weight")
                }
                Spacer(minLength: 8)
                IconButton(.minus, size: 32, label: "Less") { kg = kg > 20 ? kg - 2.5 : 0 }
                IconButton(.plus, size: 32, label: "More") { kg = kg > 0 ? kg + 2.5 : 20 }
                    .padding(.leading, 48)
            }
            .frame(height: 32)
        }
    }

    private func selectAll() {
        selection = draft.isEmpty ? nil : TextSelection(range: draft.startIndex..<draft.endIndex)
    }

    private func commit() {
        editing = false
        let text = draft.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        if text.isEmpty { kg = 0 } else if let value = Double(text), value >= 0 { kg = value }
    }
}

// MARK: - Current plan (sketch "11 Plan - Plan edit")

/// The plan in use: its name in Mono 32 (tap to rename), cadence, and the workouts as compact
/// rows 44 pt apart (name, "Next" in Accent, the workout's group dots, arrow). Long press a row to
/// lift it: drag up or down to change the rotation, or onto the trash pill that replaces
/// "Stop using this plan" at the bottom to delete it. Swiping a row left deletes too. Either way
/// a sage "Undo" pill stands in for "Stop using this plan" for 4 s.
struct PlanEditView: View {
    @Bindable var plan: Plan

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var confirmStop = false
    @State private var opened: PlanWorkout?
    @State private var addingWorkout = false
    @State private var dragging: PersistentIdentifier?
    @State private var dragOffset: CGFloat = 0
    @State private var dragPoint: CGPoint = .zero
    @State private var trashFrame: CGRect = .zero
    /// The lifted pill sits centred under the finger; its width.
    private let grabOffset: CGFloat = 0
    @State private var liftedWidth: CGFloat = 381
    @State private var pulledIn = false
    private var pillWidth: CGFloat { pulledIn ? (liftedWidth * 2 / 3).rounded() : liftedWidth }
    /// Deleted by a drop on the trash; removed for good when the Undo pill goes.
    @State private var removed: PlanWorkout?
    @State private var undoTask: Task<Void, Never>?
    @State private var swiped: PersistentIdentifier?
    @FocusState private var renaming: Bool

    private let pitch: CGFloat = 44
    private let space = "planEdit"

    /// More than one workout: the last one can't be deleted (no dead end).
    private var canDelete: Bool { plan.workouts.count - (removed == nil ? 0 : 1) > 1 }
    /// The lifted row reaches the trash: it turns solid.
    private var overTrash: Bool { dragging != nil && canDelete && dragPoint.y - grabOffset + 22 > trashFrame.minY - 8 }
    /// The finger is on the trash: the row folds into a plate.
    private var onTrash: Bool { overTrash && trashFrame.contains(dragPoint) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(leading: { BackButton() }, trailing: { EmptyView() })
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    TextField("Name", text: $plan.name)
                        .font(Theme.mono(titleSize(plan.name)))
                        .frame(height: 32)
                        .focused($renaming)
                        .submitLabel(.done)
                        .autocorrectionDisabled()
                        .padding(.top, 24)
                    Group {
                        PlanField(label: "Cadence") { CadenceMenu(raw: $plan.cadenceRaw) }
                            .padding(.top, 30)
                        PlanField(label: "Workouts") { workoutList }
                            .padding(.top, 29)
                    }
                    .opacity(renaming ? 0.3 : 1)
                }
                .padding(.bottom, 60)
            }
            .scrollFade()
            .scrollDisabled(dragging != nil)
            .overlay(alignment: .bottom) { BottomFade() }
            bottomPill
                .padding(.bottom, Theme.bottomInset)
                .hiddenWhileTyping()
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .ignoresSafeArea(edges: .bottom)
        .coordinateSpace(name: space)
        .overlay(alignment: .topLeading) {
            // The lifted row floats above the list and the pills (sketch "11 Plan - Plan edit"):
            // a pill under the finger; on the trash it folds into a 44 pt plate.
            if let id = dragging, let workout = plan.workouts.first(where: { $0.persistentModelID == id }) {
                // One shape that springs from the row's pill into the plate and back.
                ZStack {
                    Capsule().fill(Theme.background).cardOutline(cornerRadius: 22)
                    row(workout)
                        .padding(.horizontal, 10)
                        .frame(width: pillWidth)
                        .opacity(onTrash ? 0 : 1)
                }
                .frame(width: onTrash ? 44 : pillWidth, height: 44)
                .clipShape(Capsule())
                .shadow(color: .black.opacity(0.16), radius: 16, y: 10)
                .position(x: onTrash ? dragPoint.x : liftedWidth / 2 + Theme.margin - 10,
                          y: dragPoint.y - grabOffset)
                .animation(.spring(response: 0.32, dampingFraction: 0.68), value: onTrash)
                .allowsHitTesting(false)
                // Gorm (21 Dec): once lifted, the pill pulls in to 2/3 of the width, centred.
                .onAppear { withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { pulledIn = true } }
                .onDisappear { pulledIn = false }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { liftedWidth = $0 - 2 * Theme.margin + 20 }
        .animation(CardMotion.open, value: overTrash)
        .animation(CardMotion.open, value: onTrash)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $opened) { PlanWorkoutView(workout: $0, isNew: true) }
        .overlay {
            if addingWorkout {
                AddWorkoutSheet(isPresented: $addingWorkout) { ready in
                    withAnimation(CardMotion.open) { _ = ready.make(in: context, for: plan) }
                    try? context.save()
                } onOwn: { addWorkout() }
            }
        }
        .sensoryFeedback(.impact, trigger: dragging) { _, new in new != nil }
        .sensoryFeedback(.impact(weight: .heavy), trigger: overTrash) { _, new in new }
        .onDisappear {
            finishRemoval()
            if plan.name.trimmingCharacters(in: .whitespaces).isEmpty { plan.name = plan.split }
            try? context.save()
        }
        .overlay {
            if confirmStop {
                ConfirmCard(title: "Stop using this plan",
                            message: "\(plan.name) is kept under My splits. Home goes back to a free workout. Logged workouts stay.",
                            action: "Stop using", fromPill: true, accent: true) {
                    confirmStop = false
                    plan.isCurrent = false
                    plan.isSaved = true
                    try? context.save()
                    dismiss()
                } onCancel: { confirmStop = false }
            }
        }
    }

    // MARK: Bottom pill

    /// "Stop using this plan" (Accent); while a row is lifted, a trash pill (Accent at 35 %,
    /// full when the row is over it); after a drop, "Undo" (sage) for 4 s.
    @ViewBuilder
    private var bottomPill: some View {
        if dragging != nil && canDelete {
            IconView(.delete, size: 40)
                .foregroundStyle(Theme.background)
                .frame(maxWidth: .infinity, minHeight: 80, maxHeight: 80)
                .background(Theme.accent.opacity(overTrash ? 1 : 0.35), in: Capsule())
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(space)) } action: { trashFrame = $0 }
                .transition(.opacity)
        } else if let removed {
            Button("Undo") { undo(removed) }
                .buttonStyle(PillButtonStyle.secondary)
                .transition(.opacity)
        } else {
            Button("Stop using this plan") { confirmStop = true }
                .buttonStyle(PillButtonStyle(background: Theme.accent, foreground: Theme.background))
                .transition(.opacity)
        }
    }

    // MARK: Workouts

    private var workoutList: some View {
        VStack(alignment: .leading, spacing: 0) {
            let list = plan.orderedWorkouts.filter { $0.persistentModelID != removed?.persistentModelID }
            ForEach(Array(list.enumerated()), id: \.element.persistentModelID) { index, workout in
                let lifted = dragging == workout.persistentModelID
                Button { opened = workout } label: { row(workout) }
                    .buttonStyle(.plain)
                    .swipeToDelete(id: workout.persistentModelID, open: $swiped, enabled: canDelete) { remove(workout) }
                    .opacity(lifted ? 0 : 1)
                    .offset(y: offset(index: index, lifted: lifted, list: list))
                    .simultaneousGesture(lift(workout, index: index, count: list.count))
            }
            AddRow(title: "Add workout") {
                finishRemoval()
                addingWorkout = true
            }
                .padding(.top, 22)
        }
    }

    /// Name, "Next" in Accent 16 pt after it, the groups' dots (4 pt apart) 16 pt before the arrow.
    private func row(_ workout: PlanWorkout) -> some View {
        HStack(spacing: 0) {
            Text(workout.name).type(.mono(16))
            if workout.persistentModelID == plan.next?.persistentModelID {
                Text("Next").type(.mono(16))
                    .foregroundStyle(Theme.accent)
                    .padding(.leading, 16)
            }
            Spacer(minLength: 8)
            HStack(spacing: 4) {
                ForEach(groups(of: workout), id: \.self) { GroupDot(group: $0) }
            }
            .padding(.trailing, 16)
            IconView(.arrowRight, size: 24)
        }
        .frame(height: pitch)
        .contentShape(Rectangle())
    }

    private func groups(of workout: PlanWorkout) -> [String] {
        var names: [String] = []
        for item in workout.orderedItems {
            if let name = item.exercise?.category?.name, !names.contains(name) { names.append(name) }
        }
        return Array(names.prefix(3))
    }

    private func target(from: Int, count: Int) -> Int {
        min(max(from + Int((dragOffset / pitch).rounded()), 0), count - 1)
    }

    private func offset(index: Int, lifted: Bool, list: [PlanWorkout]) -> CGFloat {
        if lifted { return dragOffset }
        guard let dragging, !overTrash,
              let from = list.firstIndex(where: { $0.persistentModelID == dragging }) else { return 0 }
        let to = target(from: from, count: list.count)
        if from < to, index > from, index <= to { return -pitch }
        if from > to, index >= to, index < from { return pitch }
        return 0
    }

    private func lift(_ workout: PlanWorkout, index: Int, count: Int) -> some Gesture {
        LongPressGesture(minimumDuration: 0.45)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named(space)))
            .onChanged { value in
                guard case .second(true, let drag) = value else { return }
                if dragging == nil {
                    renaming = false
                    swiped = nil
                    finishRemoval()
                    withAnimation(CardMotion.open) { dragging = workout.persistentModelID }
                }
                if let drag {
                    dragOffset = drag.translation.height
                    dragPoint = drag.location
                }
            }
            .onEnded { _ in
                guard dragging == workout.persistentModelID else { return }
                if overTrash {
                    remove(workout)
                } else {
                    move(from: index, to: target(from: index, count: count))
                }
            }
    }

    private func move(from: Int, to: Int) {
        let nextID = plan.next?.persistentModelID
        withAnimation(CardMotion.open) {
            var list = plan.orderedWorkouts
            let moved = list.remove(at: from)
            list.insert(moved, at: to)
            for (order, entry) in list.enumerated() { entry.order = order }
            if let i = list.firstIndex(where: { $0.persistentModelID == nextID }) { plan.nextIndex = i }
            dragging = nil
            dragOffset = 0
        }
        try? context.save()
    }

    /// Hides the workout and shows Undo; it is deleted when Undo goes (4 s, or another lift).
    private func remove(_ workout: PlanWorkout) {
        withAnimation(CardMotion.open) {
            removed = workout
            dragging = nil
            dragOffset = 0
        }
        undoTask?.cancel()
        undoTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            withAnimation(CardMotion.open) { finishRemoval() }
        }
    }

    private func undo(_ workout: PlanWorkout) {
        undoTask?.cancel()
        withAnimation(CardMotion.open) { removed = nil }
    }

    private func finishRemoval() {
        guard let workout = removed else { return }
        undoTask?.cancel()
        let nextID = plan.next?.persistentModelID
        removed = nil
        context.delete(workout)
        let list = plan.orderedWorkouts.filter { $0.persistentModelID != workout.persistentModelID }
        for (order, entry) in list.enumerated() { entry.order = order }
        plan.nextIndex = list.firstIndex { $0.persistentModelID == nextID } ?? 0
        try? context.save()
    }

    private func addWorkout() {
        let workout = PlanWorkout(name: "", order: (plan.workouts.map(\.order).max() ?? -1) + 1)
        context.insert(workout)
        workout.plan = plan
        try? context.save()
        opened = workout
    }
}

// MARK: - Plan workout (sketches "02/03 Plan - Workout edit")

/// One workout of a plan: its name in Mono 32 (tap to rename; the rest dims while typing), then
/// "Exercises": rows 32 pt apart (dot, name in capitals, "4 × 10"). Tap a row to open it: the
/// trash replaces "4 × 10" and Sets, Reps and "up to" steppers (32 pt, values Mono 32) open below,
/// with the progression rule under them. "+ Add exercise" at the end. A new workout starts with
/// its name being typed. Long press and drag a row to reorder.
struct PlanWorkoutView: View {
    @Bindable var workout: PlanWorkout
    var isNew = false

    @Environment(\.modelContext) private var context
    @State private var expanded: PersistentIdentifier?
    @State private var swiped: PersistentIdentifier?
    @State private var showPicker = false
    @State private var dragging: PersistentIdentifier?
    @State private var dragOffset: CGFloat = 0
    @State private var dragPoint: CGPoint = .zero
    @State private var trashFrame: CGRect = .zero
    @State private var liftedWidth: CGFloat = 381
    @State private var pulledIn = false
    private var pillWidth: CGFloat { pulledIn ? (liftedWidth * 2 / 3).rounded() : liftedWidth }
    @FocusState private var renaming: Bool

    private let rowHeight: CGFloat = 40   // the swipe pill sets the row pitch
    private let space = "planWorkout"

    /// The last exercise stays (no empty workout).
    private var canDelete: Bool { workout.items.count > 1 }
    /// The lifted row reaches the trash pill at the bottom: it turns solid.
    private var overTrash: Bool { dragging != nil && canDelete && dragPoint.y + 22 > trashFrame.minY - 8 }
    /// The finger is on the trash: the row folds into a plate.
    private var onTrash: Bool { overTrash && trashFrame.contains(dragPoint) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(leading: { BackButton() }, trailing: { EmptyView() })
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    TextField("Name", text: $workout.name)
                        .font(Theme.mono(titleSize(workout.name)))
                        .frame(height: 32)
                        .focused($renaming)
                        .submitLabel(.done)
                        .autocorrectionDisabled()
                        .onSubmit {
                            // An empty workout goes straight on to Add exercise (Gorm, 21 Dec).
                            guard workout.items.isEmpty else { return }
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(250))
                                showPicker = true
                            }
                        }
                        .padding(.top, 24)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Exercises").type(.rounded(12))
                        VStack(alignment: .leading, spacing: 0) {
                            let items = workout.orderedItems
                            ForEach(Array(items.enumerated()), id: \.element.persistentModelID) { index, item in
                                let lifted = dragging == item.persistentModelID
                                itemRow(item)
                                    .swipeToDelete(id: item.persistentModelID, open: $swiped,
                                                   enabled: items.count > 1 && expanded != item.persistentModelID) {
                                        withAnimation(CardMotion.open) {
                                            context.delete(item)
                                            try? context.save()
                                        }
                                    }
                                    // Lifted: the row floats above everything as a pill (overlay below).
                                    .opacity(lifted ? 0 : 1)
                                    .offset(y: rowOffset(index: index, lifted: lifted, items: items))
                                    .simultaneousGesture(reorder(item, index: index, count: items.count))
                            }
                        }
                        .padding(.top, 10)
                        AddRow(title: "Add exercise") { showPicker = true }
                            .padding(.top, 26)
                    }
                    .padding(.top, 30)
                    .opacity(renaming ? 0.3 : 1)
                    .disabled(renaming)
                }
                .padding(.bottom, 60)
            }
            .scrollFade()
            .scrollDisabled(dragging != nil)
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .overlay(alignment: .bottom) {
            // While a row is lifted: the list fades out above a trash pill (Accent at 35 %,
            // full when the row is over it), as on the plan page.
            if dragging != nil && canDelete {
                VStack(spacing: 0) {
                    BottomFade()
                    IconView(.delete, size: 40)
                        .foregroundStyle(Theme.background)
                        .frame(maxWidth: .infinity, minHeight: 80, maxHeight: 80)
                        .background(Theme.accent.opacity(overTrash ? 1 : 0.35), in: Capsule())
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(space)) } action: { trashFrame = $0 }
                        .background(Theme.background)
                }
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, Theme.bottomInset)
                .ignoresSafeArea(edges: .bottom)
                .transition(.opacity)
                .allowsHitTesting(false)
            }
        }
        .coordinateSpace(name: space)
        .overlay(alignment: .topLeading) {
            // The lifted row: a pill under the finger; on the trash it folds into a 44 pt plate.
            if let id = dragging, let item = workout.items.first(where: { $0.persistentModelID == id }) {
                ZStack {
                    Capsule().fill(Theme.background).cardOutline(cornerRadius: 22)
                    itemLabel(item, counts: true)
                        .padding(.horizontal, 10)
                        .frame(width: pillWidth)
                        .opacity(onTrash ? 0 : 1)
                }
                .frame(width: onTrash ? 44 : pillWidth, height: 44)
                .clipShape(Capsule())
                .shadow(color: .black.opacity(0.16), radius: 16, y: 10)
                .position(x: onTrash ? dragPoint.x : liftedWidth / 2 + Theme.margin - 10, y: dragPoint.y)
                .animation(.spring(response: 0.32, dampingFraction: 0.68), value: onTrash)
                .allowsHitTesting(false)
                // Gorm (21 Dec): once lifted, the pill pulls in to 2/3 of the width, centred.
                .onAppear { withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { pulledIn = true } }
                .onDisappear { pulledIn = false }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { liftedWidth = $0 - 2 * Theme.margin + 20 }
        .animation(CardMotion.open, value: overTrash)
        .animation(CardMotion.open, value: onTrash)
        .animation(CardMotion.open, value: dragging)
        .sensoryFeedback(.impact(weight: .heavy), trigger: overTrash) { _, new in new }
        .toolbar(.hidden, for: .navigationBar)
        .animation(CardMotion.open, value: renaming)
        .sensoryFeedback(.impact, trigger: dragging) { _, new in new != nil }
        .task {
            // A new workout opens with its name being typed (after the push settles).
            guard isNew && workout.name.isEmpty else { return }
            try? await Task.sleep(for: .milliseconds(350))
            renaming = true
        }
        .onDisappear {
            // Add workout, then straight back: an empty workout would only be in the way on Home.
            if isNew, workout.items.isEmpty,
               (workout.plan?.workouts.count ?? 0) > 1 || workout.plan?.isCurrent == false,
               workout.name.trimmingCharacters(in: .whitespaces).isEmpty {
                let store = context, empty = workout
                empty.plan = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    store.delete(empty)
                    try? store.save()
                }
                return
            }
            if workout.name.trimmingCharacters(in: .whitespaces).isEmpty {
                workout.name = "Workout \((workout.plan?.workouts.count ?? 1))"
            }
            try? context.save()
        }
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

    private func rowOffset(index: Int, lifted: Bool, items: [PlanItem]) -> CGFloat {
        if lifted { return dragOffset }
        guard let dragging, !overTrash, let from = items.firstIndex(where: { $0.persistentModelID == dragging }) else { return 0 }
        let to = target(from: from, count: items.count)
        if from < to, index > from, index <= to { return -rowHeight }
        if from > to, index >= to, index < from { return rowHeight }
        return 0
    }

    private func target(from: Int, count: Int) -> Int {
        min(max(from + Int((dragOffset / rowHeight).rounded()), 0), count - 1)
    }

    private func reorder(_ item: PlanItem, index: Int, count: Int) -> some Gesture {
        LongPressGesture(minimumDuration: 0.45)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named(space)))
            .onChanged { value in
                guard case .second(true, let drag) = value else { return }
                if dragging == nil {
                    renaming = false
                    withAnimation(CardMotion.open) {
                        expanded = nil
                        swiped = nil
                        dragging = item.persistentModelID
                    }
                }
                if let drag {
                    dragOffset = drag.translation.height
                    dragPoint = drag.location
                }
            }
            .onEnded { _ in
                guard dragging == item.persistentModelID else { return }
                if overTrash {
                    // Dropped on the trash: gone (the plate shrinks away with the pill).
                    withAnimation(CardMotion.open) {
                        dragging = nil
                        dragOffset = 0
                        context.delete(item)
                        try? context.save()
                    }
                    return
                }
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

    /// Closed: dot, name in capitals, "4 × 10" (Mono 16), 32 pt row. Open: the trash instead of
    /// the numbers, then Sets, Reps and "up to" with − value + (32 pt icons, Mono 32 values).
    private func itemRow(_ item: PlanItem) -> some View {
        let id = item.persistentModelID
        let isOpen = expanded == id
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Button {
                    withAnimation(CardMotion.open) { expanded = isOpen ? nil : id }
                } label: {
                    itemLabel(item, counts: !isOpen)
                }
                .buttonStyle(.plain)
                // The last exercise stays (Gorm, 20 Dec: no empty workout).
                if isOpen && workout.items.count > 1 {
                    IconButton(.delete, size: 24, label: "Remove \(item.title)") {
                        withAnimation(CardMotion.open) {
                            expanded = nil
                            context.delete(item)
                            try? context.save()
                        }
                    }
                }
            }
            if isOpen {
                VStack(alignment: .leading, spacing: 0) {
                    stepper("Sets", value: "\(item.sets)") { item.sets = max(1, item.sets + $0) }
                        .padding(.top, 6)
                    HStack(alignment: .top, spacing: 0) {
                        stepper("Reps", value: "\(item.reps)") { change in
                            item.reps = max(1, item.reps + change)
                            if item.repsMax > 0 && item.repsMax <= item.reps { item.repsMax = 0 }
                        }
                        stepper("up to", value: "\(item.hasRange ? item.repsMax : item.reps)", dim: !item.hasRange) { change in
                            if change > 0 {
                                item.repsMax = max(item.repsMax, item.reps) + 1
                            } else {
                                item.repsMax = item.repsMax - 1 <= item.reps ? 0 : item.repsMax - 1
                            }
                        }
                        .padding(.leading, 53)
                    }
                    .padding(.top, 24)
                    Text("Weight increases once every set reaches \(item.hasRange ? item.repsMax : item.reps) reps.")
                        .font(Theme.rounded(12)).tracking(0.24)
                        .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                        .frame(width: 170, alignment: .leading)
                        .padding(.top, 23)
                        .padding(.bottom, 20)
                }
                .padding(.leading, 14)
                .transition(.opacity)
            }
        }
        .background(Theme.background)
        // The editor is revealed and hidden by the row's own height, never drawn over the rows below.
        .clipped()
    }

    /// Dot, name in capitals and (closed) "4 × 10", Mono 16, 32 pt high.
    private func itemLabel(_ item: PlanItem, counts: Bool) -> some View {
        HStack(spacing: 0) {
            GroupDot(group: item.exercise?.category?.name)
            TwoLineName(ExerciseName(item.exercise?.name ?? item.title, variant: item.variant?.name))
                .padding(.leading, 12)
            Spacer(minLength: 8)
            if counts {
                Text("\(item.sets) × \(item.repsText)").type(.mono(16))
            }
        }
        // 40 pt, the height of the swipe pill the row sits beside, so opening it doesn't move it.
        .frame(height: rowHeight)
        .contentShape(Rectangle())
    }

    /// Label (Rounded 16) 11 pt over −, the value (Mono 32, right-aligned in 70 pt) and +.
    private func stepper(_ label: String, value: String, dim: Bool = false,
                         change: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(label).type(.rounded(16)).padding(.leading, 2)
            HStack(spacing: 0) {
                IconButton(.minus, size: 32, label: "Fewer \(label)") { change(-1) }
                Text(value).type(.mono(32))
                    .opacity(dim ? 0.4 : 1)
                    .contentTransition(.numericText())
                    .frame(width: 70, alignment: .trailing)
                IconButton(.plus, size: 32, label: "More \(label)") { change(1) }
                    .padding(.leading, 4)
            }
        }
    }
}

/// One day on the week strip and the History calendar (Gorm's "Date Marks" component, 21 Dec).
/// Dots fill their width (7 in a row with 8 pt gutters). The fill is the status: logged = ink,
/// planned = sage, none = a 1 pt sage outline. Today = the left half Accent (all Accent on an
/// empty day). Selected = a 1 pt ink ring on the outer edge, the dot shrunk inside it with a 2 pt
/// gap. Nothing dims.
struct DateMark: View {
    enum Status { case logged, planned, none }
    static let gutter: CGFloat = 8

    let status: Status
    let isToday: Bool
    let isSelected: Bool

    private var colour: Color? {
        switch status {
        case .logged: Theme.ink
        case .planned: Theme.sage
        case .none: nil
        }
    }

    var body: some View {
        ZStack {
            if isSelected {
                Circle()
                    .strokeBorder(Theme.ink, lineWidth: 1)
                    .transition(.scale(scale: 0.86).combined(with: .opacity))
            }
            fill.padding(isSelected ? 3 : 0)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isSelected)
    }

    @ViewBuilder
    private var fill: some View {
        if isToday {
            if let colour {
                HStack(spacing: 0) {
                    Theme.accent
                    colour
                }
                .clipShape(Circle())
            } else {
                Circle().fill(Theme.accent)
            }
        } else if let colour {
            Circle().fill(colour)
        } else {
            Circle().strokeBorder(Theme.sage, lineWidth: 1)
        }
    }
}
