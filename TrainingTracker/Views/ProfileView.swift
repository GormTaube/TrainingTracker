import SwiftUI
import SwiftData

/// Tracking (was Profile, renamed 20 Dec): body measurements, newest value with the change
/// since the one before.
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
                ScreenHeader(title: "Tracking")
                    .padding(.horizontal, Theme.margin)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        VStack(alignment: .leading, spacing: 32) {
                            // Export "11 Tracking 1 - Weight": a row opens its page (current value, chart, log).
                            ForEach(Self.rows, id: \.kind) { row in
                                NavigationLink {
                                    MeasurementDetailView(kind: row.kind, unit: row.unit)
                                } label: {
                                    MeasurementRow(title: row.kind,
                                                   unit: row.unit,
                                                   values: values(of: row.kind))
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        // Sketch "11 Tracking 1": first label 30 pt under the header line, 0.5 pt line
                        // 34 pt under the last value.
                        .padding(.top, 29.5)
                        Hairline()
                            .padding(.top, 34)
                        NavigationLink {
                            StrengthView()
                        } label: {
                            InfoRow(label: "Compare", value: "Strength", detail: "Squat, bench and deadlift against other lifters")
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 24)
                    }
                    .padding(.horizontal, Theme.margin)
                }
                .scrollFade()
            }
            .foregroundStyle(Theme.ink)
            .background(Theme.background.ignoresSafeArea())
            .figmaOverlay("tracking")
            .toolbar(.hidden, for: .navigationBar)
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
                    Text(latest.date.werksShort)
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
