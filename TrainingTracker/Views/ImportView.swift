import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// Imports the two FitNotes 2 CSV exports: the workout log and the body tracker.
struct ImportView: View {
    private enum FileKind { case workouts, body }

    @Environment(\.modelContext) private var context
    @State private var setRows: [FNSetRow] = []
    @State private var bodyRows: [FNBodyRow] = []
    @State private var suggestions: [MergeSuggestion] = []
    @State private var picking: FileKind = .workouts
    @State private var showPicker = false
    @State private var isImporting = false
    @State private var errorText: String?
    @State private var resultText: String?

    var body: some View {
        Form {
            Section {
                Text("In FitNotes 2, export your workouts and your body tracker as CSV, save them to Files, then pick them here.")
                    .font(.callout)
            }

            Section("Files") {
                Button {
                    picking = .workouts
                    showPicker = true
                } label: {
                    LabeledContent("Workout log", value: setRows.isEmpty ? "Choose…" : "\(setRows.count) sets, \(Set(setRows.map(\.day)).count) days")
                }
                Button {
                    picking = .body
                    showPicker = true
                } label: {
                    LabeledContent("Body tracker", value: bodyRows.isEmpty ? "Choose…" : "\(bodyRows.count) entries")
                }
            }
            .tint(.primary)

            if !suggestions.isEmpty {
                Section {
                    ForEach($suggestions) { $suggestion in
                        Toggle(isOn: $suggestion.accepted) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(suggestion.source)
                                Text("→ \(suggestion.target)\(suggestion.targetExists ? "" : " (new)") · \(suggestion.variantName)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("Merge into variants (\(suggestions.filter(\.accepted).count) of \(suggestions.count))")
                } footer: {
                    Text("One-arm and one-leg copies become a variant of the main exercise, with weight logged per side. Turn off any you want to keep separate.")
                }
            }

            Section {
                Button {
                    runImport()
                } label: {
                    if isImporting {
                        HStack { ProgressView(); Text("Importing…") }
                    } else {
                        Text("Import")
                    }
                }
                .disabled((setRows.isEmpty && bodyRows.isEmpty) || isImporting)
            }

            if let resultText {
                Section { Text(resultText) }
            }
            if let errorText {
                Section { Text(errorText).foregroundStyle(.red) }
            }
        }
        .navigationTitle("Import FitNotes 2")
        .fileImporter(isPresented: $showPicker, allowedContentTypes: [.commaSeparatedText, .plainText, .data]) { result in
            load(result)
        }
    }

    private func load(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let text = try String(contentsOf: url, encoding: .utf8)
            switch picking {
            case .workouts:
                setRows = try FitNotesParser.parseSets(text)
                var categories: [String: String] = [:]
                for row in setRows { categories[row.exercise] = row.category }
                suggestions = VariantMerger.suggestions(names: Array(Set(setRows.map(\.exercise))), categories: categories)
            case .body:
                bodyRows = try FitNotesParser.parseBody(text)
            }
            errorText = nil
            resultText = nil
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func runImport() {
        isImporting = true
        let sets = setRows, body = bodyRows, merges = suggestions
        let container = context.container
        Task {
            do {
                let summary = try await FitNotesImporter.run(sets: sets, body: body, merges: merges, container: container)
                resultText = summary.text
                errorText = nil
            } catch {
                errorText = error.localizedDescription
            }
            isImporting = false
        }
    }
}
