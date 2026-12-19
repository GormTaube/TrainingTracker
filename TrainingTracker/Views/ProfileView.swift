import SwiftUI
import SwiftData

/// Name and body measurements, newest value with the change since the one before.
struct ProfileView: View {
    @AppStorage("profileName") private var name = ""
    @Query(sort: \BodyMeasurement.date, order: .reverse) private var measurements: [BodyMeasurement]
    @State private var editingName = false
    @State private var draftName = ""

    private struct Row {
        let kind: String
        let unit: String
    }

    private static let rows = [
        Row(kind: "Weight", unit: "kg"),
        Row(kind: "Height", unit: "cm"),
        Row(kind: "Lean body mass", unit: "kg"),
    ]

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                ScreenHeader(title: "Profile")
                    .padding(.horizontal, Theme.margin)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Button {
                            draftName = name
                            editingName = true
                        } label: {
                            // Figma "11 Profile 1": 196 pt circle at y 144; name in Mono 32 at x 139,
                            // one word per line, the last line ending at the circle's bottom (y 340).
                            ZStack(alignment: .bottomLeading) {
                                Circle()
                                    .fill(Theme.sage)
                                    .frame(width: 196, height: 196)
                                VStack(alignment: .leading, spacing: 0) {
                                    ForEach(Array(nameLines.enumerated()), id: \.offset) { _, line in
                                        Text(line).type(.mono(32))
                                    }
                                }
                                .opacity(name.isEmpty ? 0.5 : 1)
                                .padding(.leading, 123)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 23)
                        .padding(.bottom, 32)

                        Hairline()

                        VStack(alignment: .leading, spacing: 32) {
                            ForEach(Self.rows, id: \.kind) { row in
                                MeasurementRow(title: row.kind,
                                               unit: row.unit,
                                               values: values(of: row.kind))
                            }
                        }
                        .padding(.top, 23.5)
                    }
                    .padding(.horizontal, Theme.margin)
                }
            }
            .foregroundStyle(Theme.ink)
            .background(Theme.background.ignoresSafeArea())
            .figmaOverlay("profile")
            .toolbar(.hidden, for: .navigationBar)
            .alert("Your name", isPresented: $editingName) {
                TextField("Name", text: $draftName)
                Button("Save") { name = draftName.trimmingCharacters(in: .whitespaces) }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    /// "Gorm Taube" → ["Gorm", "Taube"].
    private var nameLines: [String] {
        name.isEmpty ? ["Your", "name"] : name.split(separator: " ").map(String.init)
    }

    /// Measurements of one kind, newest first.
    private func values(of kind: String) -> [BodyMeasurement] {
        measurements.filter { $0.kind.caseInsensitiveCompare(kind) == .orderedSame }
    }
}

struct MeasurementRow: View {
    let title: String
    let unit: String
    /// Newest first.
    let values: [BodyMeasurement]

    var body: some View {
        // Figma: Rounded 12 labels (date at x 139, "Trend" right), Mono 32 values 8 pt below.
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                Text(title)
                    .frame(width: 123, alignment: .leading)
                if let latest = values.first {
                    Text(latest.date.formatted(.dateTime.day().month(.abbreviated).year(.twoDigits)))
                }
                Spacer(minLength: 0)
                Text("Trend")
            }
            .type(.rounded(12))

            HStack(spacing: 0) {
                if let latest = values.first {
                    Text("\(latest.value.formatted(.number.locale(.werks).precision(.fractionLength(1))))\(unit)")
                } else {
                    Text("No data")
                }
                Spacer(minLength: 0)
                Text(trend)
            }
            .type(.mono(32))
        }
    }

    /// Change from the previous value, e.g. "−0.2", or "0".
    private var trend: String {
        guard values.count > 1 else { return "0" }
        let change = values[0].value - values[1].value
        if abs(change) < 0.05 { return "0" }
        let text = abs(change).formatted(.number.locale(.werks).precision(.fractionLength(1)))
        return change < 0 ? "−\(text)" : "+\(text)"
    }
}
