import SwiftUI
import SwiftData
import Charts

/// Full-screen charcoal sheet for adding an exercise to the running workout
/// (Figma "03a Add exercise - Muscle group 2" and "03b … Pick exercise 2/3").
/// Tap a muscle group to open its exercises in place; exercises with variants
/// ask which one on a sage card. Search filters every exercise by name.
struct ExercisePickerView: View {
    var onPick: (Exercise, Variant?) -> Void
    /// Set when shown as an overlay (PickerReveal), which closes it with its own animation.
    var onClose: (() -> Void)? = nil
    /// Hides the close button while PickerReveal's travelling plus stands in for it.
    var hideClose = false

    @Environment(\.dismiss) private var dismiss
    @Query(sort: \ExerciseCategory.sortOrder) private var categories: [ExerciseCategory]
    @Query(sort: \Exercise.name) private var all: [Exercise]
    @State private var search = ""
    @State private var searching = false
    @State private var openGroup: String?
    @State private var choosing: Exercise?
    @State private var showNew = false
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
                ScreenHeader(lineColor: Theme.paper, leading: {
                    if searching {
                        TextField("", text: $search, prompt: Text("Search").foregroundStyle(Theme.paper.opacity(0.5)))
                            .font(Theme.mono(16))
                            .tint(Theme.paper)
                            .focused($searchFocused)
                            .autocorrectionDisabled()
                    } else {
                        IconButton(.search, label: "Search") {
                            searching = true
                            searchFocused = true
                        }
                        IconButton(.plus, label: "New exercise") { showNew = true }
                            .padding(.leading, 8)
                    }
                }, trailing: {
                    IconButton(.close, label: "Close") {
                        if searching {
                            searching = false
                            search = ""
                        } else {
                            close()
                        }
                    }
                    .opacity(hideClose && !searching ? 0 : 1)
                })

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if searching && !search.isEmpty {
                            exerciseRows(all.filter { $0.name.localizedCaseInsensitiveContains(search) })
                                .padding(.top, 36)
                        } else {
                            ForEach(groups) { group in
                                groupRow(group)
                                Hairline(color: Theme.paper)
                            }
                        }
                    }
                }
                .overlay {
                    if all.isEmpty {
                        Text("No exercises yet. Tap + to make one, or import from FitNotes 2 in Settings.")
                            .font(Theme.rounded(16)).tracking(0.16)
                            .multilineTextAlignment(.center)
                            .padding(32)
                    }
                }
            }
            .padding(.horizontal, Theme.margin)

            if let exercise = choosing {
                VariantCard(exercise: exercise,
                            dim: Theme.charcoal,
                            onPick: { pick(exercise, $0) },
                            onCancel: { choosing = nil })
            }
        }
        .foregroundStyle(Theme.paper)
        .background(Theme.charcoal.ignoresSafeArea())
        .sheet(isPresented: $showNew) { ExerciseEditView(exercise: nil) }
        .figmaOverlay(choosing != nil ? "picker-variant" : openGroup != nil ? "picker-open" : "picker")
    }

    /// Mono 32 name 22 pt under the line, Rounded 12 count 5 pt under it, 24 pt dot on the right.
    /// Open: the dot moves to the right edge and the exercises follow, 48 pt apart.
    private func groupRow(_ group: MuscleGroup) -> some View {
        let isOpen = openGroup == group.name
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                // The aim card's spring: rows below glide, the dot slides, the exercises fade in.
                withAnimation(CardMotion.open) { openGroup = isOpen ? nil : group.name }
            } label: {
                ZStack(alignment: .topLeading) {
                    Text(group.name)
                        .type(.mono(32))
                        .at(1)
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
                exerciseRows(group.exercises)
                    .padding(.top, 36)
                    .padding(.bottom, 52)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(y: -10))
                            .animation(.easeOut(duration: 0.32).delay(0.09)),
                        removal: .opacity.animation(.easeIn(duration: 0.14))))
            }
        }
    }

    /// Mono 16 names in capitals at x 17, "1 variant" ending at x 337, 24 pt arrow at the right edge.
    private func exerciseRows(_ exercises: [Exercise]) -> some View {
        VStack(alignment: .leading, spacing: 32) {
            ForEach(exercises) { exercise in
                Button {
                    if exercise.variants.isEmpty { pick(exercise, nil) } else { choosing = exercise }
                } label: {
                    HStack(spacing: 0) {
                        Text(exercise.name.uppercased())
                            .type(.mono(16))
                            .padding(.leading, 1)
                        Spacer(minLength: 8)
                        if !exercise.variants.isEmpty {
                            Text(exercise.variants.count == 1 ? "1 variant" : "\(exercise.variants.count) variants")
                                .type(.rounded(12))
                                .offset(y: 2)
                                .padding(.trailing, 16)
                        }
                        IconView(.arrowRight, size: 24)
                    }
                    .frame(height: 16)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func pick(_ exercise: Exercise, _ variant: Variant?) {
        onPick(exercise, variant)
        close()
    }

    private func close() {
        if let onClose { onClose() } else { dismiss() }
    }
}

/// Sage card at the bottom with a few choices and a sage Cancel pill under it.
/// Figma "03b Add exercise - Pick exercise 2": card radius 40 ending 16 pt above Cancel;
/// title (Mono 16) at x 48; options in Mono 32, 80 pt apart, with 48 pt arrows ending at x 345.
struct ChoiceCard: View {
    struct Option: Identifiable {
        let title: String
        /// Set when the option can't be used right now: it shows dimmed, with this line under it.
        var note: String? = nil
        let action: () -> Void
        var id: String { title }
    }

    let title: String
    let options: [Option]
    /// Sketch "16 Logger - Import Sets" (21 Dec): a Rounded 16 line under the title and the
    /// options as 48 pt charcoal pills. Without it, the older Mono 32 rows with arrows.
    var subtitle: String? = nil
    /// The colour laid over the page under the card (Base A on light pages, charcoal on dark).
    var dim: Color = Theme.background
    var onCancel: () -> Void

    /// Drives the motion: the card and Cancel pill rise in on the card spring, the options
    /// build in with the same stagger as the timer and aim cards, and on close it all
    /// leaves quickly before the chosen action runs.
    @State private var shown = false
    @State private var closing = false

    var body: some View {
        ZStack(alignment: .bottom) {
            dim.opacity(shown ? 0.7 : 0)
                .ignoresSafeArea()
                .onTapGesture { close(then: onCancel) }

            VStack(spacing: subtitle == nil ? 16 : 8) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title.uppercased())
                        .type(.mono(16))
                        .padding(.top, 32)
                        .buildIn(0, shown: shown)
                    if let subtitle {
                        pillOptions(subtitle)
                    } else {
                    VStack(alignment: .leading, spacing: 48) {
                        ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                            Button { close(then: option.action) } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 0) {
                                        Text(option.title).type(.mono(32))
                                        Spacer(minLength: 8)
                                        IconView(.arrowRight, size: 48)
                                    }
                                    .frame(height: 32)
                                    .opacity(option.note == nil ? 1 : 0.4)
                                    if let note = option.note {
                                        Text(note).type(.rounded(12))
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(option.note != nil)
                            .buildIn(index + 1, shown: shown)
                        }
                    }
                    .padding(.top, 48)
                    .padding(.bottom, 24)
                    }
                    // 28 Dec export: Cancel sits inside the card, outlined, 24 pt under the options
                    // and 32 pt above the card's bottom.
                    Button("Cancel") { close(then: onCancel) }
                        .buttonStyle(CardPillStyle(foreground: Theme.ink, outlined: true))
                        .buildIn(options.count + 1, shown: shown)
                        .padding(.bottom, 32)
                }
                .padding(.horizontal, 32)
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(Theme.ink)
                .background(Theme.sage, in: RoundedRectangle(cornerRadius: 40))
                .cardOutline(cornerRadius: 40)
                .cardShadow(shown)
                .rise(shown, distance: 72)
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, Theme.bottomInset)
        }
        .ignoresSafeArea(edges: .bottom)
        .allowsHitTesting(!closing)
        .onAppear { withAnimation(CardMotion.open) { shown = true } }
    }

    /// The subtitle, the first option's note (why it's dimmed), then 48 pt pills 8 pt apart.
    @ViewBuilder
    private func pillOptions(_ subtitle: String) -> some View {
        let note = options.first { $0.note != nil }?.note
        VStack(alignment: .leading, spacing: 0) {
            Text(subtitle)
                .type(.rounded(16))
                .padding(.top, 23)
            if let note {
                Text(note)
                    .type(.rounded(12))
                    .opacity(0.6)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
        }
        .buildIn(0, shown: shown)
        VStack(spacing: 8) {
            ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                Button(option.title) { close(then: option.action) }
                    .buttonStyle(CardPillStyle())
                    .opacity(option.note == nil ? 1 : 0.4)
                    .disabled(option.note != nil)
                    .buildIn(index + 1, shown: shown)
            }
        }
        // Export "16 Logger - Import Sets": first pill 120 pt under the card's top.
        .padding(.top, note == nil ? 33 : 37)
        .padding(.bottom, 24)
    }

    private func close(then next: @escaping () -> Void) {
        guard !closing else { return }
        closing = true
        withAnimation(.timingCurve(0.45, 0, 0.25, 1, duration: 0.3)) {
            shown = false
        } completion: {
            next()
        }
    }
}

