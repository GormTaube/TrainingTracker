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
        return parts.isEmpty ? "Tap the pencil to add your details" : parts.joined(separator: ", ")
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
                            Text(dataLine).type(.rounded(12))
                        }
                        Spacer(minLength: 8)
                        IconButton(editing ? .close : .edit, label: editing ? "Done" : "Edit your data") {
                            withAnimation(CardMotion.open) { editing.toggle() }
                        }
                        .offset(y: -10)
                    }
                    .padding(.top, 40)

                    if editing || sex == nil {
                    HStack(alignment: .top, spacing: 0) {
                        field("Sex", sex.map { $0 == .male ? "Male" : "Female" } ?? "Set") {
                            sexRaw = sex == .male ? "F" : "M"
                        }
                        field("Born", birthYear > 1900 ? "\(birthYear)" : "Set") {
                            if birthYear < 1900 { birthYear = 1985 }
                        } minus: {
                            birthYear = max(1930, (birthYear > 1900 ? birthYear : 1986) - 1)
                        } plus: {
                            birthYear = min(Calendar.current.component(.year, from: .now) - 14,
                                            (birthYear > 1900 ? birthYear : 1984) + 1)
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Weight").type(.rounded(12))
                            Text(bodyweight.map { $0.oneDecimal + "kg" } ?? "–").type(.mono(16))
                        }
                    }
                    .padding(.top, 24)
                    .transition(.opacity.combined(with: .offset(y: -8)))
                    Text("Weight and height come from Tracking.").type(.rounded(12)).opacity(0.6).padding(.top, 12)
                    }

                    if StrengthStandards.shared == nil {
                        Text("The comparison data is missing from this build.")
                            .type(.rounded(16)).padding(.top, 32)
                    } else if let sex {
                        VStack(alignment: .leading, spacing: 40) {
                            ForEach(StrengthStandards.Lift.allCases) { lift in
                                LiftComparison(lift: lift, best: best(lift), sex: sex, age: age, bodyweight: bodyweight)
                            }
                        }
                        .padding(.top, 32)
                        if bodyweight == nil {
                            Text("Add your weight in Tracking to compare within your weight class.")
                                .type(.rounded(12)).foregroundStyle(Theme.accent).padding(.top, 32)
                        }
                    } else {
                        Text("Set your sex and birth year above to compare.")
                            .type(.rounded(16)).padding(.top, 32)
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
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    /// Best estimated 1RM in the last year among exercises that count as the lift.
    private func best(_ lift: StrengthStandards.Lift) -> Double? {
        let since = Calendar.current.date(byAdding: .year, value: -1, to: .now) ?? .distantPast
        let values = exercises.filter { lift.matches($0.name) }
            .flatMap(\.sets)
            .filter { $0.isDone && !$0.isWarmup && ($0.variant?.isPerSide ?? false) == false
                && ($0.workout?.date ?? .distantPast) >= since }
            .map(\.estimatedOneRepMax)
        return values.max().flatMap { $0 > 0 ? $0 : nil }
    }

    private func field(_ label: String, _ value: String, tap: @escaping () -> Void,
                       minus: (() -> Void)? = nil, plus: (() -> Void)? = nil) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).type(.rounded(12))
            HStack(spacing: 4) {
                Button(action: tap) { Text(value).type(.mono(16)).contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                if let minus, let plus {
                    IconButton(.minus, size: 32, label: "Earlier") { minus() }
                    IconButton(.plus, size: 32, label: "Later") { plus() }
                }
            }
            .frame(height: 16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One lift: name, best e1RM in Mono 32, "Stronger than 62 % of tested lifters your age and
/// weight class", and a bar from the 5th to the 95th percentile with a mark for you.
private struct LiftComparison: View {
    let lift: StrengthStandards.Lift
    let best: Double?
    let sex: StrengthStandards.Sex
    let age: Int?
    let bodyweight: Double?

    @State private var shown = false

    var body: some View {
        let found = StrengthStandards.shared?.table(lift: lift, sex: sex, age: age, bodyweight: bodyweight)
        VStack(alignment: .leading, spacing: 8) {
            Text(lift.title.uppercased()).type(.mono(16))
            if let best, let found {
                let pct = StrengthStandards.percentile(of: best, in: found.table)
                let scale = StrengthScale(table: found.table, best: best)
                Text(best.oneDecimal + "kg").type(.mono(32)).padding(.top, 8)
                Text("Your calculated 1RM is stronger than \(pct) % of tested lifters \(found.scope == "all" ? "" : "of ")\(found.scope), \(scale.level(of: best).phrase).")
                    .type(.rounded(12))
                    .fixedSize(horizontal: false, vertical: true)
                StrengthScaleBar(scale: scale, best: best, shown: shown)
                    .padding(.top, 16)
            } else if best == nil {
                Text("–").type(.mono(32)).padding(.top, 8)
                Text("Log a barbell \(lift.title.lowercased()) to compare.").type(.rounded(12))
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
        var phrase: String { ["in the beginner range", "in the intermediate range", "in the advanced range"][rawValue] }
        var color: Color {
            switch self {
            case .novice: Color(day: 0xD9735A, night: 0xB85A43)
            case .intermediate: Color(day: 0xE2BC5E, night: 0xBF9A3E)
            case .pro: Color(day: 0x86A86E, night: 0x66874F)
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
}

struct StrengthScaleBar: View {
    let scale: StrengthScale
    let best: Double
    let shown: Bool

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            ZStack(alignment: .topLeading) {
                // Segments, 1 pt apart.
                ForEach(StrengthScale.Level.allCases, id: \.self) { level in
                    let x0 = w * scale.position(scale.start(of: level))
                    let x1 = level == .pro ? w : w * scale.position(scale.start(of: StrengthScale.Level(rawValue: level.rawValue + 1)!))
                    Rectangle().fill(level.color)
                        .frame(width: max(0, x1 - x0 - (level == .pro ? 0 : 1)), height: 24)
                        .offset(x: x0, y: 8)
                    // Name and where it starts.
                    VStack(alignment: level == .pro ? .trailing : .leading, spacing: 2) {
                        Text(level.title).type(.rounded(12))
                        Text(scale.start(of: level).oneDecimal + "kg")
                            .type(.rounded(12)).opacity(0.6)
                    }
                    .frame(width: 120, alignment: level == .pro ? .trailing : .leading)
                    .offset(x: level == .pro ? w - 120 : min(x0, w - 240), y: 40)
                }
                // You: a 2 pt line through the bar.
                Rectangle().fill(Theme.ink)
                    .frame(width: 2, height: 40)
                    .offset(x: (shown ? w * scale.position(best) : 0) - 1)
                    .accessibilityLabel("Your best, \(best.oneDecimal) kilograms, \(scale.level(of: best).title)")
            }
        }
        .frame(height: 76)
    }
}
