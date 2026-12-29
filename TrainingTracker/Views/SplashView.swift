import SwiftUI

/// Where Home draws the hares and WERKS, so the splash can land on them.
@MainActor @Observable
final class SplashStage {
    static let shared = SplashStage()
    var hares: CGRect = .zero
    var title: CGRect = .zero
    /// The splash has landed: Home shows its own hares and title.
    var landed = false
}

/// Figma "00 Splash Screen" (Gorm, 29 Dec): the sage hares, 324 × 404 at (35, 223), with WERKS
/// (Mono 16, y 224) and "Labor omnia vincit" above them at x 64. After 1.2 s the hares shrink into
/// their place on Home, WERKS moves up into the header and the page fades in around them.
struct SplashView: View {
    var onDone: () -> Void
    @State private var moving = false
    @State private var clear = false

    var body: some View {
        GeometryReader { proxy in
            let stage = SplashStage.shared
            let x = (proxy.size.width - 393) / 2
            let y = (proxy.size.height - 852) / 2
            let from = CGRect(x: x + 35, y: y + 223, width: 324, height: 404)
            let hares = moving && stage.hares.width > 0 ? stage.hares : from
            let title = moving && stage.title.width > 0 ? stage.title.origin : CGPoint(x: x + 64, y: y + 224)
            ZStack(alignment: .topLeading) {
                Theme.background.opacity(clear ? 0 : 1)
                Image("hares")
                    .resizable()
                    .frame(width: hares.width, height: hares.height)
                    .offset(x: hares.minX, y: hares.minY)
                WerksTitle()
                    .offset(x: title.x, y: title.y)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        .foregroundStyle(Theme.ink)
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .task {
            try? await Task.sleep(for: .seconds(1.2))
            // On another page (or before Home is laid out) there is nothing to land on: fade only.
            withAnimation(.timingCurve(0.5, 0, 0.15, 1, duration: 0.95)) { moving = true }
            withAnimation(.easeOut(duration: 0.45).delay(0.5)) { clear = true }
            try? await Task.sleep(for: .seconds(1))
            SplashStage.shared.landed = true
            onDone()
        }
    }
}

/// WERKS (Mono 16) with "Labor omnia vincit" (Rounded 12) 4 pt under it: splash and Home header.
struct WerksTitle: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("WERKS").type(.mono(16))
            Text("Labor omnia vincit").type(.rounded(12))
        }
        .fixedSize()
    }
}

#Preview {
    SplashView {}
}
