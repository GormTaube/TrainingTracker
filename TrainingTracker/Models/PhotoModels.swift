import Foundation
import SwiftData

/// A picture attached to something (Gorm, 27 Dec): a set or exercise note (machine settings,
/// form check), a workout note, or a body entry (progress pictures).
/// Kept on the phone inside the app's own store, never in Photos or Health. The image bytes
/// live as separate files next to the database (.externalStorage), so lists stay fast.
@Model
final class Photo {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var kindRaw: String = Photo.Kind.note.rawValue
    /// Progress pictures: which pose ("front", "side", "back"); nil for other pictures.
    var poseRaw: String?
    var caption: String = ""
    /// Machine settings are per gym: the gym it was taken at (Gym.id as text), if any.
    var gymID: String?
    /// Up to 1600 px on the long side, JPEG, no location or camera metadata.
    @Attribute(.externalStorage) var imageData: Data = Data()
    /// About 400 px, for grids and rows.
    @Attribute(.externalStorage) var thumbnailData: Data = Data()
    var pixelWidth: Int = 0
    var pixelHeight: Int = 0

    // What it belongs to (one of these).
    var setEntry: SetEntry?
    var workout: Workout?
    var exercise: Exercise?
    var bodyEntry: BodyMeasurement?

    enum Kind: String, CaseIterable {
        /// A note picture on a set, an exercise or a workout.
        case note
        /// Machine settings for an exercise (seat, pin, pads), shown the next time at that gym.
        case machine
        /// A progress picture on a body entry. Private: kept out of exports unless asked.
        case progress
    }

    enum Pose: String, CaseIterable, Identifiable {
        case front, side, back
        var id: String { rawValue }
        var title: String { rawValue.capitalized }
    }

    var kind: Kind {
        get { Kind(rawValue: kindRaw) ?? .note }
        set { kindRaw = newValue.rawValue }
    }

    var pose: Pose? {
        get { poseRaw.flatMap(Pose.init(rawValue:)) }
        set { poseRaw = newValue?.rawValue }
    }

    var isPrivate: Bool { kind == .progress }

    /// The date it belongs to: its body entry's or workout's day, else when it was taken.
    var day: Date { bodyEntry?.date ?? workout?.date ?? setEntry?.workout?.date ?? createdAt }

    init(kind: Kind, image: PhotoStore.Prepared, pose: Pose? = nil, caption: String = "", gymID: String? = nil) {
        self.kindRaw = kind.rawValue
        self.poseRaw = pose?.rawValue
        self.caption = caption
        self.gymID = gymID
        self.imageData = image.full
        self.thumbnailData = image.thumbnail
        self.pixelWidth = image.width
        self.pixelHeight = image.height
    }
}

extension Photo {
    /// The latest machine-settings picture for an exercise: at this gym first, else any.
    static func machineSettings(for exercise: Exercise, gymID: String?) -> Photo? {
        let pictures = exercise.photos.filter { $0.kind == .machine }.sorted { $0.createdAt > $1.createdAt }
        if let gymID, let here = pictures.first(where: { $0.gymID == gymID }) { return here }
        return gymID == nil ? pictures.first : pictures.first(where: { $0.gymID == nil })
    }

    /// Progress pictures by day, newest first, for the compare view.
    static func progressDays(_ photos: [Photo]) -> [(day: Date, photos: [Photo])] {
        let calendar = Calendar.current
        let progress = photos.filter { $0.kind == .progress }
        let groups = Dictionary(grouping: progress) { calendar.startOfDay(for: $0.day) }
        return groups.keys.sorted(by: >).map { day in
            (day, groups[day]!.sorted { ($0.pose?.sortIndex ?? 9, $0.createdAt) < ($1.pose?.sortIndex ?? 9, $1.createdAt) })
        }
    }
}

extension Photo.Pose {
    var sortIndex: Int { Photo.Pose.allCases.firstIndex(of: self) ?? 9 }
}
