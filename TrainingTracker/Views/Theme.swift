import SwiftUI

/// Colours and type from Gorm's Figma sketches (Dec 2026).
/// Type is SF Mono for headings and numbers, SF Rounded for body text.
enum Theme {
    // MARK: Colours

    /// Warm light grey page background.
    static let background = Color(hex: 0xE6E5E3)
    /// Text and primary buttons on the light background.
    static let ink = Color(hex: 0x2B2D2C)
    /// Dark surfaces: the menu and the add-exercise sheet.
    static let charcoal = Color(hex: 0x2B2D2C)
    /// Text on charcoal.
    static let paper = Color(hex: 0xE6E5E3)
    /// Floating cards: aim, edit, confirm.
    static let sage = Color(hex: 0xC0C3B0)
    /// Accent: charts, End workout, toggles.
    static let accent = Color(hex: 0xDB714F)
    /// Secondary text on the light background.
    static let secondaryInk = Color(hex: 0x2B2D2C).opacity(0.6)
    /// Hairline dividers.
    static let hairline = Color(hex: 0x2B2D2C).opacity(0.35)

    // MARK: Type

    /// SF Mono, used for screen titles, exercise names and numbers.
    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    /// SF Rounded, used for labels and body text.
    static func rounded(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    /// Screen title, e.g. "Today", and large values. 32 pt everywhere in the sketches.
    static let title = mono(32)
    /// Small label, e.g. "Your streak".
    static let label = rounded(15, weight: .light)

    // MARK: Layout (points, measured on the 393 × 852 Figma frame)

    /// Side margin.
    static let margin: CGFloat = 16
    /// Space below a full-width pill button and the bottom of the screen.
    static let bottomInset: CGFloat = 16

    // MARK: Muscle groups

    /// Colour dot for a muscle group, by name. Unknown groups get a neutral grey.
    static func color(forGroup name: String?) -> Color {
        switch (name ?? "").lowercased() {
        case "legs": Color(hex: 0xDEC956)
        case "back": Color(hex: 0xF8BCC7)
        case "chest": Color(hex: 0xB57AC7)
        case "shoulders": Color(hex: 0x6D7EE7)
        case "biceps": Color(hex: 0x80594A)
        case "triceps": Color(hex: 0x877C60)
        case "abs": Color(hex: 0x636E5E)
        case "cardio": Color(hex: 0x7DC8A3)
        default: Color(hex: 0xA6A6A0)
        }
    }
}

extension Color {
    /// Colour from a 0xRRGGBB value.
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

// MARK: - Building blocks

/// Thin full-width line.
struct Hairline: View {
    var color: Color = Theme.hairline

    var body: some View {
        Rectangle()
            .fill(color)
            .frame(height: 1)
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

/// Large rounded pill, e.g. "Start" and "Log set": 80 pt high, full width.
/// With a corner radius it becomes a rounded rectangle (the Aim card's "Add sets").
struct PillButtonStyle: ButtonStyle {
    var background: Color = Theme.ink
    var foreground: Color = Theme.paper
    var height: CGFloat = 80
    var cornerRadius: CGFloat? = nil

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.rounded(30, weight: .light))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(background, in: RoundedRectangle(cornerRadius: cornerRadius ?? height / 2))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// Title row with the menu button and a hairline under it.
struct ScreenHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        // Title cap at y 71, hairline at y 120 on the Figma frame.
        // The row is 44 pt high; a taller trailing item (the timer pill) overflows it evenly.
        VStack(spacing: 14) {
            HStack {
                Text(title)
                    .font(Theme.title)
                    .foregroundStyle(Theme.ink)
                Spacer()
                trailing
            }
            .frame(height: 44)
            Hairline(color: Theme.ink)
        }
        .padding(.top, 2)
    }
}

extension ScreenHeader where Trailing == MenuButton {
    init(title: String) {
        self.init(title: title) { MenuButton() }
    }
}

/// Three-line menu icon that opens the app menu.
struct MenuButton: View {
    @Environment(\.openMenu) private var openMenu

    var body: some View {
        Button(action: openMenu) {
            VStack(alignment: .trailing, spacing: 8.5) {
                Rectangle().frame(width: 32, height: 1.5)
                Rectangle().frame(width: 24, height: 1.5)
                Rectangle().frame(width: 32, height: 1.5)
            }
            .foregroundStyle(Theme.ink)
            .padding(.trailing, 5)
            .frame(width: 44, height: 44, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Menu")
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
