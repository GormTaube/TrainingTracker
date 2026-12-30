import Foundation
import SwiftData

struct ImportSummary {
    var workouts = 0
    var sets = 0
    var exercises = 0
    var variants = 0
    var bodyEntries = 0
    var skippedDays = 0
    /// Variant merges offered and taken.
    var mergesAccepted = 0
    var mergesOffered = 0
    /// Body tracker kinds brought in ("Weight", "Height", ...), in file order.
    var bodyKinds: [String] = []
    var date = Date()
    /// Exercises that got the library's name ("Flat Barbell Bench Press" is "Bench Press (Barbell)").
    var renamed: [(from: String, to: String)] = []

    var text: String {
        var lines = ["Imported \(sets) sets on \(workouts) days, \(exercises) new exercises and \(variants) variants."]
        if bodyEntries > 0 { lines.append("Imported \(bodyEntries) body measurements.") }
        if skippedDays > 0 { lines.append("Skipped \(skippedDays) days that were already imported.") }
        return lines.joined(separator: " ")
    }
}

/// Writes parsed FitNotes 2 rows into SwiftData on a background context.
enum FitNotesImporter {
    static func run(sets: [FNSetRow],
                    body: [FNBodyRow],
                    merges: [MergeSuggestion],
                    container: ModelContainer) async throws -> ImportSummary {
        try await Task.detached(priority: .userInitiated) {
            let context = ModelContext(container)
            context.autosaveEnabled = false
            var summary = ImportSummary()
            let stamp = summary.date
            summary.mergesOffered = merges.count
            summary.mergesAccepted = merges.filter(\.accepted).count

            // Existing data, so a second import doesn't duplicate anything.
            var categories: [String: ExerciseCategory] = [:]
            for c in try context.fetch(FetchDescriptor<ExerciseCategory>()) { categories[c.name.lowercased()] = c }
            var exercises: [String: Exercise] = [:]
            for e in try context.fetch(FetchDescriptor<Exercise>()) { exercises[e.name.lowercased()] = e }
            let importedDays = Set(try context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.isImported }))
                .map { FitNotesParser.dayFormatter.string(from: $0.date) })

            func category(_ name: String) -> ExerciseCategory? {
                let trimmed = name.trimmingCharacters(in: .whitespaces)
                guard !trimmed.isEmpty else { return nil }
                if let c = categories[trimmed.lowercased()] { return c }
                let c = ExerciseCategory(name: trimmed, sortOrder: categories.count)
                context.insert(c)
                categories[trimmed.lowercased()] = c
                return c
            }

            // The built-in library's names are not FitNotes' names: "Flat Barbell Bench Press" lands
            // on "Bench Press (Barbell)". Two exercises of the file never share one, so their
            // histories stay apart (rope and V-bar push downs).
            var taken: Set<String> = []
            /// An exercise nothing was logged on yet takes the way it was tracked in FitNotes.
            func use(_ e: Exercise, kind: TrackingKind) -> Exercise {
                if e.sets.isEmpty, taken.insert(e.name.lowercased()).inserted {
                    // A weighted pull-up in FitNotes keeps the library's added weight.
                    if e.kind != .bodyweightReps || (kind != .weightReps && kind != .reps) { e.kind = kind }
                    summary.exercises += 1
                }
                return e
            }
            let inFile = Set(sets.map { $0.exercise.lowercased() })

            func exercise(_ name: String, categoryName: String, kind: TrackingKind) -> Exercise {
                if let e = exercises[name.lowercased()] { return use(e, kind: kind) }
                if let entry = ExerciseLibrary.entry(for: name), let e = exercises[entry.name.lowercased()],
                   !taken.contains(entry.name.lowercased()), !inFile.contains(entry.name.lowercased()) {
                    exercises[name.lowercased()] = e
                    if entry.name.lowercased() != name.lowercased() { summary.renamed.append((name, entry.name)) }
                    return use(e, kind: kind)
                }
                let e = Exercise(name: name, category: category(categoryName), kind: kind)
                context.insert(e)
                exercises[name.lowercased()] = e
                summary.exercises += 1
                return e
            }

            // First row of each exercise decides its category and kind.
            var firstRow: [String: FNSetRow] = [:]
            for row in sets where firstRow[row.exercise] == nil { firstRow[row.exercise] = row }

            // Map every FitNotes exercise name to (exercise, variant).
            let accepted = Dictionary(merges.filter(\.accepted).map { ($0.source, $0) }, uniquingKeysWith: { a, _ in a })
            var mapping: [String: (Exercise, Variant?)] = [:]
            var newVariants: [String: Variant] = [:]
            for (name, row) in firstRow.sorted(by: { $0.key < $1.key }) {
                let kind = trackingKind(row.kind)
                if let merge = accepted[name] {
                    let targetCategory = firstRow[merge.target]?.category ?? row.category
                    let target = exercise(merge.target, categoryName: targetCategory, kind: kind)
                    let variantKey = "\(merge.target.lowercased())|\(merge.variantName.lowercased())"
                    let variant: Variant
                    if let existing = newVariants[variantKey]
                        ?? target.variants.first(where: { $0.name.lowercased() == merge.variantName.lowercased() }) {
                        variant = existing
                    } else {
                        variant = Variant(name: merge.variantName, isPerSide: true, exercise: target)
                        context.insert(variant)
                        summary.variants += 1
                    }
                    newVariants[variantKey] = variant
                    mapping[name] = (target, variant)
                } else {
                    mapping[name] = (exercise(name, categoryName: row.category, kind: kind), nil)
                }
            }

            // One workout per day, sets in file order.
            var dayOrder: [String] = []
            var byDay: [String: [FNSetRow]] = [:]
            for row in sets {
                if byDay[row.day] == nil { dayOrder.append(row.day) }
                byDay[row.day, default: []].append(row)
            }
            for day in dayOrder {
                guard let date = FitNotesParser.dayFormatter.date(from: day), let rows = byDay[day] else { continue }
                if importedDays.contains(day) { summary.skippedDays += 1; continue }
                let workout = Workout(date: date, isImported: true)
                workout.importedAt = stamp
                context.insert(workout)
                for (i, row) in rows.enumerated() {
                    guard let mapped = mapping[row.exercise] else { continue }
                    let (exercise, variant) = mapped
                    let meters = row.distanceUnit.lowercased() == "km" ? row.distance * 1000 : row.distance
                    let set = SetEntry(workout: workout, exercise: exercise, variant: variant, order: i,
                                       weightKg: row.weightKg, reps: row.reps, seconds: row.seconds,
                                       distanceMeters: meters, isDone: true, notes: row.notes)
                    context.insert(set)
                    summary.sets += 1
                }
                summary.workouts += 1
            }

            // Body tracker.
            let existingBody = Set(try context.fetch(FetchDescriptor<BodyMeasurement>()).map { "\($0.kind)|\($0.date.timeIntervalSince1970)" })
            for row in body where !existingBody.contains("\(row.measurement)|\(row.date.timeIntervalSince1970)") {
                let entry = BodyMeasurement(date: row.date, kind: row.measurement, value: row.value, unit: row.unit, notes: row.notes)
                entry.importedAt = stamp
                context.insert(entry)
                summary.bodyEntries += 1
                if !summary.bodyKinds.contains(row.measurement) { summary.bodyKinds.append(row.measurement) }
            }

            try context.save()
            return summary
        }.value
    }

    /// The newest import's date, if any import is still stored.
    @MainActor static func lastImportDate(in context: ModelContext) -> Date? {
        var w = FetchDescriptor<Workout>(predicate: #Predicate { $0.importedAt != nil },
                                         sortBy: [SortDescriptor(\.importedAt, order: .reverse)])
        w.fetchLimit = 1
        var b = FetchDescriptor<BodyMeasurement>(predicate: #Predicate { $0.importedAt != nil },
                                                 sortBy: [SortDescriptor(\.importedAt, order: .reverse)])
        b.fetchLimit = 1
        let dates = [try? context.fetch(w).first?.importedAt, try? context.fetch(b).first?.importedAt].compactMap { $0 ?? nil }
        return dates.max()
    }

    /// Deletes the workouts and body entries the newest import brought in. Exercises stay.
    @MainActor static func deleteImport(at date: Date, in context: ModelContext) {
        let workouts = (try? context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.importedAt == date }))) ?? []
        for w in workouts { context.delete(w) }
        let body = (try? context.fetch(FetchDescriptor<BodyMeasurement>(predicate: #Predicate { $0.importedAt == date }))) ?? []
        for b in body {
            BodySync.shared.forget(b)
            context.delete(b)
        }
        try? context.save()
    }

    static func trackingKind(_ fitNotesKind: String) -> TrackingKind {
        switch fitNotesKind.lowercased() {
        case "wr": .weightReps
        case "r": .reps
        case "wt": .weightTime
        case "t": .time
        case "d", "dt", "td": .distanceTime
        default: .weightReps
        }
    }
}
