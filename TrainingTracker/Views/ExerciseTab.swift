import SwiftUI
import SwiftData
import Charts

// MARK: - Exercises tab (Figma "05 Exercises 1", "05b Exercises - Muscle group 1")

/// The muscle groups as in the add-exercise list, on Base A: tap a group to open its exercises in
/// place, tap an exercise to go "deeper" into its detail page.
struct ExercisesView: View {
    @Query(sort: \ExerciseCategory.sortOrder) private var categories: [ExerciseCategory]
    @Query(sort: \Exercise.name) private var all: [Exercise]
    @State private var openGroup: String?
    @State private var showing: Exercise?
    @State private var showNew = false
    /// Set when opened from History: the header shows a back arrow instead of the menu.
    var onBack: (() -> Void)? = nil
    @State private var searching = false
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private struct MuscleGroup: Identifiable {
        let name: String
        let exercises: [Exercise]
        var id: String { name }
    }

    private var groups: [MuscleGroup] {
        var result = categories.map { MuscleGroup(name: $0.name, exercises: $0.exercises.sorted { $0.name < $1.name }) }
        let other = all.filter { $0.category == nil }
        if !other.isEmpty { result.append(MuscleGroup(name: "Other", exercises: other)) }
        return result
    }

    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 0) {
                if let onBack {
                    // Sketch "07 History 6 - Excercises - List": back, search and + in the header,
                    // then "Exercises" (Rounded 12) and the count (Mono 16) over a 0.5 pt line at y 220.
                    // Gorm (28 Dec): search takes over the header (field + X on the right), so
                    // there's one obvious way out; back and + come back when it closes.
                    if searching {
                        ScreenHeader(title: "", leading: {
                            HStack(spacing: 8) {
                                IconView(.search, size: 40)
                                TextField("Search for an exercise", text: $query)
                                    .font(Theme.mono(16))
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .submitLabel(.search)
                                    .focused($searchFocused)
                                    .onAppear { searchFocused = true }
                            }
                            .transition(.opacity)
                        }, trailing: {
                            // 0.5 pt line at x 329 between the field and the X (Gorm, 29 Dec).
                            HStack(spacing: 8) {
                                Rectangle().fill(Theme.ink).frame(width: 0.5, height: 40)
                                IconButton(.close, label: "Close search") {
                                    searchFocused = false
                                    withAnimation(CardMotion.open) { searching = false }
                                    query = ""
                                }
                            }
                        })
                    } else {
                        ScreenHeader(title: "", leading: {
                            IconButton(.arrowLeft, label: "Back", action: onBack)
                        }, trailing: {
                            HStack(spacing: 8) {
                                IconButton(.search, label: "Search") {
                                    withAnimation(CardMotion.open) { searching = true }
                                }
                                IconButton(.plus, label: "New exercise") { showNew = true }
                            }
                        })
                    }
                    if searching {
                        EmptyView()
                    } else {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Exercises").type(.rounded(12))
                            Text(all.count == 1 ? "1 exercise" : "\(all.count) exercises")
                                .type(.mono(16))
                                .padding(.top, 16)
                        }
                        .padding(.top, 21.5)
                        .padding(.bottom, 34)
                        Hairline()
                    }
                } else {
                    ScreenHeader(title: "Exercises")
                }
                if searching {
                    searchResults
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(groups) { group in
                                    groupRow(group, proxy)
                                        .id(group.name)
                                    Hairline()
                                }
                            }
                            .padding(.bottom, 40)
                        }
                        // As high as the room above a name, so an opened group's name stays clear.
                        .modifier(ScrollFade(height: 22))
                    }
                    .overlay {
                        if all.isEmpty {
                            VStack(spacing: 16) {
                                Text("No exercises yet. Import from FitNotes 2 in Settings, or make one.")
                                    .font(Theme.rounded(16)).tracking(0.16)
                                    .multilineTextAlignment(.center)
                                Button("New exercise") { showNew = true }
                                    .font(Theme.mono(16))
                            }
                            .padding(32)
                        }
                    }
                }
            }
            .padding(.horizontal, Theme.margin)
            .foregroundStyle(Theme.ink)
            .background(Theme.background.ignoresSafeArea())
            .figmaOverlay(openGroup == nil ? "exercises" : "exercises-open")
            // Going deeper: the detail page slides in from the right and pushes the list left.
            .pushedBack(showing != nil)

            if let exercise = showing {
                ExerciseDetailView(exercise: exercise) {
                    withAnimation(CardMotion.push) { showing = nil }
                }
                .edgeSwipeBack { withAnimation(CardMotion.push) { showing = nil } }
                .pushedIn()
                .zIndex(1)
            }
        }
        .fullScreenCover(isPresented: $showNew) { ExerciseEditView(exercise: nil) }
    }

    private var trimmed: String { query.trimmingCharacters(in: .whitespaces) }

    /// Gorm (29 Dec, "Search"): nothing until you type, then every exercise whose name holds the
    /// text, names starting with it first, 40 pt apart. The match is ink, the rest of the name 60 %.
    private var searchResults: some View {
        let text = trimmed
        let found = text.isEmpty ? [] : all.filter { $0.name.localizedCaseInsensitiveContains(text) }
        let first = found.filter { $0.name.lowercased().hasPrefix(text.lowercased()) }
        let hits = first + found.filter { hit in !first.contains { $0 === hit } }
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(hits) { exercise in
                    Button {
                        searchFocused = false
                        withAnimation(CardMotion.push) { showing = exercise }
                    } label: {
                        HStack(spacing: 8) {
                            GroupDot(group: exercise.category?.name, size: 16)
                            VStack(alignment: .leading, spacing: 4) {
                                Self.marked(exercise.shown.base.uppercased(), match: text).type(.mono(16))
                                if let detail = exercise.shown.detail { Text(detail).type(.rounded(12)) }
                            }
                            Spacer(minLength: 8)
                            IconView(.arrowRight, size: 24)
                        }
                        .frame(height: exercise.shown.detail == nil ? 40 : 52)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if hits.isEmpty && !text.isEmpty {
                    Text("No exercise matches \u{201C}\(text)\u{201D}.")
                        .paragraph(.rounded(16))
                        .opacity(0.6)
                        .padding(.top, 12)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 11)
            .padding(.bottom, 40)
        }
        .scrollFade()
        .scrollDismissesKeyboard(.immediately)
    }

    private static func marked(_ name: String, match: String) -> Text {
        guard let range = name.range(of: match, options: .caseInsensitive) else { return Text(name) }
        let before = Text(String(name[..<range.lowerBound])).foregroundStyle(Theme.secondaryInk)
        let hit = Text(String(name[range])).foregroundStyle(Theme.ink)
        let after = Text(String(name[range.upperBound...])).foregroundStyle(Theme.secondaryInk)
        return before + hit + after
    }

    /// Opens a group and brings it to the top of the list (Gorm, 30 Dec); a tap on the open one
    /// closes it where it stands.
    private func toggle(_ name: String, _ proxy: ScrollViewProxy) {
        guard openGroup != name else {
            withAnimation(CardMotion.open) { openGroup = nil }
            return
        }
        withAnimation(CardMotion.open) {
            openGroup = name
        } completion: {
            // Settles it when the group closing above moved the list on the way.
            guard openGroup == name else { return }
            withAnimation(CardMotion.push) { proxy.scrollTo(name, anchor: .top) }
        }
        DispatchQueue.main.async {
            withAnimation(CardMotion.open) { proxy.scrollTo(name, anchor: .top) }
        }
    }

    /// Same measures as the add-exercise list: Mono 32 name 22 pt under the line, Rounded 12
    /// count under it, 24 pt dot that slides to the edge when the group opens.
    private func groupRow(_ group: MuscleGroup, _ proxy: ScrollViewProxy) -> some View {
        let isOpen = openGroup == group.name
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                toggle(group.name, proxy)
            } label: {
                ZStack(alignment: .topLeading) {
                    Text(group.name).type(.mono(32)).at(1)
                    Text(group.exercises.count == 1 ? "1 exercise" : "\(group.exercises.count) exercises")
                        .type(.rounded(12))
                        .at(1, 37)
                    GroupDot(group: group.name, size: 24)
                        .trailing(isOpen ? 0 : 8, isOpen ? 20 : 13)
                }
                .frame(maxWidth: .infinity, minHeight: 49, alignment: .topLeading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 22)
            .padding(.bottom, 24)

            if isOpen {
                VStack(alignment: .leading, spacing: 32) {
                    ForEach(group.exercises) { exercise in
                        Button {
                            withAnimation(CardMotion.push) { showing = exercise }
                        } label: {
                            HStack(spacing: 0) {
                                TwoLineName(exercise.shown).padding(.leading, 1)
                                Spacer(minLength: 8)
                                if !exercise.variants.isEmpty {
                                    Text(exercise.variants.count == 1 ? "1 variant" : "\(exercise.variants.count) variants")
                                        .type(.rounded(12))
                                        .offset(y: 2)
                                        .padding(.trailing, 16)
                                }
                                IconView(.arrowRight, size: 24)
                            }
                            .frame(height: exercise.shown.detail == nil ? 16 : 32)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 36)
                .padding(.bottom, 52)
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .offset(y: -10))
                        .animation(.easeOut(duration: 0.32).delay(0.09)),
                    removal: .opacity.animation(.easeIn(duration: 0.14))))
            }
        }
    }
}

