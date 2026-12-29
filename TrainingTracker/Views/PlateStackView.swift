import SwiftUI

// MARK: - Plate calculator in the logger (sketches "16 Logger - Plates link 1", 21 Dec)

/// One side of the bar for the weight in the stepper: the left bar with its shoulder, the plates
/// heaviest first (1 pt apart), the collar and the bar's right end, with "N x kg" rows beside it
/// and the bar's weight under it. Gorm's rule: the right end stays at x 232 (216 pt in from the
/// margin); plates, collar and right end share 166 pt, the right end shrinking from 40 to 4 pt,
/// before the left bar gives way. Plates slide on and off the bar end as the weight changes.
///
/// Drawn in a 128 pt block under the title row; coordinates are from the block's top-left
/// (screen x 16, y 160), and the plates hang 18 pt below it.
struct PlateStack: View {
    let load: PlateLoad
    /// Tapping the bar weight swaps the bar (Gorm, 21 Dec).
    var onBarTap: () -> Void = {}

    /// No plate motion while the logger slides in and fills in its starting weight.
    @State private var ready = false

    /// Bar centre line, from the block top (screen y 248).
    static let barY: CGFloat = 88
    /// The right end of the bar, from the margin (screen x 232).
    static let barEnd: CGFloat = 216
    /// The list's right edge, from the margin (screen x 312).
    static let listEnd: CGFloat = 296

    struct Placed: Identifiable {
        let id: String
        let kg: Double
        let x: CGFloat
    }

    struct Geometry {
        let plates: [Placed]
        let collarX: CGFloat
        let rightEnd: CGFloat
        /// Where the left bar's shoulder ends (2 pt before the first plate).
        let shoulderEnd: CGFloat
    }

    static func geometry(_ side: [Double], collar: Bool = true) -> Geometry {
        let platesWidth = side.reduce(0) { $0 + PlateShape.width($1) } + CGFloat(max(0, side.count - 1))
        let stack = collar ? platesWidth + (side.isEmpty ? 0 : 1) + PlateCollar.width : platesWidth
        let rightEnd = min(40, max(4, 164 - stack))
        let left = barEnd - rightEnd - 2 - stack
        var x = left
        var placed: [Placed] = []
        for (index, kg) in side.enumerated() {
            placed.append(Placed(id: "\(index)-\(kg)", kg: kg, x: x))
            x += PlateShape.width(kg) + 1
        }
        return Geometry(plates: placed, collarX: side.isEmpty ? left : x, rightEnd: rightEnd,
                        shoulderEnd: left - 2)
    }

    var body: some View {
        let geo = Self.geometry(load.perSide, collar: load.collar != nil)
        let rows = Self.rows(load.perSide)
        ZStack(alignment: .topLeading) {
            // Left bar and its 8 × 26 shoulder.
            BarSegment(height: 8)
                .frame(width: max(0, geo.shoulderEnd - 8), height: 8)
                .offset(y: Self.barY - 4)
            BarShoulder()
                .frame(width: 8, height: 26)
                .offset(x: geo.shoulderEnd - 8, y: Self.barY - 13)

            ForEach(geo.plates) { plate in
                PlateShape(kg: plate.kg)
                    .frame(width: PlateShape.width(plate.kg), height: PlateShape.height(plate.kg))
                    .offset(x: plate.x, y: Self.barY - PlateShape.height(plate.kg) / 2)
                    // On and off over the bar's end.
                    .transition(.offset(x: 36).combined(with: .opacity))
            }

            if load.collar != nil {
                PlateCollar()
                    .frame(width: PlateCollar.width, height: 24)
                    .offset(x: geo.collarX, y: Self.barY - 12)
                    .transition(.offset(x: 36).combined(with: .opacity))
            }
            BarSegment(height: 12, roundedEnd: true)
                .frame(width: geo.rightEnd, height: 12)
                .offset(x: Self.barEnd - geo.rightEnd, y: Self.barY - 6)

            Button(action: onBarTap) {
                Text(load.bar.formatted(.number.locale(.werks)))
                    .type(.mono(16))
                    .contentTransition(.numericText())
                    .contentShape(Rectangle().inset(by: -12))
            }
            .buttonStyle(.plain)
            .offset(y: 101)
            .accessibilityLabel("Bar \(load.bar.formatted(.number.locale(.werks))) kg")
            .accessibilityHint("Swaps the bar")

            // Up to six rows centred on the bar; more start at the top and fade out at the bottom.
            VStack(alignment: .trailing, spacing: 4) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    Text("\(row.count) × \(row.kg.formatted(.number.locale(.werks)))")
                        .type(.mono(16))
                        .opacity(rows.count > 6 && index >= 6 ? (index == 6 ? 0.45 : index == 7 ? 0.15 : 0) : 1)
                        .contentTransition(.identity)
                        .transition(.identity)
                }
            }
            .frame(width: Self.listEnd, alignment: .trailing)
            .offset(y: rows.count > 6 ? 10 : Self.barY - 8 - CGFloat(rows.count - 1) * 10)
            // The rows change in place: no cross-fade (it doubled them up on Gorm's phone), and no
            // animation blocker either, which stopped the list from sliding in with the page.
        }
        .frame(maxWidth: .infinity, minHeight: 128, maxHeight: 128, alignment: .topLeading)
        .animation(ready ? .spring(response: 0.5, dampingFraction: 0.86) : nil, value: load)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { ready = true }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Self.spoken(load))
    }

    static func rows(_ side: [Double]) -> [(count: Int, kg: Double)] {
        var rows: [(count: Int, kg: Double)] = []
        for kg in side {
            if let last = rows.last, last.kg == kg {
                rows[rows.count - 1].count += 1
            } else {
                rows.append((1, kg))
            }
        }
        return rows
    }

    static func spoken(_ load: PlateLoad) -> String {
        let bar = load.bar.formatted(.number.locale(.werks))
        if load.perSide.isEmpty { return "Empty \(bar) kg bar" }
        let plates = rows(load.perSide).map { "\($0.count) × \($0.kg.formatted(.number.locale(.werks))) kg" }
        return "\(bar) kg bar, each side: " + plates.joined(separator: ", ")
    }
}

