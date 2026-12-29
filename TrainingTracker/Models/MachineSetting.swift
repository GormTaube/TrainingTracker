import Foundation
import SwiftData
import UIKit

/// How a machine is set up for an exercise (seat, pin, pads, grip), with an optional picture.
/// Gorm (28 Dec): one per exercise per gym; one for the exercise when no gyms are used.
@Model
final class MachineSetting {
    var text: String = ""
    var updatedAt: Date = Date()
    /// Gym.id as text and its name then; nil when saved without a gym.
    var gymID: String?
    var gymName: String?
    var exercise: Exercise?
    @Relationship(deleteRule: .cascade, inverse: \Photo.machineSetting)
    var photo: Photo?

    init(exercise: Exercise?, gymID: String?, gymName: String?) {
        self.exercise = exercise
        self.gymID = gymID
        self.gymName = gymName
    }
}

extension MachineSetting {
    /// "Machine setting, City Gym"
    var title: String {
        guard let gymName, !gymName.isEmpty else { return "Machine setting" }
        return "Machine setting, " + gymName
    }

    var shownText: String { text.isEmpty ? "Picture saved" : text }

    /// "22 Oct, City Gym"
    var detail: String {
        guard let gymName, !gymName.isEmpty else { return updatedAt.werksShort }
        return updatedAt.werksShort + ", " + gymName
    }

    var thumbnail: UIImage? { photo.flatMap { UIImage(data: $0.thumbnailData) } }
    var fullImage: UIImage? { photo.flatMap { UIImage(data: $0.imageData) } }

    func update(text: String, picture: NotePictureCard.PictureChange, in context: ModelContext) {
        self.text = text
        updatedAt = .now
        switch picture {
        case .keep: break
        case .remove: setPicture(nil, in: context)
        case .new(let prepared): setPicture(prepared, in: context)
        }
    }

    func setPicture(_ prepared: PhotoStore.Prepared?, in context: ModelContext) {
        if let old = photo {
            photo = nil
            context.delete(old)
        }
        guard let prepared else { return }
        let new = Photo(kind: .machine, image: prepared, gymID: gymID)
        context.insert(new)
        new.exercise = exercise
        photo = new
    }
}

extension Exercise {
    /// Newest first.
    var savedSettings: [MachineSetting] { machineSettings.sorted { $0.updatedAt > $1.updatedAt } }

    /// The one to show at this gym: its own, else one saved without a gym. Without a gym: the
    /// one saved without a gym, else the latest.
    func machineSetting(gymID: String?) -> MachineSetting? {
        let all = savedSettings
        let generic = all.first { $0.gymID == nil }
        guard let gymID else { return generic ?? all.first }
        return all.first { $0.gymID == gymID } ?? generic
    }
}

extension NotePictureCard.PictureChange {
    /// The picture that belongs to the note after saving: the new one, or the one it had.
    func prepared(keeping old: Photo?) -> PhotoStore.Prepared? {
        switch self {
        case .new(let new): new
        case .remove: nil
        case .keep:
            old.map {
                PhotoStore.Prepared(full: $0.imageData, thumbnail: $0.thumbnailData,
                                    width: $0.pixelWidth, height: $0.pixelHeight)
            }
        }
    }
}

extension Exercise {
    /// The setting saved for exactly this workout's gym (or without a gym).
    func ownSetting(in workout: Workout?) -> MachineSetting? {
        machineSettings.first { $0.gymID == workout?.gymID }
    }

    /// "Machine setting" on the note card. Ticked: the note is also the exercise's setting at
    /// the workout's gym, and the banner shows. Unticked: the setting goes, the note stays.
    func saveSetting(_ text: String, picture: PhotoStore.Prepared?, wanted: Bool, wasSetting: Bool,
                     workout: Workout?, in context: ModelContext) {
        let own = ownSetting(in: workout)
        if wanted, !text.isEmpty || picture != nil {
            let setting: MachineSetting
            if let own {
                setting = own
            } else {
                setting = MachineSetting(exercise: nil, gymID: workout?.gymID, gymName: workout?.gymName)
                context.insert(setting)
                setting.exercise = self
            }
            setting.text = text
            setting.updatedAt = .now
            setting.setPicture(picture, in: context)
            showsMachineSetting = true
        } else if wasSetting, let own {
            own.exercise = nil
            context.delete(own)
        }
    }
}

/// A note on a whole exercise in one workout, with an optional picture. Gorm (29 Dec): the
/// logger needs one before any set is logged.
@Model
final class ExerciseNote {
    var text: String = ""
    var workout: Workout?
    var exercise: Exercise?
    /// The variant's name; nil for Standard.
    var variantName: String?
    @Relationship(deleteRule: .cascade, inverse: \Photo.exerciseNote)
    var photo: Photo?

    init(variantName: String?) { self.variantName = variantName }
}

extension Workout {
    func note(for exercise: Exercise, variant: Variant?) -> ExerciseNote? {
        exerciseNotes.first {
            $0.exercise?.persistentModelID == exercise.persistentModelID && $0.variantName == variant?.name
        }
    }

    /// Saves the note card opened from the Sets row. `kept` is the picture the card opened with.
    func saveNote(_ text: String, picture: NotePictureCard.PictureChange, kept: Photo?, asSetting: Bool,
                  wasSetting: Bool, for exercise: Exercise, variant: Variant?, in context: ModelContext) {
        // Copied first: the kept picture may belong to the setting, which gets a new one below.
        let prepared = picture.prepared(keeping: kept)
        let old = note(for: exercise, variant: variant)
        if text.isEmpty && prepared == nil {
            if let old {
                old.workout = nil
                context.delete(old)
            }
        } else {
            let note: ExerciseNote
            if let old {
                note = old
            } else {
                note = ExerciseNote(variantName: variant?.name)
                context.insert(note)
                note.workout = self
                note.exercise = exercise
            }
            note.text = text
            if let previous = note.photo {
                note.photo = nil
                context.delete(previous)
            }
            if let prepared {
                let photo = Photo(kind: .note, image: prepared)
                context.insert(photo)
                note.photo = photo
            }
        }
        exercise.saveSetting(text, picture: prepared, wanted: asSetting, wasSetting: wasSetting,
                             workout: self, in: context)
    }
}

extension SetEntry {
    var notePhoto: Photo? { photos.first { $0.kind == .note } }
    var hasNote: Bool { !notes.isEmpty || notePhoto != nil }

    /// Saves the note card: the note and its picture stay on the set, and with "Machine setting"
    /// ticked they also become the exercise's setting at the workout's gym.
    func saveNote(_ text: String, picture: NotePictureCard.PictureChange, asSetting: Bool,
                  wasSetting: Bool, in context: ModelContext) {
        notes = text
        switch picture {
        case .keep: break
        case .remove:
            dropNotePhoto(in: context)
        case .new(let prepared):
            dropNotePhoto(in: context)
            let photo = Photo(kind: .note, image: prepared)
            context.insert(photo)
            photo.setEntry = self
        }
        guard let exercise else { return }
        exercise.saveSetting(text, picture: picture.prepared(keeping: notePhoto), wanted: asSetting,
                             wasSetting: wasSetting, workout: workout, in: context)
    }

    private func dropNotePhoto(in context: ModelContext) {
        guard let old = notePhoto else { return }
        old.setEntry = nil
        context.delete(old)
    }

    /// This note is what the banner shows (the radio starts ticked).
    var isMachineSetting: Bool {
        guard hasNote, let setting = exercise?.ownSetting(in: workout) else { return false }
        return setting.text == notes
    }
}
