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

    private var bodyweight: Double? {
        measurements.first { $0.kind.caseInsensitiveCompare("Weight") == .orderedSame }?.value
    }

    private var sex: StrengthStandards.Sex? { StrengthStandards.Sex(rawValue: sexRaw) }
    private var age: Int? { birthYear > 1900 ? Calendar.current.component(.year, from: .now) - birthYear : nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(leading: { BackButton() }, trailing: { EmptyView() })
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Strength").type(.mono(32)).padding(.top, 23)
                    Text("Your best lifts against tested powerlifters (OpenPowerlifting)")
                        .type(.rounded(12))
                        .padding(.top, 12)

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
                    .padding(.top, 32)
                    Hairline().padding(.top, 32)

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
            HStack(spacing: 0) {
                Text(lift.title).type(.rounded(12))
                Spacer(minLength: 8)
                if let found { Text("\(found.table.n.formatted(.number.locale(.werks))) lifters").type(.rounded(12)) }
            }
            if let best, let found {
                let pct = StrengthStandards.percentile(of: best, in: found.table)
                Text(best.oneDecimal + "kg").type(.mono(32))
                Text("Stronger than \(pct) % of tested lifters \(found.scope == "all" ? "" : "of ")\(found.scope)")
                    .type(.rounded(12))
                GeometryReader { proxy in
                    let w = proxy.size.width
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.sage).frame(height: 8)
                        Capsule().fill(Theme.ink).frame(width: shown ? w * CGFloat(pct) / 100 : 0, height: 8)
                        Circle().fill(Theme.accent).frame(width: 16, height: 16)
                            .offset(x: (shown ? w * CGFloat(pct) / 100 : 0) - 8)
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(height: 16)
                .padding(.top, 8)
                HStack {
                    Text("Median " + found.table.p[9].oneDecimal + "kg").type(.rounded(12))
                    Spacer()
                    Text("Top 5 % " + found.table.p[18].oneDecimal + "kg").type(.rounded(12))
                }
                .opacity(0.6)
            } else if best == nil {
                Text("–").type(.mono(32))
                Text("Log a barbell \(lift.title.lowercased()) to compare.").type(.rounded(12))
            }
        }
        .onAppear { withAnimation(CardMotion.open.delay(0.15)) { shown = true } }
    }
}
