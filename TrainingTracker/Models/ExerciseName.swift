import Foundation

/// An exercise name in two parts (Gorm, 30 Dec): "Overhead Triceps Extension" and, on the line
/// under it, "Dumbbell, single arm". Names without brackets and variant have no second line.
struct ExerciseName {
    let base: String
    let detail: String?

    init(_ name: String, variant: String? = nil) {
        var base = name
        var parts: [String] = []
        if name.hasSuffix(")"), let open = name.lastIndex(of: "("), open > name.startIndex {
            let inside = name[name.index(after: open)...].dropLast()
            let before = name[..<open].trimmingCharacters(in: .whitespaces)
            if !before.isEmpty, !inside.isEmpty {
                base = before
                parts.append(String(inside))
            }
        }
        if let variant, !variant.isEmpty { parts.append(parts.isEmpty ? variant : variant.lowercased()) }
        self.base = base
        detail = parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// From a title made of both: "Leg Press (Machine) · Single leg".
    init(title: String) {
        let halves = title.components(separatedBy: " · ")
        self.init(halves[0], variant: halves.count > 1 ? halves.dropFirst().joined(separator: ", ") : nil)
    }
}

extension Exercise {
    var shown: ExerciseName { ExerciseName(name) }

    /// "Last 20 Oct: 35 × 6, 6, 6": last time's working sets, the weight only where it changes.
    static func lastLine(_ sets: [SetEntry]) -> String? {
        let done = sets.filter { $0.isDone && !$0.isWarmup }
        guard let first = done.first, let date = first.workout?.date, let kind = first.exercise?.kind else { return nil }
        var parts: [String] = []
        if kind.usesReps {
            var weight: Double?
            for set in done {
                if kind.usesWeight, weight != set.weightKg {
                    weight = set.weightKg
                    parts.append("\(set.weightKg.clean) × \(set.reps)")
                } else {
                    parts.append("\(set.reps)")
                }
            }
        } else {
            parts = done.map(\.summary)
        }
        return "Last \(date.werksShort): " + parts.joined(separator: ", ") + (kind.usesReps && !kind.usesWeight ? " reps" : "")
    }
}
