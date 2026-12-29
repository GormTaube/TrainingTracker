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
        let gymID = workout?.gymID
        let own = exercise.machineSettings.first { $0.gymID == gymID }
        if asSetting {
            // The picture that belongs to the note now: the new one, or the one kept on the set.
            var prepared: PhotoStore.Prepared?
            switch picture {
            case .new(let new): prepared = new
            case .keep: prepared = notePhoto.map {
                PhotoStore.Prepared(full: $0.imageData, thumbnail: $0.thumbnailData,
                                    width: $0.pixelWidth, height: $0.pixelHeight)
            }
            case .remove: prepared = nil
            }
            guard !text.isEmpty || prepared != nil else { return }
            let setting: MachineSetting
            if let own {
                setting = own
            } else {
                setting = MachineSetting(exercise: nil, gymID: gymID, gymName: workout?.gymName)
                context.insert(setting)
                setting.exercise = exercise
            }
            setting.text = text
            setting.updatedAt = .now
            setting.setPicture(prepared, in: context)
            // Ticking it asks for the banner, so it comes back if it was switched off.
            if !wasSetting { exercise.showsMachineSetting = true }
        } else if wasSetting, let own {
            // Unticked: the note stays on the set, the machine setting goes.
            own.exercise = nil
            context.delete(own)
        }
    }

    private func dropNotePhoto(in context: ModelContext) {
        guard let old = notePhoto else { return }
        old.setEntry = nil
        context.delete(old)
    }

    /// This note is what the banner shows (the radio starts ticked).
    var isMachineSetting: Bool {
        guard hasNote, let setting = exercise?.machineSettings.first(where: { $0.gymID == workout?.gymID }) else { return false }
        return setting.text == notes
    }
}