// MARK: - Exercise detail (Figma "06 Exercise detail 1")

struct ExerciseDetailView: View {
    @Bindable var exercise: Exercise
    var onBack: (() -> Void)? = nil
    /// Variant tab to open on (from a past workout's exercise row).
    var startVariant: String? = nil

    @Environment(\.dismiss) private var dismiss
    /// nil = Standard, otherwise a variant's name.
    @State private var variantName: String?
    @State private var showEdit = false
    @State private var confirm: ClearKind?
    @State private var span: MeasurementDetailView.Span = .year

    enum ClearKind: String, Identifiable {
        /// delete: the exercise itself, with every set logged on it (28 Dec run-through).
        case records, history, delete
        var id: String { rawValue }
    }

    struct Day: Identifiable {
        let date: Date
        let sets: [SetEntry]
        var id: Date { date }
    }

    private var sets: [SetEntry] {
        exercise.sets.filter { $0.workout?.isActive == false && $0.isDone && $0.variant?.name == variantName }
    }

    /// "1 setting saved" and the latest one's gym and day; opens the list, where the
    /// logger switch is.
    private var machineSettingsRow: some View {
        let saved = exercise.savedSettings
        return VStack(alignment: .leading, spacing: 0) {
            Text("Machine settings").type(.rounded(12)).padding(.top, 32)
            NavigationLink { MachineSettingsView(exercise: exercise) } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 0) {
                        Text(saved.count == 1 ? "1 setting saved" : "\(saved.count) settings saved").type(.mono(16))
                        Spacer(minLength: 8)
                        IconView(.arrowRight, size: 24)
                    }
                    .frame(height: 24)
                    if let latest = saved.first {
                        Text([latest.gymName ?? "", latest.updatedAt.werksShort].filter { !$0.isEmpty }.joined(separator: ", "))
                            .type(.rounded(12))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 12)
        }
    }

    private func chartDays(_ days: [Day]) -> [Day] {
        guard let length = span.days,
              let from = Calendar.current.date(byAdding: .day, value: -length, to: .now) else { return days }
        return days.filter { $0.date >= from }
    }

    /// Training days, newest first.
    private var days: [Day] {
        Dictionary(grouping: sets) { Calendar.current.startOfDay(for: $0.workout?.date ?? .distantPast) }
            .map { Day(date: $0.key, sets: $0.value.sorted { $0.order < $1.order }) }
            .sorted { $0.date > $1.date }
    }

    var body: some View {
        let days = self.days
        let since = exercise.recordsResetAt ?? .distantPast
        let best = sets.filter { ($0.workout?.date ?? .distantPast) >= since }
            .max { $0.estimatedOneRepMax < $1.estimatedOneRepMax }

        ZStack {
            VStack(alignment: .leading, spacing: 0) {
                ScreenHeader(leading: {
                    IconButton(.arrowLeft, label: "Back") { if let onBack { onBack() } else { dismiss() } }
                }, trailing: {
                    IconButton(.edit, label: "Edit") { showEdit = true }
                        .opacity(showEdit ? 0 : 1)
                })

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        // Title at y 144, variant tabs at y 200 with a 1 pt line under the chosen one.
                        Text(exercise.shown.base.uppercased())
                            .type(.mono(titleSize(exercise.shown.base)))
                            .frame(height: 32, alignment: .leading)
                            .padding(.top, 23)
                        if let detail = exercise.shown.detail {
                            Text(detail).type(.rounded(12)).padding(.top, 8)
                        }
                        if !exercise.variants.isEmpty {
                            HStack(spacing: 32) {
                                tab("Standard", nil)
                                ForEach(exercise.sortedVariants) { tab($0.name, $0.name) }
                            }
                            .padding(.top, 24)
                        }

                        // Export "06 Exercise detail 3": the span in the label, changed with the sliders.
                        HStack(spacing: 0) {
                            Text("\(span.rawValue), Estimated 1RM").type(.rounded(12))
                            Spacer(minLength: 8)
                            Menu {
                                Picker("Span", selection: $span) {
                                    ForEach(MeasurementDetailView.Span.allCases) { Text($0.rawValue).tag($0) }
                                }
                            } label: {
                                IconView(.adjust, size: 24)
                                    // 40 pt to tap, 24 pt drawn, still ending at the margin.
                                    .frame(width: 40, height: 40)
                                    .contentShape(Rectangle())
                            }
                            .padding(-8)
                            .accessibilityLabel("Change span")
                        }
                        .frame(height: 24)
                        .padding(.top, exercise.variants.isEmpty ? 62 : 22)
                        OneRMChart(days: chartDays(days))
                            .frame(height: 100)
                            .padding(.top, 12)
                            .padding(.bottom, 26)
                        Hairline()

                        Text("Best").type(.rounded(12)).padding(.top, 25)
                        VStack(alignment: .leading, spacing: 8) {
                            if let best, best.estimatedOneRepMax > 0 {
                                Text("\(best.weightKg.clean)kg × \(best.reps)").type(.mono(16))
                                HStack {
                                    Text("Estimated 1RM").type(.rounded(16))
                                    Spacer()
                                    Text("\(best.estimatedOneRepMax.formatted(.number.locale(.werks).precision(.fractionLength(1))))kg")
                                        .type(.mono(16))
                                }
                            } else {
                                Text("No records").type(.rounded(16)).foregroundStyle(Theme.secondaryInk)
                            }
                        }
                        .padding(.top, 16)

                        if !exercise.machineSettings.isEmpty { machineSettingsRow }

                        Text("History").type(.rounded(12)).padding(.top, 32)
                        if days.isEmpty {
                            Text("No sets yet").type(.rounded(16)).foregroundStyle(Theme.secondaryInk).padding(.top, 16)
                        }
                        VStack(alignment: .leading, spacing: 28) {
                            ForEach(days) { day in
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(day.date.werksShort).type(.mono(16))
                                    Text(day.sets.map(\.summary).joined(separator: ", ")).type(.rounded(12))
                                }
                            }
                        }
                        .padding(.top, 16)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 40)
                }
                .scrollFade()
            }
            .padding(.horizontal, Theme.margin)
            .foregroundStyle(Theme.ink)
            .background(Theme.background.ignoresSafeArea())
            .figmaOverlay("exercise-detail")

            if showEdit {
                ExerciseEditCard(isPresented: $showEdit, exercise: exercise) { kind in confirm = kind }
            }
            if let kind = confirm {
                ClearConfirmCard(kind: kind, onClear: { clear(kind) }, onCancel: { confirm = nil })
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { if variantName == nil, let startVariant { variantName = startVariant } }
        // The tab shown was deleted: back to Standard.
        .onChange(of: exercise.variants.count) {
            if let variantName, !exercise.variants.contains(where: { $0.name == variantName }) { self.variantName = nil }
        }
    }

    private func tab(_ title: String, _ name: String?) -> some View {
        Button {
            withAnimation(CardMotion.open) { variantName = name }
        } label: {
            Text(title)
                .type(.mono(16))
                .padding(.bottom, 4)
                .overlay(alignment: .bottom) {
                    Rectangle().frame(height: 1).opacity(variantName == name ? 1 : 0)
                }
        }
        .buttonStyle(.plain)
    }

    @Environment(\.modelContext) private var context

    private func clear(_ kind: ClearKind) {
        confirm = nil
        switch kind {
        case .records:
            exercise.recordsResetAt = .now
        case .history:
            for set in exercise.sets where set.workout?.isActive == false { context.delete(set) }
        case .delete:
            // Leave the page first: it reads the exercise while it slides away.
            if let onBack { onBack() } else { dismiss() }
            let exercise = self.exercise
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                context.delete(exercise)
                try? context.save()
            }
            return
        }
        try? context.save()
    }
}