extension View {
    /// A bottom card coming up: slides up from `distance` below, from 96 % size and clear.
    func rise(_ shown: Bool, distance: CGFloat) -> some View {
        opacity(shown ? 1 : 0)
            .scaleEffect(shown ? 1 : 0.96, anchor: .bottom)
            .offset(y: shown ? 0 : distance)
    }
}

/// Which variant to log: Standard, then the exercise's variants.
struct VariantCard: View {
    let exercise: Exercise
    var dim: Color = Theme.background
    var onPick: (Variant?) -> Void
    var onCancel: () -> Void

    var body: some View {
        ChoiceCard(title: exercise.name,
                   options: [ChoiceCard.Option(title: "Standard") { onPick(nil) }]
                       + exercise.sortedVariants.map { variant in
                           ChoiceCard.Option(title: variant.name) { onPick(variant) }
                       },
                   dim: dim,
                   onCancel: onCancel)
    }
}

struct ExerciseEditView: View {
    var exercise: Exercise?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \ExerciseCategory.sortOrder) private var categories: [ExerciseCategory]
    @AppStorage("defaultRestSeconds") private var defaultRest = 120

    @State private var name = ""
    @State private var category: ExerciseCategory?
    @State private var newCategory = ""
    @State private var kind: TrackingKind = .weightReps
    @State private var rest = 120
    @State private var step = 2.5
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                Section("Category") {
                    Picker("Category", selection: $category) {
                        Text("None").tag(ExerciseCategory?.none)
                        ForEach(categories) { Text($0.name).tag(Optional($0)) }
                    }
                    TextField("Or a new category", text: $newCategory)
                }
                Section {
                    Picker("Tracks", selection: $kind) {
                        ForEach(TrackingKind.allCases) { Text($0.label).tag($0) }
                    }
                    Stepper("Rest: \(rest) s", value: $rest, in: 0...600, step: 15)
                    Stepper("Weight step: \(step.clean) kg", value: $step, in: 0.25...20, step: 0.25)
                } footer: {
                    Text("Weight step is how much the aim goes up when you hit all your reps. Per-side variants use half.")
                }
            }
            .navigationTitle(exercise == nil ? "New exercise" : "Edit exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let exercise {
                    name = exercise.name
                    category = exercise.category
                    kind = exercise.kind
                    rest = exercise.defaultRestSeconds
                    step = exercise.weightIncrement
                } else {
                    rest = defaultRest
                }
            }
        }
    }

    private func save() {
        var chosen = category
        let trimmedCategory = newCategory.trimmingCharacters(in: .whitespaces)
        if !trimmedCategory.isEmpty {
            let c = ExerciseCategory(name: trimmedCategory, sortOrder: categories.count)
            context.insert(c)
            chosen = c
        }
        let target: Exercise
        if let exercise {
            target = exercise
        } else {
            target = Exercise(name: name)
            context.insert(target)
        }
        target.name = name.trimmingCharacters(in: .whitespaces)
        target.category = chosen
        target.kind = kind
        target.defaultRestSeconds = rest
        target.weightIncrement = step
        try? context.save()
        dismiss()
    }
}

struct VariantEditView: View {
    let exercise: Exercise

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = "Single arm"
    @State private var isPerSide = true

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                Toggle("Weight is logged per side", isOn: $isPerSide)
            }
            .navigationTitle("New variant")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        context.insert(Variant(name: name.trimmingCharacters(in: .whitespaces),
                                               isPerSide: isPerSide, exercise: exercise))
                        try? context.save()
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
