import Foundation

/// Percentile tables built from OpenPowerlifting's OpenIPF data (raw, drug-tested meets; public
/// domain), bundled as Resources/strength-openipf.json by Tools/Strength/build.py. For each
/// sex, age group and IPF weight class, the 5th to 95th percentile of each lifter's best squat,
/// bench and deadlift.
struct StrengthStandards: Decodable {
    struct Table: Decodable {
        let n: Int
        /// 19 values: the 5th, 10th, … 95th percentiles in kg.
        let p: [Double]
    }

    let source: String
    let date: String
    let ages: [String]
    let bw: [String: [Double]]
    let tables: [String: Table]

    enum Lift: String, CaseIterable, Identifiable {
        case squat, bench, deadlift
        var id: String { rawValue }
        var title: String {
            switch self {
            case .squat: "Squat"
            case .bench: "Bench press"
            case .deadlift: "Deadlift"
            }
        }

        /// Whether a library exercise counts as this lift (barbell, competition style).
        func matches(_ name: String) -> Bool {
            let n = name.lowercased()
            switch self {
            case .squat:
                return n.contains("squat") && !n.contains("front") && !n.contains("split")
                    && !n.contains("goblet") && !n.contains("hack") && !n.contains("dumbbell")
                    && !n.contains("machine") && !n.contains("smith")
            case .bench:
                return n.contains("bench press") && !n.contains("incline") && !n.contains("decline")
                    && !n.contains("dumbbell") && !n.contains("close") && !n.contains("machine")
            case .deadlift:
                return n.contains("deadlift") && !n.contains("romanian") && !n.contains("stiff")
                    && !n.contains("dumbbell") && !n.contains("trap") && !n.contains("deficit")
            }
        }
    }

    enum Sex: String, CaseIterable { case male = "M", female = "F" }

    static let shared: StrengthStandards? = {
        guard let url = Bundle.main.url(forResource: "strength-openipf", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(StrengthStandards.self, from: data)
    }()

    func ageGroup(_ age: Int) -> String {
        switch age {
        case ..<24: "U24"
        case 24..<35: "24-34"
        case 35..<40: "35-39"
        case 40..<50: "40-49"
        case 50..<60: "50-59"
        default: "60+"
        }
    }

    /// The IPF weight class for a bodyweight ("93", or "120+").
    func weightClass(_ kg: Double, sex: Sex) -> String {
        let limits = bw[sex.rawValue] ?? []
        for limit in limits where kg <= limit { return limit.formatted(.number.precision(.fractionLength(0))) }
        return (limits.last ?? 0).formatted(.number.precision(.fractionLength(0))) + "+"
    }

    /// The narrowest table there is: age group and weight class, then weight class only,
    /// then age only, then everyone of that sex.
    func table(lift: Lift, sex: Sex, age: Int?, bodyweight: Double?) -> (table: Table, scope: String)? {
        let s = sex.rawValue
        let a = age.map(ageGroup)
        let w = bodyweight.map { weightClass($0, sex: sex) }
        var tries: [(String, String)] = []
        if let a, let w { tries.append(("\(s)|\(a)|\(w)|\(lift.rawValue)", "your age and weight class")) }
        if let w { tries.append(("\(s)|all|\(w)|\(lift.rawValue)", "your weight class")) }
        if let a { tries.append(("\(s)|\(a)|all|\(lift.rawValue)", "your age")) }
        tries.append(("\(s)|all|all|\(lift.rawValue)", "all"))
        for (key, scope) in tries { if let t = tables[key] { return (t, scope) } }
        return nil
    }

    /// Share of lifters (0–100) whose best is under `kg`, read off the table in 5 % steps and
    /// straight lines between them.
    static func percentile(of kg: Double, in table: Table) -> Int {
        let p = table.p
        guard let first = p.first, let last = p.last else { return 0 }
        if kg < first { return Int((5 * kg / max(first, 1)).rounded(.down)) }
        if kg >= last { return kg > last ? 99 : 95 }
        for i in 1..<p.count where kg < p[i] {
            let lo = p[i - 1], hi = p[i]
            let t = hi > lo ? (kg - lo) / (hi - lo) : 0
            return Int((Double(5 * i) + 5 * t).rounded())
        }
        return 95
    }
}

/// Age, sex and bodyweight for the comparison (Tracking > Strength).
enum LifterProfile {
    static let sexKey = "profile.sex"
    static let birthYearKey = "profile.birthYear"

    static var sex: StrengthStandards.Sex? {
        UserDefaults.standard.string(forKey: sexKey).flatMap(StrengthStandards.Sex.init(rawValue:))
    }

    static var age: Int? {
        let year = UserDefaults.standard.integer(forKey: birthYearKey)
        guard year > 1900 else { return nil }
        return Calendar.current.component(.year, from: .now) - year
    }
}