/// Estimated 1RM per training day, oldest to newest: a 1.5 pt accent line, no axes. It draws
/// itself in from the left when it appears or the variant changes.
struct OneRMChart: View {
    let days: [ExerciseDetailView.Day]
    @State private var drawn: CGFloat = 0

    var body: some View {
        let points = days.reversed().map { $0.sets.map(\.estimatedOneRepMax).max() ?? 0 }
        GeometryReader { proxy in
            if points.count > 1, let lo = points.min(), let hi = points.max() {
                let span = max(hi - lo, 1)
                Path { path in
                    for (i, value) in points.enumerated() {
                        let p = CGPoint(x: proxy.size.width * CGFloat(i) / CGFloat(points.count - 1),
                                        y: proxy.size.height * (1 - CGFloat((value - lo) / span)))
                        if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
                    }
                }
                .trim(from: 0, to: drawn)
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            }
        }
        .onAppear { draw() }
        .onChange(of: points) { draw() }
    }

    private func draw() {
        drawn = 0
        withAnimation(.timingCurve(0.3, 0.7, 0.3, 1, duration: 1).delay(0.15)) { drawn = 1 }
    }
}

// MARK: - Edit card (Figma "06 Exercise detail 2 edit mode")

/// Grows out of the pencil like the aim card grows out of its target: variants (delete, add),
/// Clear records, Clear history and Save.
struct ExerciseEditCard: View {
    @Binding var isPresented: Bool
    @Bindable var exercise: Exercise
    var onClear: (ExerciseDetailView.ClearKind) -> Void

