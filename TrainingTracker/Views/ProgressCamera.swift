import SwiftUI
import AVFoundation
import Vision
import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO

// Gorm's export "11 Tracking 1 - Weight - Add Picture - Camera ..." (28 Dec): the pose in Mono 32
// with an X, a hint under it, Head and Feet lines, the shutter (paper circle in an Accent ring),
// the timer at the left (cycles 0 / 3 / 5 / 10 s) and the ghost toggle at the right (the outline
// of the last picture of this pose).

/// Front camera with a person check on the live frames for the hint.
final class ProgressCamera: NSObject, ObservableObject, @unchecked Sendable {
    let session = AVCaptureSession()
    @Published var hint = "Stand so your head and feet touch the lines"
    @Published var denied = false

    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let queue = DispatchQueue(label: "werks.camera")
    private var lastCheck: CFTimeInterval = 0
    private var onPhoto: ((Data) -> Void)?

    /// Where the lines sit, as fractions of the screen height (export: y 164 and 704 of 852).
    var headLine: CGFloat = 164.0 / 852
    var feetLine: CGFloat = 704.0 / 852
    /// Share of the camera picture's width that the screen shows (aspect fill).
    var visibleWidth: CGFloat = 0.615

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            queue.async { self.configure() }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                if granted { self.queue.async { self.configure() } } else { DispatchQueue.main.async { self.denied = true } }
            }
        default:
            denied = true
        }
    }

    func stop() {
        queue.async { if self.session.isRunning { self.session.stopRunning() } }
    }

    func capture(_ done: @escaping (Data) -> Void) {
        onPhoto = done
        queue.async {
            let settings = AVCapturePhotoSettings()
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    private func configure() {
        guard session.inputs.isEmpty else {
            if !session.isRunning { session.startRunning() }
            return
        }
        session.beginConfiguration()
        session.sessionPreset = .photo
        if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
           let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
            session.addInput(input)
        }
        if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: queue)
        if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }
        // Upright and mirrored like the preview, so the picture is what the user saw.
        for connection in [photoOutput.connection(with: .video), videoOutput.connection(with: .video)].compactMap({ $0 }) {
            if connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = true
            }
        }
        session.commitConfiguration()
        session.startRunning()
    }

    /// "Step a little closer and move left": from the person's box against the two lines.
    private func check(_ buffer: CVPixelBuffer) {
        let request = VNDetectHumanRectanglesRequest()
        request.upperBodyOnly = false
        try? VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up).perform([request])
        let text: String
        if let box = request.results?.max(by: { $0.boundingBox.height < $1.boundingBox.height })?.boundingBox {
            // Vision's origin is bottom left.
            let top = 1 - box.maxY, bottom = 1 - box.minY
            let centre = (box.midX - 0.5) / visibleWidth + 0.5
            let wanted = feetLine - headLine
            var parts: [String] = []
            if bottom - top < wanted * 0.9 { parts.append("step a little closer") }
            else if bottom - top > wanted * 1.08 { parts.append("step back a little") }
            if centre < 0.44 { parts.append("move right") } else if centre > 0.56 { parts.append("move left") }
            if parts.isEmpty, top < headLine - 0.04 { parts.append("hold the phone a little higher") }
            if parts.isEmpty, top > headLine + 0.04 { parts.append("hold the phone a little lower") }
            text = parts.isEmpty ? "Good, hold still" : parts.joined(separator: " and ").capitalizedFirst
        } else {
            text = "Step into the picture"
        }
        DispatchQueue.main.async { if self.hint != text { self.hint = text } }
    }
}

extension ProgressCamera: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = CACurrentMediaTime()
        guard now - lastCheck > 0.4, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastCheck = now
        check(buffer)
    }
}

extension ProgressCamera: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard let data = photo.fileDataRepresentation() else { return }
        let done = onPhoto
        onPhoto = nil
        DispatchQueue.main.async { done?(data) }
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// The live picture, filling the screen.
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.preview.session = session
        view.preview.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {
        if let connection = view.preview.connection, connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
    }
}

/// Outline of the person in an earlier picture (Vision person segmentation, edge of the mask),
/// white on clear, the size of the picture.
enum GhostOutline {
    static func make(from data: Data) async -> CGImage? {
        await Task.detached(priority: .userInitiated) { () -> CGImage? in
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
            let request = VNGeneratePersonSegmentationRequest()
            request.qualityLevel = .accurate
            request.outputPixelFormat = kCVPixelFormatType_OneComponent8
            try? VNImageRequestHandler(cgImage: image).perform([request])
            guard let mask = request.results?.first?.pixelBuffer else { return nil }
            let size = CGSize(width: image.width, height: image.height)
            var ciMask = CIImage(cvPixelBuffer: mask)
            ciMask = ciMask.transformed(by: CGAffineTransform(scaleX: size.width / ciMask.extent.width,
                                                              y: size.height / ciMask.extent.height))
            let edge = CIFilter.morphologyGradient()
            edge.inputImage = ciMask
            edge.radius = Float(max(size.width, size.height) / 500)
            let alpha = CIFilter.maskToAlpha()
            alpha.inputImage = edge.outputImage
            guard let out = alpha.outputImage?.cropped(to: CGRect(origin: .zero, size: size)) else { return nil }
            return CIContext().createCGImage(out, from: out.extent)
        }.value
    }
}

