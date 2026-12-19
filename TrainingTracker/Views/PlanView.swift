import SwiftUI

/// Plan (was the Exercises tab). How plans work is still being designed with Gorm; the exercise
/// library moved to History in the meantime. Until then this page says what is coming.
struct PlanView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(title: "Plan")
            Text("No plan set")
                .type(.rounded(32))
                .padding(.top, 23)
            Text("Plans are on their way: a rotation of workouts and how often you train. Until then every workout is a free workout.")
                .type(.rounded(16))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
            Spacer()
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.background.ignoresSafeArea())
    }
}