    @Environment(\.modelContext) private var context
    @State private var expanded = false
    @State private var showNewVariant = false
    /// Changes wait here until Save (Gorm, 29 Dec).
    @State private var newStep: Double?
    @State private var removed: Set<PersistentIdentifier> = []
    @State private var confirmingDelete = false
    /// Set while "Save changes?" is up: what to do once the card has closed.
    @State private var asking: Next?
    private struct Next { let run: () -> Void }
    /// Read so the step redraws when it's saved on the current gym.
    @AppStorage(GymStore.listKey) private var gymsData = Data()

    /// Save, then Delete exercise as its own outlined pill (Gorm, 28 Dec), 32 pt from the bottom.
    private let height: CGFloat = 666
    /// Weight steps to pick from (kg); 1.25 for micro plates.
    private let steps: [Double] = [0.5, 1, 1.25, 2, 2.5, 5, 10]

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width - 2 * Theme.margin
            ZStack(alignment: .topTrailing) {
                Theme.background.opacity(expanded ? 0.7 : 0)
                    .ignoresSafeArea()
                    .onTapGesture { leave() }

                ZStack(alignment: .topLeading) {
                    IconButton(.close, label: "Close") { leave() }
                        .trailing(20, 20)
                        .buildIn(0, shown: expanded)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Edit").type(.mono(16))
                        Text(exercise.name.uppercased()).type(.mono(16))
                    }
                    .at(32, 32)
                    .buildIn(1, shown: expanded)

                    VStack(alignment: .leading, spacing: 0) {
                        Text("Variants").type(.rounded(12))
                        VStack(alignment: .leading, spacing: 24) {
                            row("Standard", icon: nil) {}
                            ForEach(exercise.sortedVariants.filter { !removed.contains($0.persistentModelID) }) { variant in
                                row(variant.name, icon: .delete) {
                                    withAnimation(.snappy) { _ = removed.insert(variant.persistentModelID) }
                                }
                            }
                            Button { showNewVariant = true } label: {
                                HStack(spacing: 6) {
                                    IconView(.plus, size: 16)
                                    Text("Add").type(.rounded(16))
                                }
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.top, 16)
                    }
                    .at(32, 101)
                    .padding(.trailing, 32)
                    .buildIn(2, shown: expanded)

                    // Weight step: what a planned weight goes up by (per side halves it).
                    VStack(alignment: .leading, spacing: 4) {
                        // With a gym picked, the step is that gym's for this exercise (machines differ).
                        let _ = gymsData
                        Text(GymStore.current.map { "Weight step at \($0.name)" } ?? "Weight step").type(.rounded(12))
                        HStack(spacing: 0) {
                            Text(shownStep.oneDecimal + "kg")
                                .type(.mono(16))
                                .contentTransition(.numericText())
                            Spacer(minLength: 8)
                            // Gorm's Figma (28 Dec): 24 pt icons in 40 pt targets, 32 pt apart.
                            IconButton(.minus, glyph: 24, label: "Smaller step") { stepBy(-1) }
                            IconButton(.plus, glyph: 24, label: "Bigger step") { stepBy(1) }
                                .padding(.leading, 32)
                        }
                    }
                    .at(32, 253)
                    .padding(.trailing, 32)
                    .buildIn(3, shown: expanded)

                    VStack(alignment: .leading, spacing: 16) {
                        Text("Best").type(.rounded(12))
                        row("Clear records", icon: .reset) { leave { onClear(.records) } }
                        Text("History").type(.rounded(12)).padding(.top, 24)
                        row("Clear history", icon: .reset) { leave { onClear(.history) } }
                    }
                    .at(32, 333)
                    .padding(.trailing, 32)
                    .buildIn(4, shown: expanded)

                    VStack(spacing: 8) {
                        Button("Save") {
                            if removed.isEmpty { apply(); close() } else { confirmingDelete = true }
                        }
                            .buttonStyle(CardPillStyle())
                        Button("Delete exercise") { close { onClear(.delete) } }
                            .buttonStyle(CardPillStyle(foreground: Theme.ink, outlined: true))
                    }
                    .padding(.horizontal, 32)
                    .padding(.top, 530)
                    .buildIn(5, shown: expanded)
                }
                .frame(width: width, height: height, alignment: .topLeading)
                // The plate: the pencil's 40 pt circle → the card, anchored at its top-right corner.
                .frame(width: expanded ? width : 40, height: expanded ? height : 40, alignment: .topTrailing)
                .foregroundStyle(Theme.ink)
                .background(Theme.sage)
                .clipShape(RoundedRectangle(cornerRadius: expanded ? 40 : 20))
                .cardOutline(cornerRadius: expanded ? 40 : 20, shown: expanded)
                .cardShadow(expanded)
                .opacity(expanded ? 1 : 0)
                .animation(.linear(duration: 0.14).delay(expanded ? 0 : 0.3), value: expanded)
                .padding(.top, (expanded ? 57 : 64) - Theme.safeTop)
                .padding(.trailing, Theme.margin)
            }
        }
        .onAppear { withAnimation(CardMotion.grow) { expanded = true } }
        .overlay {
            if confirmingDelete {
                ConfirmCard(title: removed.count == 1 ? "Delete variant" : "Delete variants",
                            message: removalText, action: "Delete") {
                    confirmingDelete = false
                    apply()
                    close()
                } onCancel: { confirmingDelete = false }
            }
            if let next = asking {
                SaveChangesCard(message: (removed.isEmpty ? "" : removalText + " ")
                                    + "The changes to \(exercise.name) aren’t saved yet.") {
                    asking = nil
                    apply()
                    close(then: next.run)
                } onDrop: {
                    asking = nil
                    close(then: next.run)
                } onStay: { asking = nil }
            }
        }
        .fullScreenCover(isPresented: $showNewVariant) { VariantEditView(exercise: exercise) }
    }

    private var shownStep: Double { newStep ?? exercise.step }
    private var changed: Bool { abs(shownStep - exercise.step) > 0.001 || !removed.isEmpty }

    private var removalText: String {
        let gone = exercise.sortedVariants.filter { removed.contains($0.persistentModelID) }
        let count = gone.reduce(0) { $0 + $1.sets.count }
        let names = gone.map(\.name).joined(separator: " and ")
        let first = "\(names) \(gone.count == 1 ? "is" : "are") removed."
        guard count > 0 else { return first }
        return first + " The \(count) \(count == 1 ? "set" : "sets") logged with \(gone.count == 1 ? "it" : "them") \(count == 1 ? "moves" : "move") to Standard."
    }

    private func stepBy(_ direction: Int) {
        let index = steps.firstIndex { $0 >= shownStep } ?? steps.count - 1
        withAnimation(.snappy) { newStep = steps[min(max(index + direction, 0), steps.count - 1)] }
    }

    private func apply() {
        if let step = newStep, abs(step - exercise.step) > 0.001 {
            if GymStore.current != nil {
                let name = exercise.name
                GymStore.updateCurrent { gym in
                    var entry = gym.exercises[name] ?? GymExercise()
                    entry.step = step
                    gym.exercises[name] = entry
                }
            } else {
                exercise.weightIncrement = step
                exercise.customStep = true
            }
        }
        for variant in exercise.variants where removed.contains(variant.persistentModelID) {
            context.delete(variant)
        }
        newStep = nil
        removed = []
        try? context.save()
    }

    /// X, a tap outside or another action: asks first when something would be lost.
    private func leave(then next: @escaping () -> Void = {}) {
        if changed { asking = Next(run: next) } else { close(then: next) }
    }

    /// Mono 16 label with a 24 pt icon on the right edge.
    private func row(_ title: String, icon: AppIcon?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 0) {
                Text(title).type(.mono(16))
                Spacer(minLength: 8)
                if let icon { IconView(icon, size: 24) }
            }
            .frame(height: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func close(then next: @escaping () -> Void = {}) {
        withAnimation(CardMotion.close) {
            expanded = false
        } completion: {
            isPresented = false
            next()
        }
    }
}

