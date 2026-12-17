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
    var onFinish: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(RestTimer.self) private var restTimer
    @State private var showPicker = false
    @State private var picked: LogTarget?
    @State private var logging: LogTarget?
    @State private var showTimer = false
    @State private var confirmFinish = false
    @State private var didOpenPicker = false

    var body: some View {
        let start = workout.startedAt ?? workout.date
        ZStack(alignment: .bottomTrailing) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScreenHeader(title: "Today") {
                        TimerPill { showTimer = true }
                    }

                    HStack {
                        Text("Started \(start.formatted(date: .omitted, time: .shortened))")
                            .font(Theme.label)
                        Spacer()
                        Text(start, style: .timer)
                            .font(Theme.mono(16))
                            .monospacedDigit()
                    }
                    .padding(.top, 14)
                    .padding(.bottom, 28)
                    Hairline()

                    let groups = workout.groups
                    if groups.isEmpty {
                        Text("Tap + to add an exercise.")
                            .font(Theme.label)
                            .foregroundStyle(Theme.secondaryInk)
                            .padding(.vertical, 24)
                    }
                    ForEach(groups) { group in
                        Button {
                            logging = LogTarget(exercise: group.exercise, variant: group.variant)
                        } label: {
                            WorkoutGroupBlock(group: group, workout: workout)
                        }
                        .buttonStyle(.plain)
                        Hairline()
                    }
                }
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, 120)
            }

            Button { showPicker = true } label: {
                LineGlyph(kind: .plus, size: 38)
                    .foregroundStyle(Theme.paper)
                    .frame(width: 80, height: 80)
                    .background(Theme.charcoal, in: Circle())
            }
            .accessibilityLabel("Add exercise")
            .padding(.trailing, Theme.margin)
            .padding(.bottom, Theme.bottomInset)
        }
        .ignoresSafeArea(edges: .bottom)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $logging) { target in
            ExerciseLogView(workout: workout, exercise: target.exercise, variant: target.variant) {
                logging = nil
                confirmFinish = true
            }
        }
        .sheet(isPresented: $showPicker, onDismiss: {
            // Open the logger once the picker has gone.
            if let picked { logging = picked }
            picked = nil
        }) {
            ExercisePickerView { exercise, variant in
                picked = LogTarget(exercise: exercise, variant: variant)
            }
        }
        .overlay {
            if showTimer {
                TimerCard(onClose: { showTimer = false },
                          onEndWorkout: {
                              showTimer = false
                              confirmFinish = true
                          })
            }
        }
        .onAppear {
            // Right after START, go straight to choosing an exercise.
            if workout.sets.isEmpty && !didOpenPicker {
                didOpenPicker = true
                showPicker = true
            }
        }
        .confirmationDialog("End workout?", isPresented: $confirmFinish, titleVisibility: .visible) {
            Button("Finish and save") { onFinish() }
            Button("Discard workout", role: .destructive) {
                restTimer.stop()
                context.delete(workout)
                try? context.save()
            }
            Button("Keep going", role: .cancel) {}
        }
    }
}

/// One exercise in the workout list: name, trend arrow and its sets.
struct WorkoutGroupBlock: View {
    let group: ExerciseGroup
    let workout: Workout

    var body: some View {
        let record = group.recordSet(in: workout)
        // Figma: name 15 pt under the hairline, sets 56 pt apart.
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 15) {
                GroupDot(group: group.exercise.category?.name)
                Text(group.title.uppercased())
                    .font(Theme.mono(16))
                    .tracking(1)
                    .lineLimit(1)
                Spacer()
                if let trend = group.trend(in: workout) {
                    TrendArrow(trend: trend)
                }
            }
            .padding(.bottom, 3)
            VStack(alignment: .leading, spacing: 18) {
                ForEach(Array(group.sets.enumerated()), id: \.element.persistentModelID) { index, set in
                    SetLine(number: index + 1, set: set,
                            isRecord: set.persistentModelID == record?.persistentModelID)
                }
            }
        }
        .padding(.top, 13)
        .padding(.bottom, 15)
        .contentShape(Rectangle())
    }
}

struct TrendArrow: View {
    let trend: Trend

    var body: some View {
        Image(systemName: name)
            .font(.system(size: 22, weight: .ultraLight))
            .accessibilityLabel(label)
    }

