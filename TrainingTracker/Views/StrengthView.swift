import SwiftUI
import SwiftData

/// Tracking > Strength: squat, bench and deadlift (best estimated 1RM in the last 12 months)
/// against tested lifters of the same sex, age group and weight class (OpenIPF). The top block
/// holds what the comparison needs: sex and birth year (tap to change) and the latest weight
/// from Tracking.
struct StrengthView: View {
    @Query(sort: \BodyMeasurement.date, order: .reverse) private var measurements: [BodyMeasurement]
    @Query private var exercises: [Exercise]
    @AppStorage(LifterProfile.sexKey) private var sexRaw = ""
    @AppStorage(LifterProfile.birthYearKey) private var birthYear = 0
    @State private var editing = false
    /// The year being typed; Born is edited in place (Gorm, 29 Dec).
    @State private var bornText = ""
    @State private var typingBorn = false
    @FocusState private var bornFocused: Bool

    private var bodyweight: Double? {
        measurements.first { $0.kind.caseInsensitiveCompare("Weight") == .orderedSame }?.value
    }

    private var height: Double? {
        measurements.first { $0.kind.caseInsensitiveCompare("Height") == .orderedSame }?.value
    }

    /// "Male, born 1986, 166cm at 78.3kg" (Gorm's sketch, 27 Dec).
    private var dataLine: String {
        var parts: [String] = []
        if let sex { parts.append(sex == .male ? "Male" : "Female") }
        if birthYear > 1900 { parts.append((parts.isEmpty ? "Born " : "born ") + "\(birthYear)") }
        var body = ""
        if let height { body = height.clean + "cm" }
        if let bodyweight { body += (body.isEmpty ? "" : " at ") + bodyweight.oneDecimal + "kg" }
        if !body.isEmpty { parts.append(body) }
        return sex == nil || parts.isEmpty ? "Tap to add your data to start comparing." : parts.joined(separator: ", ")
    }

    private var sex: StrengthStandards.Sex? { StrengthStandards.Sex(rawValue: sexRaw) }
    private var age: Int? { birthYear > 1900 ? Calendar.current.component(.year, from: .now) - birthYear : nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(leading: { BackButton() }, trailing: { EmptyView() })
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Strength").type(.mono(32)).padding(.top, 23)
                    Text("Your best lifts compared to other lifters.")
                        .type(.rounded(12))
                        .padding(.top, 12)

                    // Your data: one line, the pencil opens the fields (Gorm's sketch).
                    HStack(alignment: .top, spacing: 0) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Your data").type(.mono(16))
                            if !editing {
                                Text(dataLine).type(.rounded(12)).transition(.opacity)
                            }
                        }
                        Spacer(minLength: 8)
                        // 24 pt glyph in a 40 pt target, like the other header-row icons.
                        // Gorm (28 Dec): the pen turns into the X: the pen spins a quarter turn
                        // and shrinks away while the X spins in from the opposite side.
                        Button {
                            endBorn()
                            withAnimation(CardMotion.open) { editing.toggle() }
                        } label: {
                            ZStack {
                                IconView(.edit, size: 24)
                                    .rotationEffect(.degrees(editing ? 90 : 0))
                                    .scaleEffect(editing ? 0.4 : 1)
                                    .opacity(editing ? 0 : 1)
                                IconView(.close, size: 24)
                                    .rotationEffect(.degrees(editing ? 0 : -90))
                                    .scaleEffect(editing ? 1 : 0.4)
                                    .opacity(editing ? 1 : 0)
                            }
                            .frame(width: 40, height: 40)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(editing ? "Done" : "Edit your data")
                        .offset(x: 8, y: -12)
                    }
                    .padding(.top, 40)

                    if editing {
                        dataPanel
                            .padding(.top, 28)
                            .transition(.opacity.combined(with: .offset(y: -8)))
                    }