// MARK: - Clear confirm (Figma "06 Exercise detail 2 edit mode clear records")

/// Bottom sage card with the warning and Clear, and a separate Cancel pill; rises in like the
/// other bottom cards.
struct ClearConfirmCard: View {
    let kind: ExerciseDetailView.ClearKind
    var onClear: () -> Void
    var onCancel: () -> Void

    @State private var shown = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.background.opacity(shown ? 0.7 : 0)
                .ignoresSafeArea()
                .onTapGesture { close(then: onCancel) }

            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(kind == .records ? "CLEAR RECORDS" : kind == .history ? "CLEAR HISTORY" : "DELETE EXERCISE")
                        .type(.mono(16))
                        .buildIn(0, shown: shown)
                    Text(kind == .records
                         ? "This will erase the stored records, it will not affect any logged workouts.\n\nOnce cleared they can’t be restored."
                         : kind == .history
                         ? "This will erase every logged set of this exercise from your workouts.\n\nOnce cleared they can’t be restored."
                         : "This will remove the exercise, its variants and every set logged on it, also from plans.\n\nOnce deleted it can’t be restored.")
                        .font(Theme.rounded(16)).tracking(0.16)
                        .lineSpacing(4)
                        .padding(.top, 24)
                        .buildIn(1, shown: shown)
                    Spacer(minLength: 0)
                    Button(kind == .delete ? "Delete" : "Clear") { close(then: onClear) }
                        .buttonStyle(CardPillStyle())
                        .buildIn(2, shown: shown)
                    Button("Cancel") { close(then: onCancel) }
                        .buttonStyle(CardPillStyle(foreground: Theme.ink, outlined: true))
                        .padding(.top, 8)
                        .buildIn(3, shown: shown)
                }
                .padding(32)
                .frame(height: 342)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.sage, in: RoundedRectangle(cornerRadius: 40))
                .cardOutline(cornerRadius: 40)
                .cardShadow(shown)
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, Theme.bottomInset)
            .offset(y: shown ? 0 : 72)
            .scaleEffect(shown ? 1 : 0.96, anchor: .bottom)
            .opacity(shown ? 1 : 0)
        }
        .ignoresSafeArea(edges: .bottom)
        .onAppear { withAnimation(CardMotion.open) { shown = true } }
    }

    private func close(then next: @escaping () -> Void) {
        withAnimation(CardMotion.close) { shown = false } completion: { next() }
    }
}