    private var name: String {
        switch trend {
        case .up: "arrow.up.right"
        case .same: "arrow.right"
        case .down: "arrow.down.right"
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

/// One set: number, record star, then the big numbers. Sets not logged yet are faded.
struct SetLine<Trailing: View>: View {
    let number: Int
    let set: SetEntry
    let isRecord: Bool
    @ViewBuilder var trailing: Trailing

    var body: some View {
        let kind = set.exercise?.kind ?? .weightReps
        // Figma columns: number at x 16, star at x 45, weight ends at x 187,
        // reps end at x 259; numbers and units are top-aligned like superscripts.
        HStack(alignment: .top, spacing: 0) {
            Text("\(number)")
                .font(Theme.rounded(11, weight: .light))
                .padding(.top, 7)
                .frame(width: 29, alignment: .leading)
            Group {
                if isRecord {
                    Image(systemName: "star").accessibilityLabel("Record")
                } else {
                    Color.clear
                }
            }
            .font(.system(size: 18, weight: .light))
            .frame(width: 18, height: 18)
            .padding(.top, 13)
            if kind.usesWeight { BigValue(value: set.weightKg.oneDecimal, unit: "kg", width: 124, unitWidth: 22) }
            if kind.usesDistance { BigValue(value: set.distanceMeters.clean, unit: "m", width: 124, unitWidth: 22) }
            if kind.usesReps { BigValue(value: "\(set.reps)", unit: "reps", width: 47, unitWidth: 30) }
            if kind.usesTime { BigValue(value: set.seconds.minutesSeconds, unit: "min", width: 100, unitWidth: 30) }
            Spacer(minLength: 0)
            trailing
                .padding(.top, 7)
        }
        .opacity(set.isDone ? 1 : 0.4)
    }
}

extension SetLine where Trailing == EmptyView {
    init(number: Int, set: SetEntry, isRecord: Bool) {
        self.init(number: number, set: set, isRecord: isRecord) { EmptyView() }
    }
}

/// Big mono number with a small unit up to the right.
struct BigValue: View {
    let value: String
    let unit: String
    /// Width of the number, right-aligned.
    var width: CGFloat
    /// Width of the unit, left-aligned.
    var unitWidth: CGFloat

    var body: some View {
        HStack(alignment: .top, spacing: 3) {
            Text(value)
                .font(Theme.title)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: width, alignment: .trailing)
            Text(unit)
                .font(Theme.rounded(10, weight: .light))
                .padding(.top, 7)
                .frame(width: unitWidth, alignment: .leading)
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

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(RestTimer.self) private var restTimer

    @State private var weight: Double = 0
    @State private var reps = 0
    @State private var seconds = 0
    @State private var distance: Double = 0
    @State private var editing: SetEntry?
    @State private var didLoad = false
    @State private var showAim = false
    @State private var showTimer = false
    @State private var noteSet: SetEntry?
    @State private var noteText = ""
    @State private var typing: Field?
    @State private var typedText = ""

    /// Weight step for the − and + buttons.
    static let weightStep = 2.5

    enum Field: String, Identifiable {
        case weight = "Weight", reps = "Reps"
        var id: String { rawValue }
    }

    var body: some View {
        let group = workout.group(exercise, variant)
        let record = group.recordSet(in: workout)
        let aim = exercise.suggestion(variant: variant, before: workout)
        let kind = exercise.kind

        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(title: "") {
                TimerPill { showTimer = true }
            }
            .overlay(alignment: .topLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "arrow.left")
                        .font(.system(size: 30, weight: .ultraLight))
                        .frame(width: 44, height: 44, alignment: .leading)
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
                .padding(.leading, 4)
                .accessibilityLabel("Back")
            }

            HStack(spacing: 15) {
                GroupDot(group: exercise.category?.name)
                Text(group.title.uppercased())
                    .font(Theme.mono(16))
                    .tracking(1)
                    .lineLimit(1)
                Spacer()
                if aim != nil {
                    Button { showAim = true } label: {
                        Image(systemName: "scope")
                            .font(.system(size: 30, weight: .ultraLight))
                            .padding(.trailing, 4)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Aim")
                }
            }
            .frame(height: 34)
            .padding(.top, 15)
            .padding(.bottom, 42)

            // Figma: label caps at y 214 and 326, values 64 pt.
            VStack(spacing: 19) {
                if kind.usesWeight {
                    StepperField(label: perSide ? "Weight per side" : "Weight",
                                 value: weight.oneDecimal,
                                 onMinus: { weight = max(0, weight - Self.weightStep) },
                                 onPlus: { weight += Self.weightStep },
                                 onTap: { startTyping(.weight) })
                }
                if kind.usesReps {
                    StepperField(label: "Reps", value: "\(reps)",
                                 onMinus: { reps = max(0, reps - 1) },
                                 onPlus: { reps += 1 },
                                 onTap: { startTyping(.reps) })
                }
                if kind.usesDistance {
                    StepperField(label: "Distance (m)", value: distance.clean,
                                 onMinus: { distance = max(0, distance - 100) },
                                 onPlus: { distance += 100 })
                }
                if kind.usesTime {
                    StepperField(label: "Time", value: seconds.minutesSeconds,
                                 onMinus: { seconds = max(0, seconds - 15) },
                                 onPlus: { seconds += 15 })
                }
            }
            .padding(.bottom, 20)

            Hairline()

            Text("Sets")
                .font(Theme.label)
                .padding(.top, 23)
                .padding(.bottom, 24)

            ScrollView {
                VStack(spacing: 18) {
                    ForEach(Array(group.sets.enumerated()), id: \.element.persistentModelID) { index, set in
                        SetLine(number: index + 1, set: set,
                                isRecord: set.persistentModelID == record?.persistentModelID) {
                            Button {
                                noteText = set.notes
                                noteSet = set
                            } label: {
                                Image(systemName: set.notes.isEmpty ? "plus.bubble" : "text.bubble")
                                    .font(.system(size: 18, weight: .light))
                                    .frame(width: 44, height: 30, alignment: .trailing)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Note")
                        }
                        .background(editing?.persistentModelID == set.persistentModelID ? Theme.sage.opacity(0.6) : .clear)
                        .contentShape(Rectangle())
                        .onTapGesture { edit(set) }
                        .contextMenu {
                            Button("Delete set", systemImage: "trash", role: .destructive) { delete(set) }
                        }
                    }
                }
            }

            Button(editing == nil ? "Log set" : "Update set") { logSet(group) }
                .buttonStyle(PillButtonStyle())
                .padding(.top, 8)
        }
        .padding(.horizontal, Theme.margin)
        .padding(.bottom, Theme.bottomInset)
        .ignoresSafeArea(edges: .bottom)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            loadStartingValues(group: group, aim: aim)
        }
        .overlay {
            if showAim, let aim {
                AimCard(title: group.title, aim: aim,
                        previous: exercise.previousSets(variant: variant, before: workout),
                        perSide: perSide,
                        onClose: { showAim = false },
                        onAddSets: { addAimSets(aim) })
            }
            if showTimer {
                TimerCard(onClose: { showTimer = false },
                          onEndWorkout: {
                              showTimer = false
                              onEndWorkout()
                          })
            }
        }
        .alert("Note", isPresented: Binding(get: { noteSet != nil }, set: { if !$0 { noteSet = nil } })) {
            TextField("Note for this set", text: $noteText)
            Button("Save") { noteSet?.notes = noteText }
            Button("Cancel", role: .cancel) {}
        }
        .alert(typing?.rawValue ?? "", isPresented: Binding(get: { typing != nil }, set: { if !$0 { typing = nil } })) {
            TextField(typing?.rawValue ?? "", text: $typedText)
                .keyboardType(typing == .weight ? .decimalPad : .numberPad)
            Button("OK") { finishTyping() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var perSide: Bool { variant?.isPerSide ?? false }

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
    private func logSet(_ group: ExerciseGroup) {
        if let set = editing {
            store(into: set)
            editing = nil
            return
        }
        if let planned = group.sets.first(where: { !$0.isDone }) {
            store(into: planned)
            planned.isDone = true
            planned.completedAt = .now
        } else {
            let set = SetEntry(workout: workout, exercise: exercise, variant: variant, order: workout.nextOrder,
                               weightKg: weight, reps: reps, seconds: seconds, distanceMeters: distance,
                               isDone: true)
            set.completedAt = .now
            context.insert(set)
        }
        try? context.save()
        restTimer.start(seconds: exercise.defaultRestSeconds)

        // Move on to the next planned set's numbers, if there is one.
        if let next = workout.group(exercise, variant).sets.first(where: { !$0.isDone }) {
            load(next)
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

    /// Adds the aim's sets (as many as last time's working sets) as planned sets.
    private func addAimSets(_ aim: Suggestion) {
        let count = max(1, exercise.previousSets(variant: variant, before: workout).filter { !$0.isWarmup }.count)
        let aimWeight = aim.weightKg > 0 ? aim.weightKg : weight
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

    private func startTyping(_ field: Field) {
        typedText = field == .weight ? weight.clean : "\(reps)"
        typing = field
    }

    private func finishTyping() {
        let text = typedText.replacingOccurrences(of: ",", with: ".")
        switch typing {
        case .weight: if let value = Double(text), value >= 0 { weight = value }
        case .reps: if let value = Int(text), value >= 0 { reps = value }
        case nil: break
        }
    }
}

/// "Weight" label, − and + buttons around a big number. Tap the number to type it.
struct StepperField: View {
    let label: String
    let value: String
    var onMinus: () -> Void
    var onPlus: () -> Void
    var onTap: (() -> Void)?

    var body: some View {
        // Figma: − at x 22, number 64 pt ending at x 282, + ending at x 371.
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(Theme.label)
            HStack(spacing: 0) {
                Button(action: onMinus) {
                    LineGlyph(kind: .minus, size: 46)
                        .padding(.leading, 6)
                        .frame(width: 60, height: 76, alignment: .leading)
                }
                .accessibilityLabel("Less")
                Spacer(minLength: 0)
                Text(value)
                    .font(Theme.mono(64))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .onTapGesture { onTap?() }
                Color.clear.frame(width: 45, height: 1)
                Button(action: onPlus) {
                    LineGlyph(kind: .plus, size: 42)
                        .padding(.trailing, 6)
                        .frame(width: 50, height: 76, alignment: .trailing)
                }
                .accessibilityLabel("More")
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Aim card

/// Today's suggested weight and reps, with a button that adds them as planned sets.
struct AimCard: View {
    let title: String
    let aim: Suggestion
    let previous: [SetEntry]
    let perSide: Bool
    var onClose: () -> Void
    var onAddSets: () -> Void

    var body: some View {
        ZStack(alignment: .top) {
            Theme.background.opacity(0.7)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)

            // Figma: card from y 128, 32 pt padding, weight and reps right-aligned on each other.
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Aim for")
                        Text(title.uppercased())
                    }
                    .font(Theme.mono(16))
                    Spacer()
                    CloseButton(action: onClose)
                        .offset(x: 8, y: -8)
                }

                VStack(alignment: .leading, spacing: -12) {
                    if aim.weightKg > 0 {
                        aimValue(aim.weightKg.oneDecimal, unit: perSide ? "kg/side" : "kg")
                    }
                    aimValue("\(aim.reps)", unit: "reps")
                }
                .padding(.top, 44)

                VStack(alignment: .leading, spacing: 0) {
                    Text(aim.reason)
                    if let date = previous.first?.workout?.date {
                        Text("Last · \(date.formatted(.dateTime.day().month())) – \(previous.map(\.summary).joined(separator: ", "))")
                    }
                }
                .font(Theme.rounded(11, weight: .light))
                .padding(.top, -4)

                Button("Add sets", action: onAddSets)
                    .buttonStyle(PillButtonStyle(height: 64, cornerRadius: 14))
                    .padding(.top, 23)
            }
            .padding(.horizontal, 32)
            .padding(.top, 24)
            .padding(.bottom, 32)
            .foregroundStyle(Theme.ink)
            .background(Theme.sage, in: RoundedRectangle(cornerRadius: 36))
            .shadow(color: .black.opacity(0.12), radius: 20, y: 8)
            .padding(.horizontal, Theme.margin)
            .padding(.top, 69)
        }
    }

    private func aimValue(_ value: String, unit: String) -> some View {
        HStack(alignment: .top, spacing: 4) {
            Text(value)
                .font(Theme.mono(64))
                .monospacedDigit()
                .frame(width: 154, alignment: .trailing)
            Text(unit)
                .font(Theme.rounded(14, weight: .light))
                .padding(.top, 10)
        }
    }
}

struct CloseButton: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 26, weight: .ultraLight))
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close")
    }
}

// MARK: - Rest timer

/// Charcoal pill showing the rest countdown. Tap to open the timer card.
struct TimerPill: View {
    var action: () -> Void
    @Environment(RestTimer.self) private var timer

    var body: some View {
        Button(action: action) {
            TimerText(timer: timer)
                .font(Theme.title)
                .monospacedDigit()
                .foregroundStyle(Theme.paper)
                .frame(width: 176, height: 56)
                .background(Theme.charcoal, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Rest timer")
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

/// Timer controls and the End workout button.
struct TimerCard: View {
    var onClose: () -> Void
    var onEndWorkout: () -> Void

    @Environment(RestTimer.self) private var timer
    @AppStorage("defaultRestSeconds") private var defaultRest = 120

    var body: some View {
        ZStack {
            Theme.background.opacity(0.7)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)

            // Figma: card from y 58 to 615 over the header, clock 96 pt, End workout at the bottom.
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("TIMER").font(Theme.mono(16))
                        Spacer()
                        CloseButton(action: onClose)
                            .offset(x: 8)
                    }
                    .frame(height: 44)

                    TimerText(timer: timer)
                        .font(Theme.mono(96))
                        .monospacedDigit()
                        .frame(maxWidth: .infinity)
                        .padding(.top, 30)

                    HStack {
                        iconButton("square", label: "Stop") { timer.stop() }
                        Spacer()
                        if timer.isPaused {
                            iconButton("play", label: "Resume") { timer.resume() }
                        } else {
                            iconButton("pause", label: "Pause") { timer.pause() }
                        }
                        Spacer()
                        iconButton("arrow.counterclockwise", label: "Restart") {
                            if timer.totalSeconds > 0 { timer.reset() } else { timer.start(seconds: defaultRest) }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.top, 27)

                    Text("Change")
                        .font(Theme.label)
                        .padding(.top, 22)
                    changeRow(sign: 1)
                        .padding(.top, 16)
                    changeRow(sign: -1)
                        .padding(.top, 28)
                }
                .padding(.horizontal, 31)
                .padding(.top, 15)
                .padding(.bottom, 35)
                .foregroundStyle(Theme.paper)
                .background(Theme.charcoal, in: RoundedRectangle(cornerRadius: 36))
                .shadow(color: .black.opacity(0.2), radius: 20, y: 8)

                Spacer()

                Button("End workout", action: onEndWorkout)
                    .buttonStyle(PillButtonStyle(background: Theme.accent))
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, Theme.bottomInset)
            .ignoresSafeArea(edges: .bottom)
        }
    }

    private func iconButton(_ name: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 42, weight: .ultraLight))
                .frame(width: 56, height: 56)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    /// "+ 15 60" or "− 15 60". Adding time with no timer running starts one.
    private func changeRow(sign: Int) -> some View {
        HStack {
            Image(systemName: sign > 0 ? "plus" : "minus")
                .font(.system(size: 22, weight: .ultraLight))
            Spacer()
            ForEach([15, 60], id: \.self) { step in
                Button {
                    let change = sign * step
                    if !timer.isActive {
                        if change > 0 { timer.start(seconds: change) }
                    } else {
                        timer.add(change)
                    }
                } label: {
                    Text("\(step)")
                        .font(Theme.mono(64))
                        .frame(width: 100, alignment: .trailing)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(sign > 0 ? "Add \(step) seconds" : "Remove \(step) seconds")
            }
        }
    }
}

// MARK: - Glyphs

/// Thin − and + drawn as 1.5 pt lines, like the sketches (SF Symbols are heavier).
struct LineGlyph: View {
    enum Kind { case minus, plus }
    let kind: Kind
    let size: CGFloat
    var weight: CGFloat = 1.5

    var body: some View {
        ZStack {
            Rectangle().frame(width: size, height: weight)
            if kind == .plus {
                Rectangle().frame(width: weight, height: size)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Formatting

extension Double {
    /// "37.5", "20.0"
    var oneDecimal: String { formatted(.number.precision(.fractionLength(1))) }
}

extension Int {
    /// "1:05"
    var minutesSeconds: String { "\(self / 60):" + String(format: "%02d", self % 60) }
}
