import Foundation
import ImageIO
import UniformTypeIdentifiers
import LocalAuthentication

/// Turns a picked or taken picture into what WERKS keeps: shrunk, turned upright, and with
/// no metadata (no location, no camera details), so a shared export can't leak where it was taken.
enum PhotoStore {
    struct Prepared {
        let full: Data
        let thumbnail: Data
        let width: Int
        let height: Int
    }

    static let fullPixels = 1600
    static let thumbnailPixels = 400
    static let quality = 0.8

    enum Failure: Error { case unreadable }

    /// From the picker (`PhotosPickerItem.loadTransferable(type: Data.self)`) or the camera's
    /// JPEG/HEIC data. Runs off the main thread: decoding a 48 MP photo takes a moment.
    static func prepare(_ data: Data) async throws -> Prepared {
        try await Task.detached(priority: .userInitiated) {
            guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
                  let full = downsample(source, to: fullPixels),
                  let thumb = downsample(source, to: thumbnailPixels),
                  let fullData = jpeg(full), let thumbData = jpeg(thumb)
            else { throw Failure.unreadable }
            return Prepared(full: fullData, thumbnail: thumbData, width: full.width, height: full.height)
        }.value
    }

    /// Decodes straight to the target size (never the whole photo in memory) and applies the
    /// EXIF rotation, so the stored image is upright and needs no orientation tag.
    private static func downsample(_ source: CGImageSource, to pixels: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// JPEG with only the pixels: no EXIF, GPS or TIFF dictionaries are written.
    private static func jpeg(_ image: CGImage) -> Data? {
        let out = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? out as Data : nil
    }
}

/// Optional lock on progress pictures (Settings, later): Face ID / Touch ID, falling back to
/// the passcode. Unlocked once per app session.
@MainActor
enum PrivacyLock {
    static let enabledKey = "photos.progressLocked"
    private(set) static var unlocked = false

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

    /// True when progress pictures may be shown now (lock off, already unlocked, or unlocked here).
    static func unlock() async -> Bool {
        guard isEnabled, !unlocked else { return true }
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // No passcode on the phone: nothing to lock with.
            return true
        }
        let ok = (try? await context.evaluatePolicy(.deviceOwnerAuthentication,
                                                    localizedReason: "Show your progress pictures")) ?? false
        unlocked = ok
        return ok
    }

    /// Called when the app goes to the background, so the next look asks again.
    static func lock() { unlocked = false }
}
