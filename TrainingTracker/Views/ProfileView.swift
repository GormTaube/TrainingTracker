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
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScreenHeader(title: "Profile")

                    Button {
                        draftName = name
                        editingName = true
                    } label: {
                        ZStack(alignment: .bottomTrailing) {
                            Circle()
                                .fill(Theme.sage)
                                .frame(width: 196, height: 196)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(name.isEmpty ? "Your\nname" : name.split(separator: " ").joined(separator: "\n"))
                                .font(Theme.mono(30))
                                .multilineTextAlignment(.leading)
                                .padding(.leading, 124)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .opacity(name.isEmpty ? 0.5 : 1)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, 24)

                    Hairline()

                    VStack(alignment: .leading, spacing: 28) {
                        ForEach(Self.rows, id: \.kind) { row in
                            MeasurementRow(title: row.kind,
                                           unit: row.unit,
                                           values: values(of: row.kind))
                        }
                    }
                    .padding(.top, 20)
                }
                .padding(.horizontal, 16)
            }
            .foregroundStyle(Theme.ink)
            .background(Theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .alert("Your name", isPresented: $editingName) {
                TextField("Name", text: $draftName)
                Button("Save") { name = draftName.trimmingCharacters(in: .whitespaces) }
                Button("Cancel", role: .cancel) {}
            }
        }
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
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .frame(width: 120, alignment: .leading)
                if let latest = values.first {
                    Text(latest.date.formatted(.dateTime.day().month(.abbreviated).year(.twoDigits)))
                }
                Spacer()
                Text("Trend")
            }
            .font(Theme.rounded(12, weight: .light))

            HStack(alignment: .firstTextBaseline) {
                if let latest = values.first {
                    Text("\(latest.value.formatted(.number.precision(.fractionLength(1))))\(unit)")
                } else {
                    Text("No data")
                }
                Spacer()
                Text(trend)
            }
            .font(Theme.mono(30))
        }
    }

    /// Change from the previous value, e.g. "−0.2", or "0".
    private var trend: String {
        guard values.count > 1 else { return "0" }
        let change = values[0].value - values[1].value
        if abs(change) < 0.05 { return "0" }
        let text = abs(change).formatted(.number.precision(.fractionLength(1)))
        return change < 0 ? "−\(text)" : "+\(text)"
    }
}
