import SwiftUI

/// Gorm's "End workout" sketches (21 Dec). Ending moved out of the timer card:
/// - the workout list has an 80 pt Accent circle with an X at the bottom left; its Accent card
///   ("End now" on a Base A pill) grows out of the circle and shrinks back into it;
/// - tapping Started / the elapsed time opens the same card;
/// - in a plan workout, logging the last planned set brings up the sage version in the logger
///   ("End now" charcoal, "Continue" outlined).
struct EndWorkoutCard: View {
    /// 28 Dec export: three cards, same 340 pt plate (410 with a gym), bottom at y 596.
    /// - fromCircle: Accent "END WORKOUT", grown from the X circle; End now (Base A) + Cancel (outlined).
    /// - duration: sage "WORKOUT", from tapping Started / the elapsed time; End now + Continue.
    /// - allSetsDone: sage "WORKOUT DONE", shown by the app once every planned set is logged.
    enum Style { case fromCircle, duration, allSetsDone }

    @Binding var isPresented: Bool
    var style: Style = .fromCircle
    let start: Date
    let setCount: Int
    /// The checked-in gym; only shown when the person uses gyms.
    var gymName: String? = nil
    var onEnd: () -> Void
    /// Throws the workout away (asks first). Only offered once something is logged:
    /// with nothing logged, End now already keeps nothing.
    var onDiscard: (() -> Void)? = nil

    @State private var expanded = false

    private static let circle: CGFloat = 80
    private var showsGym: Bool { style != .fromCircle && !(gymName ?? "").isEmpty }
    /// Gym row adds 70 pt (Location label + name).
    private var extra: CGFloat { showsGym ? 70 : 0 }
    private var showsDiscard: Bool { onDiscard != nil && setCount > 0 && style != .allSetsDone }
    /// Discard workout: a third (outlined) pill, 8 pt under Cancel.
    private var discardExtra: CGFloat { showsDiscard ? 56 : 0 }
    /// Gorm (28 Dec): 32 pt from the numbers to the first pill and from the last pill to the
    /// bottom: numbers end at 194, pills from 226, two pills end at 330, + 32.
    private var cardHeight: CGFloat { 362 + extra + discardExtra }
    /// Card bottom 596 on the 852 pt frame, kept as a distance from the bottom.
    private var bottomGap: CGFloat { 852 - 596 }
    private var fill: Color { style == .fromCircle ? Theme.accent : Theme.sage }
    private var ink: Color { style == .fromCircle ? Theme.paper : Theme.ink }

    private var title: String {
        switch style {
        case .fromCircle: "END WORKOUT"
        case .duration: "WORKOUT"
        case .allSetsDone: "WORKOUT DONE"
        }
    }

    private var message: String {
        // Nothing logged: the workout isn't kept (TodayView.finish drops it), so say so.
        if setCount == 0 { return "Nothing is logged, so this workout won't be saved." }
        return switch style {
        case .fromCircle: "Unlogged sets are dropped."
        case .duration: "Ending now drops unlogged sets."
        case .allSetsDone: "Every planned set is logged. Well done!"
        }
    }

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
                // Sage cards rise a little and scale in, like the other bottom cards.
                .scaleEffect(fromCircle ? 1 : (expanded ? 1 : 0.94), anchor: .bottom)
                .opacity(fromCircle ? 1 : (expanded ? 1 : 0))
                .position(fromCircle ? (expanded ? cardCenter : circleCenter)
                          : CGPoint(x: cardCenter.x, y: cardCenter.y + (expanded ? 0 : 40)))
            }
        }
        .ignoresSafeArea()
        .onAppear { withAnimation(CardMotion.grow) { expanded = true } }
    }

    /// In card coordinates (export: title 34, text 83, Duration 144, Gym 214, pills 204 / 260 + gym row).
    private var content: some View {
        ZStack(alignment: .topLeading) {
            Group {
                Text(title)
                    .type(.mono(16))
                    .at(32, 34)
                IconButton(.close, label: "Close") { close() }
                    .trailing(20, 20)
            }
            .buildIn(0, shown: expanded)

            // Wraps inside the card's 32 pt padding (two lines fit above Duration).
            Text(message)
                .type(.rounded(16))
                .lineLimit(2)
                .frame(width: 297, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .at(32, 83)
                .buildIn(1, shown: expanded)

            Group {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Duration").type(.rounded(12))
                    Text(start, style: .timer).type(.mono(32)).monospacedDigit()
                }
                .at(32, 144)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Sets").type(.rounded(12))
                    Text("\(setCount)").type(.mono(32)).monospacedDigit()
                }
                .at(247, 144)
                if showsGym, let gymName {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Gym").type(.rounded(12))
                        Text(gymName).type(.mono(32)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .padding(.trailing, 32)
                    .at(32, 214)
                }
            }
            .buildIn(2, shown: expanded)

            VStack(spacing: 8) {
                if style == .fromCircle {
                    Button("End now") { close(then: onEnd) }
                        .buttonStyle(CardPillStyle(background: Theme.paper, foreground: Theme.accent))
                    Button("Cancel") { close() }
                        .buttonStyle(CardPillStyle(foreground: Theme.paper, outlined: true))
                } else {
                    Button("End now") { close(then: onEnd) }
                        .buttonStyle(CardPillStyle())
                    Button("Continue") { close() }
                        .buttonStyle(CardPillStyle(foreground: Theme.ink, outlined: true))
                }
                // Gorm (28 Dec): both secondary actions outlined.
                if showsDiscard, let onDiscard {
                    Button("Discard workout") { close(then: onDiscard) }
                        .buttonStyle(CardPillStyle(foreground: ink, outlined: true))
                }
            }
            .padding(.horizontal, 32)
            .padding(.top, 226 + extra)
            .buildIn(3, shown: expanded)
        }
        .foregroundStyle(ink)
    }

    private func close(then next: @escaping () -> Void = {}) {
        withAnimation(CardMotion.shrink) {
            expanded = false
        } completion: {
            isPresented = false
            next()
        }
    }
}
