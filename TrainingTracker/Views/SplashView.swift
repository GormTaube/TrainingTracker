import SwiftUI

/// Figma "00 Splash Screen": Gorm's two hares (324 × 404, 2.1 pt lines) centred on Base A.
/// Shown for a moment at launch, then it fades into the app.
struct SplashView: View {
    var body: some View {
        Image("hares")
            .resizable()
            .renderingMode(.template)
            .foregroundStyle(Theme.ink)
            .frame(width: 324, height: 404)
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
