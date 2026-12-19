import SwiftUI

/// Figma "00 Splash Screen": Gorm's two hares (324 × 404, 2.1 pt lines) centred on Base A.
/// Shown for a moment at launch, then it fades into the app.
struct SplashView: View {
    var body: some View {
        // Figma "00 Splash Screen" (18 Dec): hares artboard 324 × 404 at x 35, y 202 (drawing spans x 53–341, y 225–583); WERKS (Mono 16)
        // at x 64, y 616 with "Labor omnia vincit" (Rounded 12) under it at y 636.
        ZStack(alignment: .topLeading) {
            Theme.background
            Image("hares")
                .resizable()
                .renderingMode(.template)
                .frame(width: 324, height: 404)
                .offset(x: 35, y: 202)
            VStack(alignment: .leading, spacing: 4) {
                Text("WERKS").type(.mono(16))
                Text("Labor omnia vincit").type(.rounded(12))
            }
            .offset(x: 64, y: 616)
        }
        .foregroundStyle(Theme.ink)
        .frame(width: 393, height: 852, alignment: .topLeading)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
            .ignoresSafeArea()
            .figmaOverlay("splash")
            .accessibilityHidden(true)
    }
}

#Preview {
    SplashView()
}
