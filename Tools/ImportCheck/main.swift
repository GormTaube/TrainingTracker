// Checks the FitNotes 2 parser against real exports.
// Usage: swiftc ../../TrainingTracker/Import/FitNotesParser.swift main.swift -o check && ./check workouts.csv body.csv
import Foundation

let args = CommandLine.arguments
guard args.count >= 3 else { print("usage: check <workouts.csv> <bodytracker.csv>"); exit(2) }
var failures = 0
func expect(_ ok: Bool, _ message: String) { if !ok { failures += 1; print("FAIL:", message) } }

// CSV edge cases
expect(CSV.parse("a,\"b,c\",\"d\"\"e\"\n1,2,3") == [["a", "b,c", "d\"e"], ["1", "2", "3"]], "quoted fields")
expect(CSV.parse("\u{FEFF}x,y\r\n1,2\r\n") == [["x", "y"], ["1", "2"]], "BOM and CRLF")
expect(FitNotesParser.number("73,4") == 73.4 && FitNotesParser.number("80.00") == 80, "decimal comma")
expect(FitNotesParser.seconds("01:00") == 60 && FitNotesParser.seconds("1:02:03") == 3723, "time")
do { _ = try FitNotesParser.parseSets("foo,bar\n1,2"); expect(false, "should reject wrong file") }
catch { expect((error as? FitNotesImportError) == .missingColumns(["Date", "Exercise", "Category", "Weight (kg)", "Reps"]), "missing columns error") }

let sets = try FitNotesParser.parseSets(String(contentsOfFile: args[1], encoding: .utf8))
let days = Set(sets.map(\.day))
let names = Array(Set(sets.map(\.exercise)))
var categories: [String: String] = [:]
for s in sets { categories[s.exercise] = s.category }
print("sets:", sets.count, "days:", days.count, "exercises:", names.count, "categories:", Set(categories.values).count)
print("first day:", days.min()!, "last day:", days.max()!)
print("kinds:", Dictionary(grouping: sets, by: \.kind).mapValues(\.count))
expect(sets.count == 6746, "set count")
expect(days.count == 268, "day count")
expect(names.count == 121, "exercise count")

let body = try FitNotesParser.parseBody(String(contentsOfFile: args[2], encoding: .utf8))
print("body rows:", body.count, Dictionary(grouping: body, by: \.measurement).mapValues(\.count))
expect(body.count == 245, "body count")
expect(body.contains { $0.measurement == "Weight" && abs($0.value - 73.4) < 0.001 }, "decimal comma weight")

let suggestions = VariantMerger.suggestions(names: names, categories: categories)
print("\nmerge suggestions:", suggestions.count)
for s in suggestions { print(" ", s.source, "→", s.target, s.targetExists ? "" : "(new)", "·", s.variantName) }
expect(suggestions.contains { $0.source == "Leg Extension, Single Leg" && $0.target == "Leg Extension" && $0.targetExists }, "leg extension merge")
expect(!suggestions.contains { $0.source == "Straight-Arm Cable Pushdown" }, "no false positive on straight-arm")

checkProgression(expect)

print(failures == 0 ? "\nALL CHECKS PASSED" : "\n\(failures) CHECK(S) FAILED")
exit(failures == 0 ? 0 : 1)