struct ProgressCameraView: View {
    let pose: Photo.Pose
    /// The last picture of this pose, for the ghost.
    let ghost: Photo?
    var onPhoto: (Data) -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var camera = ProgressCamera()
    @AppStorage("camera.timer") private var timer = 0
    @AppStorage("camera.ghost") private var ghostOn = true
    @State private var outline: CGImage?
    @State private var countdown: Int?
    @State private var flash = false

    private static let timers = [0, 3, 5, 10]
    private let band = Color(white: 0.3)

    var body: some View {
        GeometryReader { proxy in
            let h = proxy.size.height
            let head = h * camera.headLine
            let feet = h * camera.feetLine
            ZStack(alignment: .topLeading) {
                Color(white: 0.5)
                CameraPreview(session: camera.session)
                if ghostOn {
                    if let outline {
                        Image(decorative: outline, scale: 1).resizable().scaledToFill()
                            .frame(width: proxy.size.width, height: h).clipped()
                            .opacity(0.9)
                    } else if let data = ghost?.thumbnailData, let image = UIImage(data: data) {
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(width: proxy.size.width, height: h).clipped()
                            .opacity(0.3)
                    }
                }
                // Bands above the head line and below the feet line.
                band.opacity(0.85).frame(height: head)
                band.opacity(0.85).frame(height: h - feet).offset(y: feet)
                guide("Head", y: head, width: proxy.size.width)
                guide("Feet", y: feet, width: proxy.size.width)

                // Title, X, hint.
                Text(pose.title.uppercased()).type(.mono(32))
                    .frame(width: proxy.size.width)
                    .position(x: proxy.size.width / 2, y: Theme.safeTop + 25)
                IconButton(.close, label: "Close") { close() }
                    .position(x: proxy.size.width - Theme.margin - 20, y: Theme.safeTop + 25)
                Text(camera.denied ? "Camera access is off for WERKS. Turn it on in Settings." : camera.hint)
                    .paragraph(.rounded(16))
                    .lineLimit(nil)
                    .multilineTextAlignment(.center)
                    .frame(width: proxy.size.width - 64)
                    .position(x: proxy.size.width / 2, y: Theme.safeTop + 68)
                    .animation(.easeOut(duration: 0.2), value: camera.hint)

                if let countdown {
                    Text("\(countdown)").type(.mono(96))
                        .position(x: proxy.size.width / 2, y: (head + feet) / 2)
                        .contentTransition(.numericText(countsDown: true))
                }
                Color.white.opacity(flash ? 0.8 : 0).allowsHitTesting(false)

                // Timer, shutter, ghost.
                HStack(spacing: 0) {
                    roundButton(icon: timerIcon, on: timer > 0, label: "Timer \(timer) seconds") {
                        let next = (Self.timers.firstIndex(of: timer) ?? 0) + 1
                        timer = Self.timers[next % Self.timers.count]
                    }
                    Spacer(minLength: 0)
                    Button { shoot() } label: {
                        ZStack {
                            Circle().fill(Theme.paper).frame(width: 64, height: 64)
                            Circle().strokeBorder(Theme.accent, lineWidth: 2).frame(width: 80, height: 80)
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(countdown != nil || camera.denied)
                    .accessibilityLabel("Take picture")
                    Spacer(minLength: 0)
                    roundButton(icon: .profile, on: ghostOn, label: "Outline of the last picture") {
                        ghostOn.toggle()
                    }
                    .opacity(ghost == nil ? 0.3 : 1)
                    .disabled(ghost == nil)
                }
                .padding(.horizontal, Theme.margin)
                .frame(width: proxy.size.width)
                .position(x: proxy.size.width / 2, y: h - 62)
            }
            .foregroundStyle(Theme.paper)
        }
        .ignoresSafeArea()
        .statusBarHidden(false)
        .preferredColorScheme(.dark)
        .onAppear { camera.start() }
        .onDisappear { camera.stop() }
        .task {
            if let data = ghost?.imageData { outline = await GhostOutline.make(from: data) }
        }
    }

    private var timerIcon: AppIcon {
        switch timer {
        case 3: .timer3
        case 5: .timer5
        case 10: .timer10
        default: .timer0
        }
    }

    private func guide(_ label: String, y: CGFloat, width: CGFloat) -> some View {
        HStack(spacing: 16) {
            Text(label).type(.rounded(12))
            Rectangle().fill(Theme.paper).frame(height: 1)
            Text(label).type(.rounded(12))
        }
        .padding(.horizontal, Theme.margin)
        .frame(width: width)
        .position(x: width / 2, y: y)
    }

    /// 56 pt circle: on = paper with an ink icon, off = translucent with a paper icon.
    private func roundButton(icon: AppIcon, on: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            IconView(icon, size: 40)
                .foregroundStyle(on ? Theme.ink : Theme.paper)
                .frame(width: 56, height: 56)
                .background(on ? Theme.paper : Color.white.opacity(0.2), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func shoot() {
        guard timer > 0 else { take(); return }
        Task { @MainActor in
            for left in stride(from: timer, through: 1, by: -1) {
                withAnimation(.snappy) { countdown = left }
                try? await Task.sleep(for: .seconds(1))
            }
            countdown = nil
            take()
        }
    }

    private func take() {
        withAnimation(.easeOut(duration: 0.08)) { flash = true }
        withAnimation(.easeIn(duration: 0.3).delay(0.08)) { flash = false }
        camera.capture { data in
            onPhoto(data)
            close()
        }
    }

    private func close() {
        camera.stop()
        dismiss()
    }
}
