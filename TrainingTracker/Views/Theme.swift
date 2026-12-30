import SwiftUI

/// Colours and type from Gorm's Figma sketches (Dec 2026).
/// Type is SF Mono for headings and numbers, SF Rounded for body text.
enum Theme {
    // MARK: Colours

    // Day and Night are the Figma file's two variable modes. Base A is the page, Base A2 the
    // floating cards, Primary the text and dark surfaces, Accent the highlights.

    /// Page background ("Base A"): warm light grey / black.
    static let background = Color(day: 0xE6E5E3, night: 0x000000)
    /// Text and primary buttons on the page ("Primary"): charcoal / deep red.
    static let ink = Color(day: 0x2B2D2C, night: 0xA02500)
    /// Dark surfaces: the menu and the add-exercise sheet ("Primary").
    static let charcoal = ink
    /// Text on charcoal ("Base A").
    static let paper = background
    /// Floating cards: aim, timer settings, choices ("Base A2"): sage / near black.
    static let sage = Color(day: 0xC0C3B0, night: 0x151916)
    /// Accent ("Accent"): charts, End workout, toggles.
    static let accent = Color(day: 0xDB714F, night: 0xE03700)
    /// Secondary text on the page (Figma "Secondary/Primary": Primary at 60 %).
    static let secondaryInk = ink.opacity(Self.secondaryOpacity)

    // Gorm's colour library (27 Dec): every colour has a Secondary (60 %) and a Dimmed (30 %)
    // version, as opacity so it takes the colour of what's behind it.
    static let secondaryOpacity = 0.6
    static let dimmedOpacity = 0.3
    /// "Dimmed/Primary": quiet numbers and labels (e.g. the kg under the strength scale).
    static let dimmedInk = ink.opacity(dimmedOpacity)
    static let secondaryBackground = background.opacity(secondaryOpacity)
    static let dimmedBackground = background.opacity(dimmedOpacity)
    static let secondarySage = sage.opacity(secondaryOpacity)
    static let dimmedSage = sage.opacity(dimmedOpacity)
    static let secondaryAccent = accent.opacity(secondaryOpacity)
    static let dimmedAccent = accent.opacity(dimmedOpacity)

    // Feedback (Figma "Feedback"). Night versions wait for Gorm's night mode.
    static let positive = Color(day: 0x7DC88B, night: 0x5E9A69)
    static let amber = Color(day: 0xFFC37A, night: 0xC9965A)
    static let negative = Color(day: 0xEC8E8E, night: 0xB86A6A)
    /// Hairline dividers.
    static let hairline = ink.opacity(0.35)

    // MARK: Type (Figma text styles)

    /// SF Mono Medium, tracking −2 %: "App/Mono/16", "App/Mono/32" and the big numbers (64, 96).
    static func mono(_ size: CGFloat) -> Font {
        .system(size: size, weight: .medium, design: .monospaced)
    }

    /// SF Pro Rounded Light, as in Figma: "App/Rounded/12", "/16", "/32", "/64". (The web
    /// prototype adds a hairline stroke because Safari draws Light thinner than Figma.)
    static func rounded(_ size: CGFloat) -> Font {
        .system(size: size, weight: .light, design: .rounded)
    }

    // MARK: Layout (points on the 393 × 852 Figma frame)

    /// Side margin.
    static let margin: CGFloat = 16
    /// Space below a full-width pill button and the bottom of the screen.
    static let bottomInset: CGFloat = 16
    /// Figma y of the top of the safe area (status bar height on a 393 × 852 iPhone).
    static let safeTop: CGFloat = 59

    // MARK: Muscle groups

    /// Colour dot for a muscle group, by name. Unknown groups get a neutral grey.
    /// Night versions: the app goes monochrome at night, so one hue (the accent red) in eight lightness steps.
    static func color(forGroup name: String?) -> Color {
        switch (name ?? "").lowercased() {
        case "legs": Color(day: 0xDEC956, night: 0xE03700)
        case "back": Color(day: 0xF8BCC7, night: 0xBF2F00)
        case "chest": Color(day: 0xB57AC7, night: 0xA02800)
        case "shoulders": Color(day: 0x6D7EE7, night: 0x852100)
        case "biceps": Color(day: 0x80594A, night: 0x6B1A00)
        case "triceps": Color(day: 0x877C60, night: 0x561500)
        case "underarms", "forearms": Color(day: 0xEC8B8B, night: 0x4E1300)
        case "abs": Color(day: 0x636E5E, night: 0x451100)
        case "cardio": Color(day: 0x7DC8A3, night: 0x380D00)
        default: Color(hex: 0xA6A6A0)
        }
    }
    /// Text on a muscle-group fill: Primary by day; at night Base A on the three light reds, Accent on the dark ones.
    static func ink(onGroup name: String?) -> Color {
        switch (name ?? "").lowercased() {
        case "legs", "back", "chest": Color(day: 0x2B2D2C, night: 0x000000)
        default: Color(day: 0x2B2D2C, night: 0xE03700)
        }
    }
}

