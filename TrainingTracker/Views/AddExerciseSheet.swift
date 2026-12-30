import SwiftUI
import SwiftData

/// Sketches "02 Today - Workout 5/6/7" (19 Dec): a charcoal sheet that rises over the workout
/// (which stays visible, faded) instead of taking the whole screen. "Add exercise" with an X,
/// muscle-group chips to filter (tap one to show only that group, tap it again for all), then
/// the exercises, most used first. An exercise with variants opens them in place (Standard,
/// Single leg …) while the others dim.
struct AddExerciseSheet: View {
    @Binding var isPresented: Bool
    /// Grows out of the workout page's 80 pt + button (Gorm 28 Dec: same motion as the End
    /// workout card); otherwise it slides up.
    var fromButton = false
    var onPick: (Exercise, Variant?) -> Void
    var onClosed: () -> Void
    /// Set when the sheet opened by starting a workout: the X (or a tap beside it) calls the
    /// workout off instead of closing onto an empty one (Gorm, 30 Dec).
    var onCancel: (() -> Void)? = nil
    /// Set for an empty workout: a pill at the bottom opens the ready-made workouts, with these of
    /// the plan's own first (Gorm, 30 Dec).
    var planned: [PlanWorkout]? = nil
    var onReadyMade: (ReadyMadePick) -> Void = { _ in }
    /// "Add exercise", or "Swap exercise" when picking a stand-in for today.
    var title = "Add exercise"
    /// The exercise being swapped out: the sheet opens on its muscle group, closest matches first.
    var replacing: Exercise? = nil

    @Query(sort: \ExerciseCategory.sortOrder) private var categories: [ExerciseCategory]
    @Query(sort: \Exercise.name) private var all: [Exercise]
    @State private var shown = false
    @State private var filter: String?
    @State private var open: PersistentIdentifier?
    @State private var showNew = false
    /// Search takes over the title row (Gorm, 30 Dec), as on the Exercises page.
    @State private var searching = false
    @State private var query = ""
    /// The ready-made workouts stand in for the exercises; the X goes back to them.
    @State private var browsing = false
    @FocusState private var searchFocused: Bool

