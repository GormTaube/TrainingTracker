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
                    .onTapGesture { close() }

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
                Text(title).type(.mono(16))
                Spacer(minLength: 8)
                IconButton(.close, label: "Close") { close() }
                    .padding(.trailing, -12)
            }
            .frame(height: 16)
            .padding(.top, 32)
            .buildIn(0, shown: shown)

            chips
                .padding(.top, 45)
                .buildIn(1, shown: shown)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(exercises) { exercise in
                        row(exercise)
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
                .padding(.bottom, 48 + Theme.bottomInset)
            }
            .scrollFade()
            .scrollIndicators(.hidden)
            .buildIn(2, shown: shown)
        }
        .padding(.horizontal, 32)
        .foregroundStyle(Theme.paper)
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
        return pool.filter { $0.category?.name == filter }
            .map { (exercise: $0, score: target.map($0.likeness(to:)) ?? 0, used: $0.sets.count) }
            .sorted { a, b in
                if a.score != b.score { return a.score > b.score }
                if a.used != b.used { return a.used > b.used }
                return a.exercise.name < b.exercise.name
            }
            .map(\.exercise)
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
                Text(exercise.name.uppercased()).type(.mono(16)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(height: 40)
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