/// Day, Night or follow the phone. Stored under "appearance"; Settings changes it.
enum Appearance: String, CaseIterable, Identifiable {
    case system = "System", day = "Day", night = "Night"
    var id: String { rawValue }

    /// Night isn't designed yet (Gorm, 28 Dec: hide it for now). Until then the app is always Day
    /// and Settings has no Appearance row.
    static let nightReady = false

    /// What the app actually draws in.
    var effective: Appearance { Self.nightReady ? self : .day }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .day: .light
        case .night: .dark
        }
    }
}

extension Color {
    /// A colour that switches with the Day (light) and Night (dark) appearance.
    init(day: UInt32, night: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? night : day))
        })
    }

    /// Colour from a 0xRRGGBB value.
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

// MARK: - Figma text

/// A Figma text style. Every style in the file has line height = font size.
enum FigmaType {
    case mono(CGFloat)
    case rounded(CGFloat)

    var size: CGFloat {
        switch self {
        case .mono(let size), .rounded(let size): size
        }
    }

    var font: Font {
        switch self {
        case .mono(let size): Theme.mono(size)
        case .rounded(let size): Theme.rounded(size)
        }
    }

    /// Figma letter spacing: −2 % on the mono styles; Rounded 12 +2 % and Rounded 16 +1 %
    /// (Gorm, 21 Dec); other rounded sizes 0.
    var tracking: CGFloat {
        switch self {
        case .mono(let size): -0.02 * size
        case .rounded(let size):
            switch size {
            case 12: 0.02 * size
            case 16: 0.01 * size
            default: 0
            }
        }
    }
}

extension View {
    /// Sets a Figma text style and gives the text Figma's line box: as tall as the font size,
    /// with the glyphs centred in it. A view placed at a Figma text layer's y then lines up exactly.
    func type(_ type: FigmaType) -> some View {
        font(type.font)
            .tracking(type.tracking)
            .lineLimit(1)
            .frame(height: type.size)
    }

    /// The same style for text that may run over several lines. `type` pins the text to one line
    /// (a later lineLimit(nil) doesn't undo that), so wrapped text needs this one.
    func paragraph(_ type: FigmaType) -> some View {
        font(type.font)
            .tracking(type.tracking)
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Top-left corner at Figma (x, y), inside a top-leading ZStack.
    func at(_ x: CGFloat, _ y: CGFloat = 0) -> some View {
        padding(.leading, x).padding(.top, y)
    }

    /// Right edge at Figma x, top at y, inside a top-leading ZStack.
    func endingAt(_ x: CGFloat, _ y: CGFloat = 0) -> some View {
        frame(width: x, alignment: .trailing).padding(.top, y)
    }

    /// Right edge `inset` points in from the container's right edge, top at y.
    func trailing(_ inset: CGFloat = Theme.margin, _ y: CGFloat = 0) -> some View {
        frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, inset)
            .padding(.top, y)
    }

    /// Centred horizontally, top at y.
    func centered(_ y: CGFloat = 0) -> some View {
        frame(maxWidth: .infinity).padding(.top, y)
    }
}

// MARK: - Icons

/// Gorm's icon set, exported from the Figma library as SVG (40 × 40 artboards, 2 pt lines).
/// They are template images, so they take the foreground colour and scale cleanly.
enum AppIcon: String {
    case adjust, arrowLeft = "arrow-left", arrowRight = "arrow-right", arrowUpRight = "arrow-up-right"
    case calendar, chevronLeft = "chevron-left", chevronRight = "chevron-right"
    case close, comment, commentAdd = "comment-add", delete, download, edit, `import`, menu
    case minus, pause, plates, platesOff = "plates-off", plus, reset, search, star, starShine = "star-shine", stop, swap, target, upload, warning
    // 28 Dec export: pictures and attachments, timer countdown, profile, warm-up, chevrons up/down.
    case addAttachment = "add-attachment", addDocument = "add-document", addImage = "add-image", addPhoto = "add-photo"
    case attachment, document, image, photo, profile, warmUp = "warm-up"
    case chevronUp = "chevron-up", chevronDown = "chevron-down"
    case timer0 = "timer-0", timer3 = "timer-3", timer5 = "timer-5", timer10 = "timer-10"
}

