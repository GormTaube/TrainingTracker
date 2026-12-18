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
    @State private var workoutFile = ""
    @State private var bodyFile = ""

    /// Figma "09 Settings 2/3": back arrow, Mono 32 title, the files, what's in them, the
    /// variant merges as toggles, and the Import pill at the bottom.
    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(leading: { BackButton() }, trailing: { EmptyView() })
                .padding(.horizontal, Theme.margin)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Import training data")
                        .font(Theme.mono(32))
                        .tracking(-0.64)
                        .lineSpacing(0)
                        .padding(.top, 23)
                    Text("In FitNotes 2, export your workouts and your body tracker as CSV, save them to Files, then pick them here.")
                        .font(Theme.rounded(12))
                        .frame(maxWidth: 240, alignment: .leading)
                        .padding(.top, 12)

                    section("Workouts", top: 32) {
                        fileButton(setRows.isEmpty ? "Click to add a file" : workoutFile, kind: .workouts)
                    }
                    section("Body tracker", top: 32) {
                        fileButton(bodyRows.isEmpty ? "Click to add a file" : bodyFile, kind: .body)
                    }
                    if !setRows.isEmpty || !bodyRows.isEmpty {
                        section("Data", top: 32) {
                            Text(dataSummary).type(.mono(16))
                        }
                    }
                    if !suggestions.isEmpty {
                        section("Merge into variants (\(suggestions.filter(\.accepted).count) OF \(suggestions.count))", top: 32) {
                            VStack(alignment: .leading, spacing: 20) {
                                ForEach($suggestions) { $suggestion in
                                    Toggle(isOn: $suggestion.accepted) {
                                        VStack(alignment: .leading, spacing: 8) {
                                            Text(suggestion.source).type(.mono(16))
                                            Text("→ \(suggestion.target)\(suggestion.targetExists ? "" : " (new)") · \(suggestion.variantName)")
                                                .type(.rounded(12))
                                        }
                                    }
                                    .toggleStyle(WerksToggleStyle())
                                }
                            }
                        }
                        Text("One-arm and one-leg copies become a variant of the main exercise, with weight logged per side.")
                            .font(Theme.rounded(12))
                            .frame(maxWidth: 240, alignment: .leading)
                            .padding(.top, 32)
                    }
                    if let resultText {
                        Text(resultText).font(Theme.rounded(16)).padding(.top, 32)
                    }
                    if let errorText {
                        Text(errorText).font(Theme.rounded(16)).foregroundStyle(Theme.accent).padding(.top, 32)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, 120)
            }

            Button(isImporting ? "Importing…" : "Import") { runImport() }
                .buttonStyle(PillButtonStyle())
                .opacity(canImport ? 1 : 0.35)
                .disabled(!canImport)
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, Theme.bottomInset)
        }
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .ignoresSafeArea(edges: .bottom)
        .toolbar(.hidden, for: .navigationBar)
        .figmaOverlay(setRows.isEmpty ? "import" : "import-file")
        .fileImporter(isPresented: $showPicker, allowedContentTypes: [.commaSeparatedText, .plainText, .data]) { result in
            load(result)
        }
    }

    private var canImport: Bool { (!setRows.isEmpty || !bodyRows.isEmpty) && !isImporting }

    private var dataSummary: String {
        var parts: [String] = []
        if !setRows.isEmpty {
            parts.append("\(setRows.count.formatted()) sets, \(Set(setRows.map(\.day)).count.formatted()) days")
        }
        if !bodyRows.isEmpty { parts.append("\(bodyRows.count.formatted()) body entries") }
        return parts.joined(separator: ", ")
    }

    private func section<Content: View>(_ title: String, top: CGFloat, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).type(.rounded(12))
            content()
        }
        .padding(.top, top)
    }

    private func fileButton(_ title: String, kind: FileKind) -> some View {
        Button {
            picking = kind
            showPicker = true
        } label: {
            Text(title).type(.mono(16))
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func load(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let text = try String(contentsOf: url, encoding: .utf8)
            switch picking {
            case .workouts:
                workoutFile = url.lastPathComponent
                setRows = try FitNotesParser.parseSets(text)
                var categories: [String: String] = [:]
                for row in setRows { categories[row.exercise] = row.category }
                suggestions = VariantMerger.suggestions(names: Array(Set(setRows.map(\.exercise))), categories: categories)
            case .body:
                bodyFile = url.lastPathComponent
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
