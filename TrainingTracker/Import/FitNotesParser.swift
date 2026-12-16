import Foundation

// Plain-Foundation parsing of FitNotes 2 CSV exports. No SwiftData here, so this
// file can be checked on its own (see Tools/ImportCheck).

/// One row of the FitNotes 2 workout export.
struct FNSetRow: Hashable {
    var day: String          // "yyyy-MM-dd"
    var exercise: String
    var category: String
    var weightKg: Double
    var reps: Int
    var distance: Double
    var distanceUnit: String
    var seconds: Int
    var notes: String
    var kind: String         // "wr" weight+reps, "r" reps, "wt" weight+time, ...
}

/// One row of the FitNotes 2 body tracker export.
struct FNBodyRow: Hashable {
    var date: Date
    var measurement: String  // "Weight", "Height", "Body Mass Index"
    var value: Double
    var unit: String
    var notes: String
}

enum FitNotesImportError: LocalizedError, Equatable {
    case empty
    case missingColumns([String])

    var errorDescription: String? {
        switch self {
        case .empty:
            return "The file is empty."
        case .missingColumns(let columns):
            return "This doesn't look like a FitNotes 2 export. Missing columns: \(columns.joined(separator: ", "))."
        }
    }
}

enum CSV {
    /// RFC 4180-style parser: quoted fields, doubled quotes, commas and newlines inside quotes.
    static func parse(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = String.UnicodeScalarView()
        var inQuotes = false
        let scalars = Array(text.unicodeScalars)
        var i = scalars.first == "\u{FEFF}" ? 1 : 0

        while i < scalars.count {
            let c = scalars[i]
            if inQuotes {
                if c == "\"" {
                    if i + 1 < scalars.count && scalars[i + 1] == "\"" {
                        field.append("\"")
                        i += 1
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.append(c)
                }
            } else {
                switch c {
                case "\"":
                    inQuotes = true
                case ",":
                    row.append(String(field))
                    field = String.UnicodeScalarView()
                case "\n":
                    row.append(String(field))
                    rows.append(row)
                    row = []
                    field = String.UnicodeScalarView()
                case "\r":
                    break
                default:
                    field.append(c)
                }
            }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(String(field))
            rows.append(row)
        }
        return rows
    }
}

enum FitNotesParser {
    static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static let dateTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    /// Accepts "73,4" and "73.4".
    static func number(_ text: String) -> Double? {
        let t = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        return t.isEmpty ? nil : Double(t)
    }

    /// "01:00" → 60, "1:02:03" → 3723.
    static func seconds(_ text: String) -> Int {
        let parts = text.split(separator: ":").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        return parts.reduce(0) { $0 * 60 + $1 }
    }

    private static func columns(_ header: [String], required: [String]) throws -> [String: Int] {
        var index: [String: Int] = [:]
        for (i, name) in header.enumerated() {
            let key = name.trimmingCharacters(in: .whitespaces)
            if index[key] == nil { index[key] = i }
        }
        let missing = required.filter { index[$0] == nil }
        if !missing.isEmpty { throw FitNotesImportError.missingColumns(missing) }
        return index
    }

    static func parseSets(_ text: String) throws -> [FNSetRow] {
        let rows = CSV.parse(text)
        guard let header = rows.first else { throw FitNotesImportError.empty }
        let index = try columns(header, required: ["Date", "Exercise", "Category", "Weight (kg)", "Reps"])

        func col(_ row: [String], _ name: String) -> String {
            guard let i = index[name], i < row.count else { return "" }
            return row[i].trimmingCharacters(in: .whitespaces)
        }

        return rows.dropFirst().compactMap { row in
            let day = col(row, "Date")
            let exercise = col(row, "Exercise")
            guard !day.isEmpty, !exercise.isEmpty else { return nil }
            return FNSetRow(
                day: day,
                exercise: exercise,
                category: col(row, "Category"),
                weightKg: number(col(row, "Weight (kg)")) ?? 0,
                reps: Int(number(col(row, "Reps")) ?? 0),
                distance: number(col(row, "Distance")) ?? 0,
                distanceUnit: col(row, "Distance Unit"),
                seconds: seconds(col(row, "Time")),
                notes: col(row, "Notes"),
                kind: col(row, "Kind")
            )
        }
    }

