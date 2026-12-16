import SwiftUI
import SwiftData
import Charts

/// Exercise library grouped by category. Used by the Exercises tab and the picker.
struct ExerciseList<Row: View>: View {
    @Query(sort: \ExerciseCategory.sortOrder) private var categories: [ExerciseCategory]
    @Query(sort: \Exercise.name) private var all: [Exercise]
    @State private var search = ""
    @ViewBuilder var row: (Exercise) -> Row

    var body: some View {
        List {
            if search.isEmpty {
                ForEach(categories) { category in
                    let items = category.exercises.sorted { $0.name < $1.name }
                    if !items.isEmpty {
                        Section(category.name) {
                            ForEach(items) { row($0) }
                        }
                    }
                }
                let other = all.filter { $0.category == nil }
                if !other.isEmpty {
                    Section("Other") {
                        ForEach(other) { row($0) }
                    }
                }
            } else {
                ForEach(all.filter { $0.name.localizedCaseInsensitiveContains(search) }) { row($0) }
            }
        }
        .searchable(text: $search, prompt: "Search exercises")
        .overlay {
            if all.isEmpty {
                ContentUnavailableView("No exercises yet",
                                       systemImage: "dumbbell",
                                       description: Text("Add one with + or import from FitNotes 2 in Settings."))
            }
        }
    }
}

struct ExercisesView: View {
    @State private var showNew = false

    var body: some View {
        NavigationStack {
            ExerciseList { exercise in
                NavigationLink(value: exercise) {
                    ExerciseRowLabel(exercise: exercise)
                }
            }
            .navigationTitle("Exercises")
            .navigationDestination(for: Exercise.self) { ExerciseDetailView(exercise: $0) }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showNew = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showNew) { ExerciseEditView(exercise: nil) }
        }
    }
}

struct ExerciseRowLabel: View {
    let exercise: Exercise

    var body: some View {
        HStack {
            Text(exercise.name)
            Spacer()
            if !exercise.variants.isEmpty {
                Text(exercise.variants.count == 1 ? "1 variant" : "\(exercise.variants.count) variants")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Sheet for adding an exercise to the running workout. Exercises with
/// variants ask which one (e.g. Standard or Single arm).
struct ExercisePickerView: View {
    var onPick: (Exercise, Variant?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var choosing: Exercise?
    @State private var showNew = false

    var body: some View {
        NavigationStack {
            ExerciseList { exercise in
                Button {
                    if exercise.variants.isEmpty { pick(exercise, nil) } else { choosing = exercise }
                } label: {
                    ExerciseRowLabel(exercise: exercise)
                }
                .tint(.primary)
            }
            .navigationTitle("Add exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { Button("New") { showNew = true } }
            }
            .confirmationDialog(choosing?.name ?? "",
                                isPresented: Binding(get: { choosing != nil }, set: { if !$0 { choosing = nil } }),
                                titleVisibility: .visible) {
                if let exercise = choosing {
                    Button("Standard") { pick(exercise, nil) }
                    ForEach(exercise.sortedVariants) { variant in
                        Button(variant.name) { pick(exercise, variant) }
                    }
                }
            }
            .sheet(isPresented: $showNew) { ExerciseEditView(exercise: nil) }
        }
    }

    private func pick(_ exercise: Exercise, _ variant: Variant?) {
        onPick(exercise, variant)
        dismiss()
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
        try? context.save()
        dismiss()
    }
}

struct ExerciseDetailView: View {
    @Bindable var exercise: Exercise

    @Environment(\.modelContext) private var context
    @State private var filter = "all"   // "all", "standard" or a variant name
    @State private var showEdit = false
    @State private var showNewVariant = false

    private var filteredSets: [SetEntry] {
        exercise.sets.filter { set in
            guard set.workout?.isActive == false else { return false }
            switch filter {
            case "all": return true
            case "standard": return set.variant == nil
            default: return set.variant?.name == filter
            }
        }
    }

    struct Day: Identifiable {
        let date: Date
        let sets: [SetEntry]
        var id: Date { date }
    }

    /// Training days, newest first.
    private var days: [Day] {
        Dictionary(grouping: filteredSets) { $0.workout?.date ?? .distantPast }
            .map { Day(date: $0.key, sets: $0.value.sorted { $0.order < $1.order }) }
            .sorted { $0.date > $1.date }
    }

    var body: some View {
        let days = self.days
        let best = filteredSets.max { $0.estimatedOneRepMax < $1.estimatedOneRepMax }
        List {
            if !exercise.variants.isEmpty {
                Picker("Show", selection: $filter) {
                    Text("All").tag("all")
                    Text("Standard").tag("standard")
                    ForEach(exercise.sortedVariants) { Text($0.name).tag($0.name) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
            }

            if exercise.kind.usesWeight, days.count > 1 {
                Section("Estimated 1RM") {
                    Chart(Array(days.reversed())) { day in
                        LineMark(x: .value("Date", day.date),
                                 y: .value("kg", day.sets.map(\.estimatedOneRepMax).max() ?? 0))
                        .foregroundStyle(.primary)
                    }
                    .frame(height: 160)
                }
            }

            if let best, best.estimatedOneRepMax > 0 {
                Section("Best") {
                    LabeledContent(best.summary, value: "est. 1RM \(best.estimatedOneRepMax.clean) kg")
                }
            }

            Section {
                ForEach(exercise.sortedVariants) { variant in
                    LabeledContent(variant.name, value: variant.isPerSide ? "Weight per side" : "Total weight")
                }
                .onDelete { offsets in
                    let sorted = exercise.sortedVariants
                    for i in offsets { context.delete(sorted[i]) }
                }
                Button("Add variant") { showNewVariant = true }
            } header: {
                Text("Variants")
            } footer: {
                Text("E.g. Single arm, Incline or Neutral grip. Sets keep their variant, so weights stay comparable.")
            }

            Section("History") {
                if days.isEmpty {
                    Text("No sets yet").foregroundStyle(.secondary)
                }
                ForEach(days) { day in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(day.date.formatted(date: .abbreviated, time: .omitted))
                            .font(.subheadline.weight(.semibold))
                        Text(day.sets.map { set in
                            let label = set.summary
                            return filter == "all" && set.variant != nil ? "\(label) (\(set.variant!.name))" : label
                        }.joined(separator: ", "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle(exercise.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { Button("Edit") { showEdit = true } }
        }
        .sheet(isPresented: $showEdit) { ExerciseEditView(exercise: exercise) }
        .sheet(isPresented: $showNewVariant) { VariantEditView(exercise: exercise) }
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