/// An icon at a Figma size: 40, 56, 24 or 16.
struct IconView: View {
    let icon: AppIcon
    var size: CGFloat = 40

    init(_ icon: AppIcon, size: CGFloat = 40) {
        self.icon = icon
        self.size = size
    }

    var body: some View {
        Image("icon-\(icon.rawValue)")
            .resizable()
            .renderingMode(.template)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// An icon button; the icon's Figma frame is its tap area.
struct IconButton: View {
    let icon: AppIcon
    var size: CGFloat = 40
    /// Drawn size when smaller than the tap target (Gorm's step rows: 24 pt icons in 40 pt targets).
    var glyph: CGFloat? = nil
    let label: String
    var action: () -> Void

    init(_ icon: AppIcon, size: CGFloat = 40, glyph: CGFloat? = nil, label: String, action: @escaping () -> Void) {
        self.icon = icon
        self.size = size
        self.glyph = glyph
        self.label = label
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            IconView(icon, size: glyph ?? size)
                .frame(width: size, height: size)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - Building blocks

/// Full-width line: 1 pt under the screen header, 0.5 pt between rows.
struct Hairline: View {
    var color: Color = Theme.ink
    var thickness: CGFloat = 0.5

    var body: some View {
        Rectangle()
            .fill(color)
            .frame(height: thickness)
    }
}

/// Muscle-group colour dot.
struct GroupDot: View {
    let group: String?
    var size: CGFloat = 12

    var body: some View {
        Circle()
            .fill(Theme.color(forGroup: group))
            .frame(width: size, height: size)
    }
}

/// Full-width pill (28 Dec export): 361 × 48, fully rounded, Mono 16, for every main action.
/// Only Start now, Log set and Next exercise use the large 80 pt pill, with Mono 24
/// (`PillButtonStyle.large`; Gorm 28 Dec: Mono 32 was too loud).
/// Secondary actions are outlined. Bottom pills sit 16 pt above the bottom (Theme.bottomInset).
struct PillButtonStyle: ButtonStyle {
    var background: Color = Theme.ink
    var foreground: Color = Theme.paper
    var height: CGFloat = 48
    var cornerRadius: CGFloat? = nil
    /// 1 pt outline in the text colour, no fill: secondary actions (Cancel, Skip).
    var outlined = false

    static var large: PillButtonStyle { PillButtonStyle(height: 80) }
    /// Secondary action on a page: outlined in ink.
    static var secondary: PillButtonStyle { PillButtonStyle(foreground: Theme.ink, outlined: true) }
    /// Outlined 80 pt pill, next to a large one (Log extra set above Next exercise).
    static var largeSecondary: PillButtonStyle { PillButtonStyle(foreground: Theme.ink, height: 80, outlined: true) }

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius ?? height / 2)
        configuration.label
            .type(.mono(height >= 80 ? 24 : 16))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .background(outlined ? .clear : background, in: shape)
            .overlay { if outlined { shape.strokeBorder(foreground, lineWidth: 1) } }
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// Header: 40 pt icon row 5 pt under the safe area (Figma y 64), title in Mono 32,
/// and a 1 pt line at y 120.
struct ScreenHeader<Leading: View, Trailing: View>: View {
    var title: String = ""
    var lineColor: Color = Theme.ink
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                leading
                if !title.isEmpty {
                    Text(title).type(.mono(32))
                }
                Spacer(minLength: 0)
                trailing
            }
            .frame(height: 40)
            .padding(.top, 64 - Theme.safeTop)
            .padding(.bottom, 16)
            Hairline(color: lineColor, thickness: 1)
        }
    }
}

extension ScreenHeader where Leading == EmptyView {
    init(title: String, lineColor: Color = Theme.ink, @ViewBuilder trailing: () -> Trailing) {
        self.init(title: title, lineColor: lineColor, leading: { EmptyView() }, trailing: trailing)
    }
}

extension ScreenHeader where Leading == EmptyView, Trailing == MenuButton {
    init(title: String) {
        self.init(title: title) { MenuButton() }
    }
}

/// Menu icon that opens the app menu.
struct MenuButton: View {
    @Environment(\.openMenu) private var openMenu

