import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// A backup folder (Gorm, 27 Dec; the free Apple account has no iCloud sync): the training CSV
/// plus the pictures. Progress pictures only when asked, since a backup is easy to share.
///
///     WERKS backup 2026-12-27/
///       training.csv
///       photos/2026-12-20 Bench Press (Barbell) machine 1.jpg
///       photos/2026-12-27 progress front 1.jpg
struct BackupFolder: FileDocument {
    static var readableContentTypes: [UTType] { [.folder] }

    var csv: String
    var photos: [Photo]
    var includeProgress: Bool

    init(csv: String, photos: [Photo], includeProgress: Bool) {
        self.csv = csv
        self.photos = photos
        self.includeProgress = includeProgress
    }

    init(configuration: ReadConfiguration) throws {
        throw CocoaError(.featureUnsupported)
    }

    static var folderName: String { "WERKS backup " + BackupFolder.day.string(from: Date()) }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        var pictures: [String: FileWrapper] = [:]
        var used: [String: Int] = [:]
        for photo in photos where includeProgress || !photo.isPrivate {
            let base = Self.fileName(for: photo)
            let count = (used[base] ?? 0) + 1
            used[base] = count
            let name = "\(base) \(count).jpg"
            let file = FileWrapper(regularFileWithContents: photo.imageData)
            file.preferredFilename = name
            pictures[name] = file
        }
        var children: [String: FileWrapper] = ["training.csv": FileWrapper(regularFileWithContents: Data(csv.utf8))]
        if !pictures.isEmpty { children["photos"] = FileWrapper(directoryWithFileWrappers: pictures) }
        let folder = FileWrapper(directoryWithFileWrappers: children)
        folder.preferredFilename = Self.folderName
        return folder
    }

    /// "2026-12-20 Bench Press (Barbell) machine", "2026-12-27 progress front".
    static func fileName(for photo: Photo) -> String {
        var parts = [day.string(from: photo.day)]
        if let exercise = photo.exercise?.name ?? photo.setEntry?.exercise?.name
            ?? photo.exerciseNote?.exercise?.name { parts.append(exercise) }
        parts.append(photo.kind.rawValue)
        if let pose = photo.pose { parts.append(pose.rawValue) }
        return parts.joined(separator: " ")
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
    }

    private static let day: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
}
