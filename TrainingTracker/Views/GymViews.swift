import SwiftUI

// MARK: - Plate card

/// Bottom sage card from "Plates" in the logger: the bar drawn with one side's plates (height by
/// size), "20kg bar + 25 + 15 each side", and when the plates can't make the weight exactly,
/// the closest load under it with "Use 97.5kg". Done closes it.
struct PlateCard: View {
    let target: Double
    /// The weight to use (closest load), or nil to keep the stepper as it is.
    var onClose: (Double?) -> Void

    @State private var shown = false
    @State private var closing = false

    var body: some View {
        let load = PlateLoad.make(target: target)
        let exact = abs(load.total - target) < 0.001
        let underBar = target < load.bar
        ZStack(alignment: .bottom) {
            Theme.background.opacity(shown ? 0.7 : 0)
                .ignoresSafeArea()
                .onTapGesture { close(nil) }

            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        Text("PLATES").type(.mono(16))
                        Spacer(minLength: 8)
                        Text(target.oneDecimal + "kg").type(.mono(16))
                    }
                    .padding(.top, 32)
                    .buildIn(0, shown: shown)

                    BarDrawing(plates: load.perSide)
                        .frame(height: 120)
                        .padding(.top, 32)
                        .buildIn(1, shown: shown)

                    Group {
                        if underBar {
                            Text("Under the \(load.bar.clean)kg bar. Change the bar in Settings > Gym.")
                        } else if load.perSide.isEmpty {
                            Text("Just the \(load.bar.clean)kg bar.")
                        } else {
                            Text("\(load.bar.clean)kg bar + " + load.perSide.map(\.clean).joined(separator: " + ") + " each side")
                        }
                    }
                    .type(.rounded(16))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 24)
                    .buildIn(2, shown: shown)

                    if !exact && !underBar {
                        VStack(alignment: .leading, spacing: 16) {
                            Text("Your plates can't make \(target.oneDecimal)kg. Closest under it is \(load.total.oneDecimal)kg.")
                                .type(.rounded(12))
                                .foregroundStyle(Theme.accent)
                                .fixedSize(horizontal: false, vertical: true)
                            Button("Use \(load.total.oneDecimal)kg") { close(load.total) }
                                .buttonStyle(PillButtonStyle(height: 64, cornerRadius: 16))
                        }
                        .padding(.top, 16)
                        .buildIn(3, shown: shown)
                    }
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(Theme.ink)
                .background(Theme.sage, in: RoundedRectangle(cornerRadius: 40))
                .cardOutline(cornerRadius: 40)
                .cardShadow(shown)
                .rise(shown, distance: 72)

                Button("Done") { close(nil) }
                    .buttonStyle(PillButtonStyle(background: Theme.sage, foreground: Theme.ink))
                    .rise(shown, distance: 40)
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, Theme.bottomInset)
        }
        .ignoresSafeArea(edges: .bottom)
        .allowsHitTesting(!closing)
        .onAppear { withAnimation(CardMotion.open) { shown = true } }
    }

    private func close(_ value: Double?) {
        guard !closing else { return }
        closing = true
        withAnimation(.timingCurve(0.45, 0, 0.25, 1, duration: 0.3)) { shown = false } completion: {
            onClose(value)
        }
    }
}

/// One side of a loaded bar: the sleeve as a line, plates as rounded bars from the collar out,
/// height by weight (25 kg full height), each labelled under it.
private struct BarDrawing: View {
    let plates: [Double]

    var body: some View {
        GeometryReader { proxy in
            let h = proxy.size.height - 20
            HStack(alignment: .center, spacing: 3) {
                Rectangle().fill(Theme.ink).frame(width: 40, height: 6)
                Rectangle().fill(Theme.ink).frame(width: 6, height: 24)
                ForEach(Array(plates.enumerated()), id: \.offset) { _, plate in
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Theme.ink)
                            .frame(width: plate >= 5 ? 14 : 9, height: max(24, h * plateScale(plate)))
                        Text(plate.clean).type(.rounded(12)).fixedSize()
                    }
                    .frame(width: 22)
                }
                Rectangle().fill(Theme.ink).frame(height: 6).frame(maxWidth: .infinity)
            }
            .frame(maxHeight: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(plates.isEmpty ? "Empty bar" : "Each side: " + plates.map { "\($0.clean) kilos" }.joined(separator: ", "))
    }