    var body: some View {
        IconButton(.menu, label: "Menu", action: openMenu)
    }
}

/// Back arrow at the header's left edge.
struct BackButton: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        IconButton(.arrowLeft, label: "Back") { dismiss() }
    }
}

extension View {
    /// Adds the menu button to the navigation bar, for screens still using system lists.
    func menuToolbar() -> some View {
        toolbar {
            ToolbarItem(placement: .topBarTrailing) { MenuButton() }
        }
    }
}

// MARK: - Figma fit check

extension View {
    /// Lays the Figma frame over the screen at 50 % so differences show up in the Simulator.
    /// Off unless the app is launched with `-figmaOverlay YES`
    /// (Xcode: Product › Scheme › Edit Scheme › Run › Arguments).
    /// The reference images are in Assets.xcassets/FigmaReference, 393 × 852 like an iPhone 16.
    func figmaOverlay(_ name: String) -> some View {
        overlay {
            if UserDefaults.standard.bool(forKey: "figmaOverlay") {
                Image("figma-\(name)")
                    .resizable()
                    .frame(width: 393, height: 852)
                    .opacity(0.5)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
    }
}

/// Gorm (28 Dec): content that scrolls up under a divider fades out over the top 32 pt
/// instead of being cut hard at the line, and content running on under the bottom pills
/// fades out over the bottom 32 pt. Each fade only shows when there is content past that
/// edge, so a list at rest (or scrolled to its end) is fully visible.
struct ScrollFade: ViewModifier {
    var height: CGFloat = 32
    @State private var above = false
    @State private var below = false

    private struct Edges: Equatable { var above: Bool; var below: Bool }

    func body(content: Content) -> some View {
        content
            .scrollIndicators(.hidden)
            .onScrollGeometryChange(for: Edges.self) { geo in
                let top = geo.contentOffset.y + geo.contentInsets.top
                let visible = geo.containerSize.height - geo.contentInsets.top - geo.contentInsets.bottom
                return Edges(above: top > 1, below: top + visible < geo.contentSize.height - 1)
            } action: { _, edges in
                withAnimation(.easeOut(duration: 0.15)) {
                    above = edges.above
                    below = edges.below
                }
            }
            .mask {
                VStack(spacing: 0) {
                    edge(fading: above, from: .top)
                    Rectangle().fill(.black)
                    edge(fading: below, from: .bottom)
                }
            }
    }

    private func edge(fading: Bool, from start: UnitPoint) -> some View {
        ZStack {
            LinearGradient(colors: [.clear, .black], startPoint: start, endPoint: start == .top ? .bottom : .top)
            Rectangle().fill(.black).opacity(fading ? 0 : 1)
        }
        .frame(height: height)
    }
}

extension View {
    /// Soft top and bottom edges for a scroll area (see ScrollFade).
    func scrollFade() -> some View { modifier(ScrollFade()) }
}

/// Whether the software keyboard is on screen (from UIKit's keyboard notifications).
@Observable
final class KeyboardWatch {
    static let shared = KeyboardWatch()
    private(set) var visible = false
    /// How much of the screen it covers (0 when hidden).
    private(set) var height: CGFloat = 0
    private var tokens: [NSObjectProtocol] = []

    private init() {
        let center = NotificationCenter.default
        tokens.append(center.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main) { [weak self] note in
            self?.visible = true
            let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
            self?.height = frame?.height ?? 0
        })
        tokens.append(center.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { [weak self] _ in
            self?.visible = false
            self?.height = 0
        })
    }
}

/// Gorm (28 Dec): bottom pills step aside while you type; return, or scrolling the page,
/// puts the keyboard away and brings them back.
struct HiddenWhileTyping: ViewModifier {
    @State private var keyboard = KeyboardWatch.shared

    func body(content: Content) -> some View {
        Group {
            if !keyboard.visible {
                content.transition(.opacity.combined(with: .offset(y: 16)))
            }
        }
        .animation(.easeOut(duration: 0.2), value: keyboard.visible)
    }
}

extension View {
    /// Hides this (bottom pills) while the keyboard is up.
    func hiddenWhileTyping() -> some View { modifier(HiddenWhileTyping()) }
}