    /// Figma: the sheet's top edge at y 132.
    private static let top: CGFloat = 132

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            // Screen coordinates (safe area ignored): the + is 80 pt, 16 pt in from the right.
            let button = CGRect(x: w - Theme.margin - 80, y: h - Theme.bottomInset - 80, width: 80, height: 80)
            let full = CGRect(x: 0, y: Self.top, width: w, height: h - Self.top + 60)
            let r = fromButton && !shown ? button : full
            ZStack(alignment: .top) {
                Theme.background.opacity(shown ? 0.7 : 0)
                    .onTapGesture { dismiss() }

                sheet
                    .frame(width: w, height: h - Self.top, alignment: .topLeading)
                    .background(Theme.charcoal)
                    .mask {
                        RoundedRectangle(cornerRadius: 40)
                            .frame(width: r.width, height: r.height)
                            .position(x: r.midX, y: r.midY - Self.top)
                    }
                    .offset(y: Self.top)
                    .offset(y: fromButton || shown ? 0 : 900)
                    .cardShadow(shown)
            }
        }
        .ignoresSafeArea()
        .onAppear {
            if let group = replacing?.category?.name { filter = group }
            withAnimation(fromButton ? CardMotion.grow : CardMotion.open) { shown = true }
        }
        .fullScreenCover(isPresented: $showNew) { ExerciseEditView(exercise: nil) }
    }

    /// The charcoal sheet's content: title + X, chips, the list.
    private var sheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                if searching {
                    IconView(.search, size: 40).padding(.leading, -8)
                    TextField("", text: $query,
                              prompt: Text("Search for an exercise").foregroundStyle(Theme.paper.opacity(0.5)))
                        .font(Theme.mono(16))
                        .tint(Theme.accent)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .focused($searchFocused)
                        .onAppear { searchFocused = true }
                        .padding(.leading, 8)
                } else {
                    Text(browsing ? "Ready-made workouts" : title).type(.mono(16))
                }
                Spacer(minLength: 8)
                if !searching && !browsing {
                    IconButton(.search, label: "Search") {
                        withAnimation(CardMotion.open) { searching = true; open = nil }
                    }
                    .padding(.trailing, 8)
                }
                IconButton(.close, label: closeLabel) {
                    if browsing {
                        withAnimation(CardMotion.open) { browsing = false }
                    } else if searching {
                        searchFocused = false
                        withAnimation(CardMotion.open) { searching = false; open = nil }
                        query = ""
                    } else {
                        dismiss()
                    }
                }
                .padding(.trailing, -12)
            }
            .frame(height: 16)
            .padding(.top, 32)
            .buildIn(0, shown: shown)

            if browsing {
                ReadyMadeList(planned: planned ?? [], action: "Start this workout") { pick in
                    onReadyMade(pick)
                    close()
                }
                .transition(.opacity)
            } else {
                exerciseContent
            }
        }
        .padding(.horizontal, 32)
        .foregroundStyle(Theme.paper)
    }

    private var closeLabel: String {
        if searching { return "Close search" }
        return browsing ? "Back to exercises" : "Close"
    }

    /// Chips, the exercises, and for an empty workout the way to the ready-made ones.
    @ViewBuilder private var exerciseContent: some View {
        if !searching {
            chips
                .padding(.top, 45)
                .buildIn(1, shown: shown)
        }

        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if searching {
                    ForEach(hits) { row($0) }
                    if hits.isEmpty {
                        Text("No exercise matches \u{201C}\(trimmed)\u{201D}.")
                            .paragraph(.rounded(16))
                            .opacity(0.6)
                            .padding(.vertical, 12)
                    }
                } else if filter == nil && !yours.isEmpty {
                    label("Used before")
                    ForEach(yours) { row($0) }
                    label("All others").padding(.top, 24)
                    ForEach(others) { row($0) }
                } else {
                    ForEach(exercises) { row($0) }
                }
                Button { showNew = true } label: {
                    HStack(spacing: 8) {
                        IconView(.plus, size: 16)
                        Text("New exercise").type(.rounded(12))
                    }
                    .frame(height: 40)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .opacity(open == nil ? 1 : 0.4)
                .padding(.top, 8)
            }
            .padding(.top, 36)
            .padding(.bottom, planned != nil && !searching ? 8 : 48 + Theme.bottomInset)
        }
        .scrollFade()
        .scrollIndicators(.hidden)
        .buildIn(2, shown: shown)

        if planned != nil && !searching {
            Button("Ready-made workout") {
                withAnimation(CardMotion.open) { browsing = true; open = nil }
            }
            .buttonStyle(PillButtonStyle(foreground: Theme.paper, outlined: true))
            .padding(.top, 8)
            .padding(.bottom, 32)
            .buildIn(3, shown: shown)
        }
    }

    // MARK: Chips

    /// 32 pt pills, 1 pt Base A outline, 12 pt dot 9 pt in, Mono 16 name; 4 pt apart, rows 6 apart.
    /// With one picked: it fills white, the others dim.
    private var chips: some View {
        FlowRows(spacing: 4, rowSpacing: 6) {
            ForEach(categories) { category in
                let picked = filter == category.name
                let dimmed = filter != nil && !picked
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                        filter = picked ? nil : category.name
                        open = nil
                    }
                } label: {
                    HStack(spacing: 10) {
                        GroupDot(group: category.name)
                        Text(category.name).type(.mono(16))
                    }
                    .padding(.leading, 9)
                    .padding(.trailing, 9)
                    .frame(height: 32)
                    .foregroundStyle(picked ? Theme.charcoal : Theme.paper)
                    .background(Capsule().fill(picked ? Color.white : .clear))
                    .overlay(Capsule().strokeBorder(Theme.paper, lineWidth: 1).opacity(picked ? 0 : 1))
                    .opacity(dimmed ? 0.35 : 1)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Rows

    /// Unfiltered: every exercise A to Z (sketch "Add Excersise - Unfiltered"). Filtered: only
    /// the picked group, most used first (by logged sets), then by name.
    /// Swapping: the exercise itself is left out, and the closest matches lead (same movement,
    /// then same equipment; see `Exercise.likeness`), then most used.
    private var exercises: [Exercise] {
        let pool = all.filter { $0.persistentModelID != replacing?.persistentModelID }
        guard filter != nil else { return pool.sorted { $0.name < $1.name } }
        let target = replacing?.name
        let group: [Exercise] = pool.filter { $0.category?.name == filter }
        return Self.ranked(group) { exercise in
            guard let target else { return 0 }
            return Double(exercise.likeness(to: target))
        }
    }

    /// Best score first, then most used (by logged sets), then by name. In plain steps: as one
    /// chain the compiler gave up on it.
    private static func ranked(_ list: [Exercise], score: (Exercise) -> Double) -> [Exercise] {
        struct Ranked {
            let exercise: Exercise
            let score: Double
            let used: Int
        }
        var rows: [Ranked] = []
        for exercise in list {
            rows.append(Ranked(exercise: exercise, score: score(exercise), used: exercise.sets.count))
        }
        rows.sort { (a: Ranked, b: Ranked) -> Bool in
            if a.score != b.score { return a.score > b.score }
            if a.used != b.used { return a.used > b.used }
            return a.exercise.name < b.exercise.name
        }
        return rows.map { $0.exercise }
    }

    /// Unfiltered, the exercises already trained lead, most used first (Gorm, 30 Dec).
    private var yours: [Exercise] {
        let trained: [Exercise] = exercises.filter { !$0.sets.isEmpty }
        return Self.ranked(trained) { _ in 0 }
    }

    private var others: [Exercise] { exercises.filter { $0.sets.isEmpty } }

    private var trimmed: String { query.trimmingCharacters(in: .whitespaces) }

    /// Every word typed has to be in the name or one of its other names ("skull crusher" finds
    /// Lying Triceps Extension); names that start with the text come first.
    private var hits: [Exercise] {
        let pool = all.filter { $0.persistentModelID != replacing?.persistentModelID }
        guard !trimmed.isEmpty else { return yours + others }
        let text: String = trimmed.lowercased()
        let words: [String] = text.split(separator: " ").map { String($0) }
        var first: [Exercise] = []
        var rest: [Exercise] = []
        for exercise in pool {
            var names: [String] = [exercise.name]
            if let entry = ExerciseLibrary.entry(for: exercise.name) { names.append(contentsOf: entry.aliases) }
            let isHit = names.contains { (name: String) -> Bool in
                words.allSatisfy { (word: String) -> Bool in name.localizedCaseInsensitiveContains(word) }
            }
            guard isHit else { continue }
            if exercise.name.lowercased().hasPrefix(text) { first.append(exercise) } else { rest.append(exercise) }
        }
        return first + rest
    }

    private func label(_ text: String) -> some View {
        Text(text).type(.rounded(12)).opacity(0.6).padding(.bottom, 10)
    }

    /// 40 pt rows: 12 pt dot at x 32, Mono 16 name in capitals at x 52. Variants open below.
    @ViewBuilder private func row(_ exercise: Exercise) -> some View {
        let id = exercise.persistentModelID
        let isOpen = open == id
        Button {
            if exercise.variants.isEmpty {
                pick(exercise, nil)
            } else {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.85)) { open = isOpen ? nil : id }
            }
        } label: {
            HStack(spacing: 9) {
                GroupDot(group: exercise.category?.name)
                TwoLineName(exercise.shown)
                Spacer(minLength: 0)
            }
            .frame(height: exercise.shown.detail == nil ? 40 : 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(open == nil || isOpen ? 1 : 0.4)

        if isOpen {
            VStack(alignment: .leading, spacing: 0) {
                variantRow("Standard") { pick(exercise, nil) }
                ForEach(exercise.variants.sorted { $0.name < $1.name }) { variant in
                    variantRow(variant.name) { pick(exercise, variant) }
                }
            }
            .padding(.leading, 20)
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    private func variantRow(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title.uppercased()).type(.mono(16))
                IconView(.arrowRight, size: 24)
                Spacer(minLength: 0)
            }
            .frame(height: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func pick(_ exercise: Exercise, _ variant: Variant?) {
        onPick(exercise, variant)
        close()
    }

    private func dismiss() {
        if let onCancel { onCancel() } else { close() }
    }

    private func close() {
        withAnimation(fromButton ? CardMotion.shrink : CardMotion.close) { shown = false } completion: {
            isPresented = false
            onClosed()
        }
    }
}

/// Lays its children out left to right, wrapping to a new row when one doesn't fit.
struct FlowRows: Layout {
    var spacing: CGFloat = 4
    var rowSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = arrange(subviews, width: width)
        let height = rows.map(\.height).reduce(0, +) + rowSpacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + rowSpacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let extra = rows[rows.count - 1].indices.isEmpty ? size.width : size.width + spacing
            if rows[rows.count - 1].width + extra > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            let isFirst = rows[rows.count - 1].indices.isEmpty
            rows[rows.count - 1].indices.append(index)
            rows[rows.count - 1].width += isFirst ? size.width : size.width + spacing
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
        }
        return rows
    }
}

extension AddExerciseSheet {
    /// The same sheet with another title ("Swap").
    func title(_ text: String) -> AddExerciseSheet {
        var copy = self
        copy.title = text
        return copy
    }
}

extension AddExerciseSheet {
    /// Offers the ready-made workouts, the plan's own first (nil: not offered).
    func offering(_ planned: [PlanWorkout]?, onPick: @escaping (ReadyMadePick) -> Void) -> AddExerciseSheet {
        var copy = self
        copy.planned = planned
        copy.onReadyMade = onPick
        return copy
    }

    /// The X calls the workout off (nil: it only closes the sheet).
    func cancelling(_ action: (() -> Void)?) -> AddExerciseSheet {
        var copy = self
        copy.onCancel = action
        return copy
    }

    /// "Swap exercise", opened on the swapped exercise's group with the closest matches first.
    func swapping(_ exercise: Exercise) -> AddExerciseSheet {
        var copy = self
        copy.title = "Swap exercise"
        copy.replacing = exercise
        return copy
    }
}

extension Exercise {
    private static let movements: Set<String> = ["press", "row", "curl", "squat", "deadlift", "raise", "fly",
                                                 "flies", "pulldown", "pull", "extension", "lunge", "push",
                                                 "pushdown", "crunch", "shrug", "dip", "chin", "calf", "bench"]

    /// How alike two exercise names are: 3 per shared movement word ("press", "row" …), 1 per
    /// other shared word ("barbell", "incline" …). Flat Barbell Bench Press vs Incline Dumbbell
    /// Bench Press = 6.
    func likeness(to other: String) -> Int {
        func words(_ text: String) -> Set<String> {
            Set(text.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init))
        }
        return words(name).intersection(words(other))
            .reduce(0) { $0 + (Self.movements.contains($1) ? 3 : 1) }
    }
}
