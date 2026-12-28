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
                            // 28 Dec run-through: a row opens its entry page (Gorm chose full-screen).
                            ForEach(Self.rows, id: \.kind) { row in
                                NavigationLink {
                                    MeasurementEntryView(kind: row.kind, unit: row.unit)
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

/// Full-screen entry for one body measurement (Gorm, 28 Dec: the full-screen weight entry from
/// the picture drafts; the Front / Side / Back tiles join it with the pictures flow).
/// Back arrow, Mono 32 kind, Rounded 12 date and time, Mono 64 value between 56 pt − / +,
/// then the earlier entries (trash to delete, with a confirm card), Save 16 pt from the bottom.
struct MeasurementEntryView: View {
    let kind: String
    let unit: String

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \BodyMeasurement.date, order: .reverse) private var all: [BodyMeasurement]
    @State private var value: Double = 0
    @State private var loaded = false
    @State private var deleting: BodyMeasurement?

    private var entries: [BodyMeasurement] {
        all.filter { $0.kind.caseInsensitiveCompare(kind) == .orderedSame }
    }
    /// 0.1 kg for weights, 1 cm for height.
    private var step: Double { unit == "cm" ? 1 : 0.1 }
    private var start: Double { unit == "cm" ? 175 : kind == "Weight" ? 75 : 60 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(leading: { BackButton() }, trailing: { EmptyView() })
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(kind).type(.mono(32)).padding(.top, 23)
                    Text("Today, \(Date.now.formatted(date: .omitted, time: .shortened))")
                        .type(.rounded(12)).padding(.top, 12)

                    Text("\(kind) (\(unit))").type(.rounded(16)).padding(.top, 36)
                    HStack(spacing: 0) {
                        IconButton(.minus, size: 56, label: "Less") { change(-1) }
                        Spacer(minLength: 0)
                        Text(value.formatted(.number.locale(.werks).precision(.fractionLength(unit == "cm" ? 0 : 1))))
                            .type(.mono(64))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Spacer(minLength: 0)
                        IconButton(.plus, size: 56, label: "More") { change(1) }
                    }
                    .padding(.top, 16)
                    Hairline().padding(.top, 28)

                    if !entries.isEmpty {
                        Text("Earlier").type(.rounded(12)).padding(.top, 24)
                        VStack(alignment: .leading, spacing: 20) {
                            ForEach(entries.prefix(20)) { entry in
                                HStack(spacing: 0) {
                                    Text(entry.date.werksShort).type(.rounded(16))
                                        .frame(width: 123, alignment: .leading)
                                    Text(entry.value.formatted(.number.locale(.werks).precision(.fractionLength(unit == "cm" ? 0 : 1))) + unit)
                                        .type(.mono(16))
                                    Spacer(minLength: 8)
                                    IconButton(.delete, size: 24, label: "Delete entry") { deleting = entry }
                                }
                            }
                        }
                        .padding(.top, 16)
                    }
                }
                .padding(.bottom, 32)
            }
            .scrollFade()
            Button("Save") { save() }
                .buttonStyle(PillButtonStyle())
                .padding(.bottom, Theme.bottomInset)
                .hiddenWhileTyping()
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .ignoresSafeArea(.container, edges: .bottom)
        .toolbar(.hidden, for: .navigationBar)
        .overlay {
            if let entry = deleting {
                ConfirmCard(title: "Delete entry",
                            message: "\(kind) from \(entry.date.werksShort) is deleted.",
                            action: "Delete") {
                    context.delete(entry)
                    try? context.save()
                    deleting = nil
                } onCancel: { deleting = nil }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            value = entries.first?.value ?? start
        }
    }

    private func change(_ direction: Double) {
        withAnimation(.snappy) { value = max(0, ((value + direction * step) / step).rounded() * step) }
    }

    private func save() {
        context.insert(BodyMeasurement(date: .now, kind: kind, value: value, unit: unit))
        try? context.save()
        dismiss()
    }
}