/// The weight-stack plates from Gorm's assets: Olympic colours for 25–10 kg, white 5 kg, greys
/// for the small change plates (Gorm: repeat or go grey). Light top, darker 2 pt edge.
struct PlateShape: View {
    let kg: Double

    static func width(_ kg: Double) -> CGFloat {
        switch kg {
        case 25: 24
        case 20: 20
        case 15: 16
        case 10: 12
        case 5: 8
        case 0.5, 0.25: 2
        default: 6
        }
    }

    static func height(_ kg: Double) -> CGFloat { kg >= 10 ? 116 : kg >= 2 ? 54 : 32 }

    private var color: Color {
        switch kg {
        case 25: Color(hex: 0xEE334E)
        case 20: Color(hex: 0x0081C8)
        case 15: Color(hex: 0xFFD100)
        case 10: Color(hex: 0x00BD5C)
        case 5: .white
        case 1.25, 1: Color(hex: 0x808088)
        case 0.5, 0.25: Color(hex: 0x999999)
        default: Color(hex: 0x808080)
        }
    }

    var body: some View {
        let radius: CGFloat = kg >= 5 ? 2 : 1
        RoundedRectangle(cornerRadius: radius)
            .fill(color)
            .overlay {
                RoundedRectangle(cornerRadius: radius)
                    .fill(LinearGradient(colors: [.white.opacity(0.2), .white.opacity(0)],
                                         startPoint: .top, endPoint: .center))
            }
            .overlay {
                if kg >= 1 {
                    RoundedRectangle(cornerRadius: radius)
                        .strokeBorder(LinearGradient(colors: [.black.opacity(0.2), .black.opacity(0)],
                                                     startPoint: .bottom, endPoint: .top),
                                      lineWidth: kg == 5 ? 0 : 2)
                }
            }
    }
}

/// The 11 × 24 collar: dark grey with three grip lines.
struct PlateCollar: View {
    static let width: CGFloat = 11

    var body: some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(Color(hex: 0x464646))
            .overlay {
                VStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { _ in
                        Rectangle().fill(Color(hex: 0x2B2D2C).opacity(0.5)).frame(height: 2)
                    }
                }
                .padding(.horizontal, 1)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 2)
                    .strokeBorder(LinearGradient(colors: [.black.opacity(0.2), .black.opacity(0)],
                                                 startPoint: .bottom, endPoint: .top), lineWidth: 2)
            }
    }
}

/// Bar steel: #BDBDBD with a light top and a darker bottom half, as in the bar assets.
struct BarSegment: View {
    var height: CGFloat
    var roundedEnd = false