                    if StrengthStandards.shared == nil {
                        Text("The comparison data is missing from this build.")
                            .type(.rounded(16)).padding(.top, 32)
                    } else {
                        VStack(alignment: .leading, spacing: 40) {
                            ForEach(StrengthStandards.Lift.allCases) { lift in
                                LiftComparison(lift: lift, best: best(lift)?.kg, liftedOn: best(lift)?.liftedOn, sex: sex, age: age, bodyweight: bodyweight)
                            }
                        }
                        .padding(.top, editing ? 49 : 32)
                        // Your data has the page while it's open.
                        .opacity(editing ? 0.3 : 1)
                        .allowsHitTesting(!editing)
                        if sex != nil && bodyweight == nil {
                            Text("Add your weight in Tracking to compare within your weight class.")
                                .type(.rounded(12)).foregroundStyle(Theme.accent).padding(.top, 32)
                        }
                    }

                    if let s = StrengthStandards.shared {
                        Text("Data: OpenPowerlifting, OpenIPF raw results to \(s.date), public domain. Best estimated 1RM from your sets in the last 12 months.")
                            .type(.rounded(12))
                            .opacity(0.6)
                            .padding(.top, 40)
                    }
                }
                .padding(.bottom, 60)
            }
            .scrollFade()
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    /// "Edit Your Data" (29 Dec): two columns at x 32 and x 223, Rounded 16 labels, Mono 32 values.
    /// Tap Sex to switch it. Tap Born to type the year; the rest dims while you do.
    private var dataPanel: some View {
        let dim = typingBorn ? 0.3 : 1.0
        return VStack(alignment: .leading, spacing: 23) {
            HStack(alignment: .top, spacing: 0) {
                Button {
                    if typingBorn { endBorn() } else { sexRaw = sex == .male ? "F" : "M" }
                } label: {
                    dataField("Sex", sex.map { $0 == .male ? "Male" : "Female" } ?? "Add")
                }
                .buttonStyle(.plain)
                .opacity(dim)
                if typingBorn {
                    VStack(alignment: .leading, spacing: 13) {
                        Text("Born").type(.rounded(16))
                        TextField("", text: $bornText)
                            .font(Theme.mono(32)).tracking(-0.64)
                            .keyboardType(.numberPad)
                            .tint(Theme.accent)
                            .focused($bornFocused)
                            .frame(height: 32)
                            .accessibilityLabel("Year you were born")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Button(action: startBorn) {
                        dataField("Born", birthYear > 1900 ? "\(birthYear)" : "Add")
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack(alignment: .top, spacing: 0) {
                dataField("Height", height.map { $0.clean + "cm" } ?? "No data")
                dataField("Weight", bodyweight.map { $0.oneDecimal + "kg" } ?? "No data")
            }
            .opacity(dim)
            Text("Height and weight come from Tracking.")
                .paragraph(.rounded(12))
                .frame(width: 176, alignment: .leading)
                .opacity(dim)
        }
        .padding(.leading, 16)
        .contentShape(Rectangle())
        .onTapGesture(perform: endBorn)
        .onChange(of: bornText) { old, new in
            // Four digits that make a year are done; there is no return key on the number pad.
            if typingBorn, new.count == 4, old.count < 4, validYear(new) != nil { endBorn() }
        }
        .onChange(of: bornFocused) { _, focused in
            if !focused { endBorn() }
        }
    }

    private func startBorn() {
        bornText = birthYear > 1900 ? "\(birthYear)" : ""
        withAnimation(.easeOut(duration: 0.2)) { typingBorn = true }
        DispatchQueue.main.async { bornFocused = true }
    }

    /// Keeps the typed year if it makes sense, else the one from before.
    private func endBorn() {
        guard typingBorn else { return }
        if let year = validYear(bornText) { birthYear = year }
        withAnimation(.easeOut(duration: 0.2)) { typingBorn = false }
        bornFocused = false
    }

    private func validYear(_ text: String) -> Int? {
        guard let year = Int(text) else { return nil }
        return (1920...(Calendar.current.component(.year, from: .now) - 10)).contains(year) ? year : nil
    }

    /// Rounded 16 label over a Mono 32 value, half the page wide.
    private func dataField(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(label).type(.rounded(16))
            Text(value).type(.mono(32)).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    /// Best estimated 1RM in the last year among exercises that count as the lift.
    /// Best estimated 1RM in the last year among exercises that count as the lift. liftedOn is
    /// the day when it was a real single (1 rep), nil when calculated from a set of more reps.
    private func best(_ lift: StrengthStandards.Lift) -> (kg: Double, liftedOn: Date?)? {
        let since = Calendar.current.date(byAdding: .year, value: -1, to: .now) ?? .distantPast
        let top = exercises.filter { lift.matches($0.name) }
            .flatMap(\.sets)
            .filter { $0.isDone && !$0.isWarmup && ($0.variant?.isPerSide ?? false) == false
                && ($0.workout?.date ?? .distantPast) >= since && $0.estimatedOneRepMax > 0 }
            .max { $0.estimatedOneRepMax < $1.estimatedOneRepMax }
        guard let top else { return nil }
        // A calculated 1RM shows one decimal (53.8, not 53.83); a real single keeps its weight.
        let kg = top.reps == 1 ? top.estimatedOneRepMax : (top.estimatedOneRepMax * 10).rounded() / 10
        return (kg, top.reps == 1 ? top.workout?.date : nil)
    }

}

/// One lift: name, best e1RM in Mono 32, "Stronger than 62 % of tested lifters your age and
/// weight class", and a bar from the 5th to the 95th percentile with a mark for you.
private struct LiftComparison: View {
    let lift: StrengthStandards.Lift
    let best: Double?
    let liftedOn: Date?
    /// nil until your data is set: the neutral bar (sketch "6-strength 1").
    let sex: StrengthStandards.Sex?
    let age: Int?
    let bodyweight: Double?

    @State private var shown = false

    var body: some View {
        let found = sex.flatMap { StrengthStandards.shared?.table(lift: lift, sex: $0, age: age, bodyweight: bodyweight) }
        VStack(alignment: .leading, spacing: 8) {
            Text(lift.title.uppercased()).type(.mono(16))
            // Value, then "Calculated", the day of a real single, or "No data".
            HStack(alignment: .bottom, spacing: 8) {
                Text(best.map { $0.oneDecimal + "kg" } ?? "– kg").type(.mono(32))
                Spacer(minLength: 8)
                Text(best == nil ? "No data" : liftedOn.map { $0.werksShort } ?? "Calculated")
                    .type(.rounded(12))
                    .foregroundStyle(Theme.secondaryInk)
                    .multilineTextAlignment(.trailing)
                    .padding(.bottom, 4)
            }
            .padding(.top, 16)
            if let found {
                let scale = StrengthScale(table: found.table, best: best ?? 0)
                StrengthScaleBar(scale: scale, best: best, shown: shown)
                    .padding(.top, 13)
                Group {
                    if let best {
                        Text(StrengthScale.sentence(pct: StrengthStandards.percentile(of: best, in: found.table),
                                                    scope: found.scope, best: best, scale: scale))
                    } else {
                        Text("Log a \(lift.title.lowercased()) set to start comparing.")
                    }
                }
                .paragraph(.rounded(12))
                .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 13)
            } else {
                NeutralScaleBar().padding(.top, 13)
            }
        }
        .onAppear { withAnimation(CardMotion.open.delay(0.15)) { shown = true } }
    }
}


/// Gorm (27 Dec, sketch): a kg scale in three segments, Beginner, Intermediate and Advanced, with a
/// line where your best lift is. The segments come from the tested lifters' percentiles:
/// Intermediate from the 25th, Advanced from the 85th. The scale runs from a little under the
/// weakest 5 % to a little over the top 5 % (or your lift, if higher).
struct StrengthScale {
    enum Level: Int, CaseIterable {
        case novice, intermediate, pro
        var title: String { ["Beginner", "Intermediate", "Advanced"][rawValue] }
                var color: Color {
            switch self {
            case .novice: Theme.negative
            case .intermediate: Theme.amber
            case .pro: Theme.positive
            }
        }
    }

    let low: Double
    let high: Double
    /// Where Intermediate and Pro start, in kg.
    let intermediate: Double
    let pro: Double

    init(table: StrengthStandards.Table, best: Double) {
        let p = table.p
        intermediate = p[4]
        pro = p[16]
        low = (p[0] * 0.6 / 10).rounded(.down) * 10
        high = (max(p[18] * 1.05, best * 1.05) / 10).rounded(.up) * 10
    }

    func level(of kg: Double) -> Level { kg >= pro ? .pro : kg >= intermediate ? .intermediate : .novice }

    /// 0…1 along the bar.
    func position(_ kg: Double) -> CGFloat { CGFloat(min(1, max(0, (kg - low) / max(high - low, 1)))) }

    func start(of level: Level) -> Double { [low, intermediate, pro][level.rawValue] }

    /// Final Strength text (28 Dec, Gorm left the wording to Claude). One template: who you beat,
    /// then, below Advanced, how far the next level is (the bar already shows the level).
    /// "Stronger than 62% of tested lifters your age and weight class. 12.5kg more reaches Advanced."
    static func sentence(pct: Int, scope: String, best: Double, scale: StrengthScale) -> String {
        let who = scope == "all" ? "all tested lifters" : "tested lifters \(scope)"
        var text = "Stronger than \(pct)% of \(who)."
        let level = scale.level(of: best)
        if level != .pro, let next = Level(rawValue: level.rawValue + 1) {
            let gap = (scale.start(of: next) - best) / 2.5
            let kg = max(2.5, gap.rounded(.up) * 2.5)
            text += " \(kg.oneDecimal)kg more reaches \(next.title)."
        }
        return text
    }
}

struct StrengthScaleBar: View {
    let scale: StrengthScale
    /// nil: no lift logged yet, so no line (sketch "6-strength 2").
    let best: Double?
    let shown: Bool

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            ZStack(alignment: .topLeading) {
                // Segments 1 pt apart (Gorm's sketch: bar 24 pt, your line starts 9 pt above it).
                ForEach(StrengthScale.Level.allCases, id: \.self) { level in
                    let x0 = level == .novice ? 0 : w * scale.position(scale.start(of: level))
                    let x1 = level == .pro ? w : w * scale.position(scale.start(of: StrengthScale.Level(rawValue: level.rawValue + 1)!))
                    Rectangle().fill(level.color)
                        .frame(width: max(0, x1 - x0 - (level == .pro ? 0 : 1)), height: 24)
                        .offset(x: x0, y: 9)
                    // Name, and the kg it starts at (not for Beginner, which starts at nothing).
                    VStack(alignment: level == .pro ? .trailing : .leading, spacing: 4) {
                        Text(level.title).type(.rounded(12))
                        if level != .novice {
                            Text(scale.start(of: level).clean + "kg").type(.rounded(12)).foregroundStyle(Theme.dimmedInk)
                        }
                    }
                    .frame(width: 100, alignment: level == .pro ? .trailing : .leading)
                    .offset(x: level == .pro ? w - 100 : level == .novice ? 0 : min(x0, w - 200), y: 41)
                }
                if let best {
                    Rectangle().fill(Theme.ink)
                        .frame(width: 2, height: 33)
                        .offset(x: (shown ? w * scale.position(best) : 0) - 1)
                        .accessibilityLabel("Your best, \(best.oneDecimal) kilograms, \(scale.level(of: best).title)")
                }
            }
        }
        .frame(height: 73)
    }
}

/// Sketch "6-strength 1": before your data is set, each lift shows the three levels in equal
/// thirds at 30 %, names only (no kg, no line, no sentence).
struct NeutralScaleBar: View {
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 1) {
                ForEach(StrengthScale.Level.allCases, id: \.self) { level in
                    Rectangle().fill(level.color.opacity(Theme.dimmedOpacity * 1.5))
                }
            }
            .frame(height: 24)
            HStack(spacing: 0) {
                Text("Beginner").frame(maxWidth: .infinity, alignment: .leading)
                Text("Intermediate").frame(maxWidth: .infinity, alignment: .center)
                Text("Advanced").frame(maxWidth: .infinity, alignment: .trailing)
            }
            .type(.rounded(12))
            .padding(.top, 8)
        }
        .padding(.top, 9)
        .accessibilityHidden(true)
    }
}