    private func plateScale(_ kg: Double) -> CGFloat {
        switch kg {
        case 20...: 1
        case 15..<20: 0.85
        case 10..<15: 0.7
        case 5..<10: 0.5
        default: 0.32
        }
    }
}

// MARK: - Settings > Gym

/// Settings section: barbell weight, plates, and the weight steps new exercises start with.
/// Tap a row to step through its values (like Appearance).
struct GymSection: View {
    @AppStorage(GymSettings.barKey) private var bar = 20.0
    @AppStorage(GymSettings.barbellStepKey) private var barbellStep = 2.5
    @AppStorage(GymSettings.dumbbellStepKey) private var dumbbellStep = 2.0
    @AppStorage(GymSettings.machineStepKey) private var machineStep = 5.0
    /// Read so the Plates row updates when coming back from the plate list.
    @AppStorage(GymSettings.platesKey) private var platesText = ""
    @AppStorage(GymSettings.collarKey) private var collar = 0.0

    var body: some View {
        SettingsSection("Gym", top: 32) {
            VStack(alignment: .leading, spacing: 28) {
                SettingsRow("Barbell", value: bar.clean + "kg", note: "Used by the plate calculator and warm-ups") {
                    bar = cycle(bar, [20, 15, 10])
                }
                NavigationLink {
                    PlatesView()
                } label: {
                    SettingsRowLabel("Plates", value: (platesText.isEmpty ? GymSettings.defaultPlates : GymSettings.plates)
                        .map(\.clean).joined(separator: ", "))
                }
                .buttonStyle(.plain)
                SettingsRow("Collars", value: collar < 0 ? "None" : collar == 0 ? "Clips" : collar.clean + "kg each",
                             note: "Clips weigh nothing; competition collars count") {
                    collar = cycle(collar, [0, 2.5, -1])
                }
                SettingsRow("Barbell step", value: barbellStep.clean + "kg") {
                    barbellStep = cycle(barbellStep, [1, 1.25, 2, 2.5, 5])
                }
                SettingsRow("Dumbbell step", value: dumbbellStep.clean + "kg") {
                    dumbbellStep = cycle(dumbbellStep, [1, 1.5, 2, 2.5, 5])
                }
                SettingsRow("Machine and cable step", value: machineStep.clean + "kg",
                            note: "Exercises follow these steps unless you set one on the exercise") {
                    machineStep = cycle(machineStep, [1, 2.5, 5, 10])
                }
            }
        }
    }

    private func cycle(_ value: Double, _ options: [Double]) -> Double {
        let index = options.firstIndex(of: value) ?? -1
        return options[(index + 1) % options.count]
    }
}

/// Settings > Gym > Plates: every plate size, tap to say whether the gym has it.
struct PlatesView: View {
    @State private var have = Set(GymSettings.plates)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(leading: { BackButton() }, trailing: { EmptyView() })
            Text("Plates").type(.mono(32)).padding(.top, 23)
            Text("Tap the plates your gym has. The calculator loads the heaviest first.")
                .type(.rounded(12))
                .padding(.top, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(GymSettings.allPlates, id: \.self) { plate in
                        Button {
                            if have.contains(plate) { have.remove(plate) } else { have.insert(plate) }
                            GymSettings.plates = Array(have)
                        } label: {
                            HStack(spacing: 0) {
                                Text(plate.clean + "kg").type(.mono(16))
                                Spacer(minLength: 8)
                                Circle()
                                    .fill(have.contains(plate) ? Theme.ink : .clear)
                                    .overlay(Circle().strokeBorder(Theme.ink, lineWidth: 1))
                                    .frame(width: 20, height: 20)
                            }
                            .frame(height: 48)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(have.contains(plate) ? .isSelected : [])
                        Hairline()
                    }
                }
                .padding(.top, 24)
            }
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}