    var body: some View {
        UnevenRoundedRectangle(bottomTrailingRadius: roundedEnd ? 1 : 0, topTrailingRadius: roundedEnd ? 1 : 0)
            .fill(Color(hex: 0xBDBDBD))
            .overlay {
                LinearGradient(colors: [Color(hex: 0xE5E5E5), Color(hex: 0xE5E5E5).opacity(0)],
                               startPoint: .top, endPoint: .bottom)
            }
            .overlay {
                LinearGradient(stops: [.init(color: .black.opacity(0), location: 0.5),
                                       .init(color: .black.opacity(0.4), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .clipShape(UnevenRoundedRectangle(bottomTrailingRadius: roundedEnd ? 1 : 0,
                                              topTrailingRadius: roundedEnd ? 1 : 0))
    }
}

/// The left bar's 8 × 26 shoulder.
struct BarShoulder: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 1)
            .fill(Color(hex: 0xBDBDBD))
            .overlay {
                LinearGradient(stops: [.init(color: .black.opacity(0), location: 0.5),
                                       .init(color: .black.opacity(0.4), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .clipShape(RoundedRectangle(cornerRadius: 1))
            .overlay(alignment: .trailing) {
                Rectangle().fill(.white.opacity(0.2)).frame(width: 1)
            }
    }
}

// MARK: - Warning card (sketch "04 Warning - PopUp")

/// The plates can't make the weight: an Accent card grows out of the warning icon (like the aim
/// card from the crosshair), with "Use N kg" (the closest under) and "Change plate setup".
struct PlateWarningOverlay: View {
    @Binding var isPresented: Bool
    let target: Double
    let load: PlateLoad
    var onUse: (Double) -> Void
    var onUpdateStack: () -> Void

    @State private var expanded = false

    /// The icon's top on screen (y 283); the card's top is 285.
    static let iconTop: CGFloat = 283

    private var underBar: Bool { target < load.empty - 0.0001 }
    private var use: Double { underBar ? load.empty : load.total }

    private var message: String {
        let kg = { (x: Double) in x.oneDecimal }
        if underBar {
            let what = load.collar ?? 0 > 0 ? "The bar with collars" : "The empty bar"
            return "\(what) is \(kg(load.empty))kg, so \(kg(target))kg can't be loaded."
        }
        return "Your current plate selection can't reach \(kg(target))kg. Closest under is \(kg(load.total))kg."
    }

    var body: some View {
        GeometryReader { proxy in
            card(width: proxy.size.width - 2 * Theme.margin)
        }
        .onAppear { withAnimation(CardMotion.grow) { expanded = true } }
    }

    private func card(width cardWidth: CGFloat) -> some View {
        ZStack(alignment: .topTrailing) {
            Theme.background.opacity(expanded ? 0.7 : 0)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { close() }

            ZStack(alignment: .topLeading) {
                IconButton(.close, label: "Close") { close() }
                    .trailing(20, 20)
                    .buildIn(0, shown: expanded)
                Text("WARNING")
                    .type(.mono(16))
                    .at(32, 32)
                    .buildIn(1, shown: expanded)
                Text(message)
                    .font(Theme.rounded(12)).tracking(0.24)
                    .lineSpacing(4)
                    .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                    .frame(width: 280, alignment: .leading)
                    .at(32, 95)
                    .buildIn(2, shown: expanded)
                VStack(spacing: 8) {
                    Button("Use \(use.oneDecimal) kg") { close { onUse(use) } }
                        .buttonStyle(CardPillStyle(background: Theme.paper, foreground: Theme.accent))
                    Button("Change plate setup") { close(then: onUpdateStack) }
                        .buttonStyle(CardPillStyle(foreground: Theme.paper, outlined: true))
                }
                .padding(.horizontal, 32)
                .padding(.top, 174)
                .buildIn(3, shown: expanded)
            }
            .frame(width: cardWidth, height: 310, alignment: .topLeading)
            .frame(width: expanded ? cardWidth : 40, height: expanded ? 310 : 40, alignment: .topTrailing)
            .foregroundStyle(Theme.paper)
            .background(Theme.accent)
            .clipShape(RoundedRectangle(cornerRadius: expanded ? 40 : 20))
            .cardOutline(cornerRadius: expanded ? 40 : 20, shown: expanded)
            .cardShadow(expanded)
            .opacity(expanded ? 1 : 0)
            .animation(.linear(duration: 0.14).delay(expanded ? 0 : 0.3), value: expanded)
            .padding(.top, (expanded ? Self.iconTop + 2 : Self.iconTop) - Theme.safeTop)
            .padding(.trailing, Theme.margin)
        }
    }

    private func close(then next: @escaping () -> Void = {}) {
        withAnimation(CardMotion.close) {
            expanded = false
        } completion: {
            isPresented = false
            next()
        }
    }
}

/// The 48 pt pills inside cards (28 Dec export): Mono 16, 16 pt corners, 32 pt card padding.
struct CardPillStyle: ButtonStyle {
    var background: Color = Theme.ink
    var foreground: Color = Theme.paper
    /// 1 pt outline in the text colour, no fill (the "Not yet" pill).
    var outlined = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .type(.mono(16))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: 48, maxHeight: 48)
            .background(outlined ? .clear : background, in: RoundedRectangle(cornerRadius: 16))
            .overlay {
                if outlined { RoundedRectangle(cornerRadius: 16).strokeBorder(foreground, lineWidth: 1) }
            }
            .contentShape(RoundedRectangle(cornerRadius: 16))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
