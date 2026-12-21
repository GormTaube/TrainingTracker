import SwiftUI

/// Gorm's "End workout" sketches (21 Dec). Ending moved out of the timer card:
/// - the workout list has an 80 pt Accent circle with an X at the bottom left; its Accent card
///   ("End now" on a Base A pill) grows out of the circle and shrinks back into it;
/// - tapping Started / the elapsed time opens the same card;
/// - in a plan workout, logging the last planned set brings up the sage version in the logger
///   ("End now" charcoal, "Not yet" outlined).
struct EndWorkoutCard: View {
    enum Style { case fromCircle, allSetsDone }

    @Binding var isPresented: Bool
    var style: Style = .fromCircle
    let start: Date
    let setCount: Int
    var onEnd: () -> Void

    @State private var expanded = false

    private static let circle: CGFloat = 80
    /// Card heights from the sketches: 310 (one pill) and 366 (two).
    private var cardHeight: CGFloat { style == .fromCircle ? 310 : 366 }
    /// Card bottoms: 581 and 609 on the 852 pt sketch frame, kept as distances from the bottom.
    private var bottomGap: CGFloat { style == .fromCircle ? 852 - 581 : 852 - 609 }
    private var fill: Color { style == .fromCircle ? Theme.accent : Theme.sage }
    private var ink: Color { style == .fromCircle ? Theme.paper : Theme.ink }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width - 2 * Theme.margin
            let height = proxy.size.height
            let circleCenter = CGPoint(x: Theme.margin + Self.circle / 2,
                                       y: height - Theme.bottomInset - Self.circle / 2)
            let cardCenter = CGPoint(x: proxy.size.width / 2, y: height - bottomGap - cardHeight / 2)
            let fromCircle = style == .fromCircle
            let open = expanded || !fromCircle

            ZStack(alignment: .topLeading) {
                Theme.background.opacity(expanded ? 0.7 : 0)
                    .onTapGesture { close() }

                ZStack(alignment: .topLeading) {
                    content
                        .frame(width: width, height: cardHeight, alignment: .topLeading)
                }
                .frame(width: open ? width : Self.circle, height: open ? cardHeight : Self.circle,
                       alignment: .topLeading)
                .background(fill)
                .clipShape(RoundedRectangle(cornerRadius: 40))
                .cardOutline(cornerRadius: 40, shown: expanded)
                .cardShadow(expanded)
                // Sage card (logger): rises a little and scales in, like the other bottom cards.
                .scaleEffect(fromCircle ? 1 : (expanded ? 1 : 0.94), anchor: .bottom)
                .opacity(fromCircle ? 1 : (expanded ? 1 : 0))
                .position(fromCircle ? (expanded ? cardCenter : circleCenter)
                          : CGPoint(x: cardCenter.x, y: cardCenter.y + (expanded ? 0 : 40)))
            }
        }
        .ignoresSafeArea()
        .onAppear { withAnimation(CardMotion.open) { expanded = true } }
    }

    /// In card coordinates (sketch: title y 39, line 103, Duration 140, pills 231 and 287).
    private var content: some View {
        ZStack(alignment: .topLeading) {
            Group {
                Text("END WORKOUT")
                    .type(.mono(16))
                    .at(32, 34)
                IconButton(.close, label: "Close") { close() }
                    .trailing(20, 20)
            }
            .buildIn(0, shown: expanded)

            Text(style == .fromCircle ? "Unlogged sets are dropped." : "Every planned set is logged.")
                .type(.rounded(16))
                .at(32, 98)
                .buildIn(1, shown: expanded)

            Group {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Duration").type(.rounded(12))
                    Text(start, style: .timer).type(.mono(32)).monospacedDigit()
                }
                .at(32, 134)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Sets").type(.rounded(12))
                    Text("\(setCount)").type(.mono(32)).monospacedDigit()
                }
                .at(247, 134)
            }
            .buildIn(2, shown: expanded)

            VStack(spacing: 8) {
                Button("End now") { close(then: onEnd) }
                    .buttonStyle(CardPillStyle(background: style == .fromCircle ? Theme.paper : Theme.ink,
                                               foreground: style == .fromCircle ? Theme.ink : Theme.paper))
                if style == .allSetsDone {
                    Button("Not yet") { close() }
                        .buttonStyle(CardPillStyle(foreground: Theme.ink, outlined: true))
                }
            }
            .padding(.horizontal, 32)
            .padding(.top, 231)
            .buildIn(3, shown: expanded)
        }
        .foregroundStyle(ink)
    }

    private func close(then next: @escaping () -> Void = {}) {
        withAnimation(CardMotion.push) {
            expanded = false
        } completion: {
            isPresented = false
            next()
        }
    }
}