    static func parseBody(_ text: String) throws -> [FNBodyRow] {
        let rows = CSV.parse(text)
        guard let header = rows.first else { throw FitNotesImportError.empty }
        let index = try columns(header, required: ["Date", "Measurement", "Value"])

        func col(_ row: [String], _ name: String) -> String {
            guard let i = index[name], i < row.count else { return "" }
            return row[i].trimmingCharacters(in: .whitespaces)
        }

        return rows.dropFirst().compactMap { row in
            let dateText = col(row, "Date")
            guard let date = dateTimeFormatter.date(from: dateText) ?? dayFormatter.date(from: dateText),
                  let value = number(col(row, "Value")) else { return nil }
            return FNBodyRow(date: date,
                             measurement: col(row, "Measurement"),
                             value: value,
                             unit: col(row, "Unit"),
                             notes: col(row, "Notes"))
        }
    }
}

// MARK: - Single-arm / single-leg merge suggestions

/// Suggests turning "Cable Single Arm Row" into the variant "Single arm" of "Cable Row".
struct MergeSuggestion: Identifiable, Hashable {
    var id: String { source }
    let source: String        // FitNotes exercise name
    let target: String        // exercise it becomes a variant of
    let targetExists: Bool    // target is already an exercise in the export
    let variantName: String   // "Single arm" / "Single leg"
    var accepted = true
}

enum VariantMerger {
    // "single arm", "single-leg", "one-arm", "one arm", "single" (and the typo "sigle")
    private static let marker = try! NSRegularExpression(
        pattern: #"\b(?:single|sigle|one)(?:[\s-]+(arm|leg|hand))?\b"#,
        options: [.caseInsensitive])

    /// - Parameters:
    ///   - names: distinct exercise names
    ///   - categories: exercise name → category name
    static func suggestions(names: [String], categories: [String: String]) -> [MergeSuggestion] {
        let plain = names.filter { !hasMarker($0) }
        var byKey: [String: String] = [:]
        for name in plain where byKey[key(name)] == nil { byKey[key(name)] = name }

        return names.sorted().compactMap { name in
            let range = NSRange(name.startIndex..., in: name)
            guard let match = marker.firstMatch(in: name, range: range),
                  let whole = Range(match.range, in: name) else { return nil }

            let side: String
            if let sideRange = Range(match.range(at: 1), in: name) {
                side = name[sideRange].lowercased() == "leg" ? "leg" : "arm"
            } else {
                let isLegs = categories[name]?.lowercased() == "legs" || name.lowercased().contains("leg")
                side = isLegs ? "leg" : "arm"
            }

            var base = name
            base.removeSubrange(whole)
            base = tidy(base)
            guard !base.isEmpty else { return nil }

            if let existing = byKey[key(base)] {
                return MergeSuggestion(source: name, target: existing, targetExists: true, variantName: "Single \(side)")
            }
            return MergeSuggestion(source: name, target: base, targetExists: false, variantName: "Single \(side)")
        }
    }

    static func hasMarker(_ name: String) -> Bool {
        marker.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)) != nil
    }

    /// Collapses spaces and drops stray commas/hyphens left after removing the marker.
    static func tidy(_ text: String) -> String {
        var t = text.replacingOccurrences(of: #"\s*,\s*,"#, with: ",", options: .regularExpression)
        t = t.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: #"\s+,"#, with: ",", options: .regularExpression)
        return t.trimmingCharacters(in: CharacterSet(charactersIn: " ,-"))
    }

    /// Loose comparison key: lowercase words, typos and plurals evened out.
    static func key(_ name: String) -> String {
        let words = name.lowercased()
            .replacingOccurrences(of: "dumbell", with: "dumbbell")
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .map { word -> String in
                if word.count > 3 && word.hasSuffix("s") && !word.hasSuffix("ss") { return String(word.dropLast()) }
                return word
            }
        return words.joined(separator: " ")
    }
}
