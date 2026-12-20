import SwiftUI
import SwiftData

/// Sketches "02 Today - Workout 5/6/7" (19 Dec): a charcoal sheet that rises over the workout
/// (which stays visible, faded) instead of taking the whole screen. "Add exercise" with an X,
/// muscle-group chips to filter (tap one to show only that group, tap it again for all), then
/// the exercises, most used first. An exercise with variants opens them in place (Standard,
/// Single leg …) while the others dim.
struct AddExerciseSheet: View {
    @Binding var isPresented: Bool
    var onPick: (Exercise, Variant?) -> Void
    var onClosed: () -> Void
    /// "Add exercise", or "Swap" when picking a stand-in for today.
    var title = "Add exercise"

    @Query(sort: \ExerciseCategory.sortOrder) private var categories: [ExerciseCategory]
    @Query(sort: \Exercise.name) private var all: [Exercise]
    @State private var shown = false
    @State private var filter: String?
    @State private var open: PersistentIdentifier?
    @State private var showNew = false

    /// Figma: the sheet's top edge at y 132.
    private static let top: CGFloat = 132

    var body: some View {
        ZStack(alignment: .top) {
            Theme.background.opacity(shown ? 0.7 : 0)
                .ignoresSafeArea()
                .onTapGesture { close() }

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Text(title).type(.mono(16))
                    Spacer(minLength: 8)
                    IconButton(.close, label: "Close") { close() }
                        .padding(.trailing, -12)
                }
                .frame(height: 16)
                .padding(.top, 32)

                chips
                    .padding(.top, 45)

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
                    .padding(.bottom, 48)
                }
                .scrollIndicators(.hidden)
            }
            .padding(.horizontal, 32)
            .foregroundStyle(Theme.paper)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                UnevenRoundedRectangle(topLeadingRadius: 40, topTrailingRadius: 40)
                    .fill(Theme.charcoal)
                    .ignoresSafeArea(edges: .bottom)
            )
            .padding(.top, Self.top - Theme.safeTop)
            .offset(y: shown ? 0 : 900)
        }
        .onAppear { withAnimation(CardMotion.open) { shown = true } }
        .sheet(isPresented: $showNew) { ExerciseEditView(exercise: nil) }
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
    private var exercises: [Exercise] {
        guard filter != nil else { return all.sorted { $0.name < $1.name } }
        return all.filter { $0.category?.name == filter }
            .sorted { a, b in
                let (ca, cb) = (a.sets.count, b.sets.count)
                return ca != cb ? ca > cb : a.name < b.name
            }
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
        withAnimation(CardMotion.close) { shown = false } completion: {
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
