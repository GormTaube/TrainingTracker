import Foundation
import SwiftData

/// A finished workout as it was when editing started, so "Don't save" can bring it back
/// (Gorm, 29 Dec: nothing on a page with a Save button changes until Save). The logger writes
/// straight to the store, so sets and notes are put back rather than held apart. A machine
/// setting saved from a note while editing belongs to the exercise and stays.
@MainActor
struct WorkoutSnapshot {
    private struct Picture {
        let image: PhotoStore.Prepared
        let createdAt: Date

        init(_ photo: Photo) {
            image = PhotoStore.Prepared(full: photo.imageData, thumbnail: photo.thumbnailData,
                                        width: photo.pixelWidth, height: photo.pixelHeight)
            createdAt = photo.createdAt
        }

        func photo(in context: ModelContext) -> Photo {
            let photo = Photo(kind: .note, image: image)
            photo.createdAt = createdAt
            context.insert(photo)
            return photo
        }
    }

    private struct SavedSet {
        let print: String
        let exercise: Exercise?
        let variant: Variant?
        let order: Int
        let weightKg: Double
        let reps: Int
        let seconds: Int
        let distanceMeters: Double
        let isWarmup: Bool
        let isDone: Bool
        let notes: String
        let completedAt: Date?
        let pictures: [Picture]
    }

    private struct SavedNote {
        let text: String
        let exercise: Exercise?
        let variantName: String?
        let picture: Picture?
    }

    private let notes: String
    private let sets: [PersistentIdentifier: SavedSet]
    private let exerciseNotes: [SavedNote]
    private let exerciseNotesPrint: [String]

    init(_ workout: Workout) {
        notes = workout.notes
        var saved: [PersistentIdentifier: SavedSet] = [:]
        for set in Self.sets(of: workout) {
            saved[set.persistentModelID] = SavedSet(
                print: Self.print(set), exercise: set.exercise, variant: set.variant, order: set.order,
                weightKg: set.weightKg, reps: set.reps, seconds: set.seconds,
                distanceMeters: set.distanceMeters, isWarmup: set.isWarmup, isDone: set.isDone,
                notes: set.notes, completedAt: set.completedAt, pictures: set.photos.map(Picture.init))
        }
        sets = saved
        exerciseNotes = Self.exerciseNotes(of: workout).map {
            SavedNote(text: $0.text, exercise: $0.exercise, variantName: $0.variantName,
                      picture: $0.photo.map(Picture.init))
        }
        exerciseNotesPrint = Self.printNotes(workout)
    }

    func differs(from workout: Workout) -> Bool {
        let now = Self.sets(of: workout)
        return workout.notes != notes
            || now.count != sets.count
            || now.contains { sets[$0.persistentModelID]?.print != Self.print($0) }
            || Self.printNotes(workout) != exerciseNotesPrint
    }

    func restore(_ workout: Workout, in context: ModelContext) {
        workout.notes = notes

        var left = sets
        for set in Self.sets(of: workout) {
            guard let saved = left.removeValue(forKey: set.persistentModelID) else {
                context.delete(set)     // added while editing
                continue
            }
            guard Self.print(set) != saved.print else { continue }
            for photo in set.photos { context.delete(photo) }
            put(saved, into: set, in: context)
        }
        // Deleted while editing.
        for saved in left.values {
            let set = SetEntry(workout: workout, exercise: saved.exercise, variant: saved.variant, order: saved.order)
            context.insert(set)
            put(saved, into: set, in: context)
        }

        if Self.printNotes(workout) != exerciseNotesPrint {
            for note in Self.exerciseNotes(of: workout) {
                note.workout = nil
                context.delete(note)
            }
            for saved in exerciseNotes {
                let note = ExerciseNote(variantName: saved.variantName)
                context.insert(note)
                note.text = saved.text
                note.workout = workout
                note.exercise = saved.exercise
                note.photo = saved.picture?.photo(in: context)
            }
        }
        try? context.save()
    }

    private func put(_ saved: SavedSet, into set: SetEntry, in context: ModelContext) {
        set.order = saved.order
        set.weightKg = saved.weightKg
        set.reps = saved.reps
        set.seconds = saved.seconds
        set.distanceMeters = saved.distanceMeters
        set.isWarmup = saved.isWarmup
        set.isDone = saved.isDone
        set.notes = saved.notes
        set.completedAt = saved.completedAt
        for picture in saved.pictures { picture.photo(in: context).setEntry = set }
    }

    private static func sets(of workout: Workout) -> [SetEntry] { workout.sets.filter { !$0.isDeleted } }
    private static func exerciseNotes(of workout: Workout) -> [ExerciseNote] {
        workout.exerciseNotes.filter { !$0.isDeleted }
    }

    private static func print(_ set: SetEntry) -> String {
        let pictures = set.photos.filter { !$0.isDeleted }.map(\.id.uuidString).sorted().joined(separator: ",")
        return "\(set.order)|\(set.weightKg)|\(set.reps)|\(set.seconds)|\(set.distanceMeters)|\(set.isWarmup)|\(set.isDone)|\(pictures)|\(set.notes)"
    }

    private static func printNotes(_ workout: Workout) -> [String] {
        exerciseNotes(of: workout).map {
            "\($0.exercise?.name ?? "")|\($0.variantName ?? "")|\($0.photo?.id.uuidString ?? "")|\($0.text)"
        }.sorted()
    }
}
