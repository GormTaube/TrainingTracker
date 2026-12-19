import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// Imports the two FitNotes 2 CSV exports: the workout log and the body tracker.
struct ImportView: View {
    private enum FileKind { case workouts, body }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    /// Drives the full-screen importing → done screens.
    @State private var progress: ImportProgressView.Phase?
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
        .overlay {
            if let phase = progress {
                ImportProgressView(phase: phase) {
                    progress = nil
                    dismiss()
                } onRetry: {
                    progress = nil
                }
                .transition(.opacity)
            }
        }
        .fileImporter(isPresented: $showPicker, allowedContentTypes: [.commaSeparatedText, .plainText, .data]) { result in
            load(result)
        }
    }

    private var canImport: Bool { (!setRows.isEmpty || !bodyRows.isEmpty) && !isImporting }

    private var dataSummary: String {
        var parts: [String] = []
        if !setRows.isEmpty {
            parts.append("\(setRows.count.formatted(.number.locale(.werks))) sets, \(Set(setRows.map(\.day)).count.formatted(.number.locale(.werks))) days")
        }
        if !bodyRows.isEmpty { parts.append("\(bodyRows.count.formatted(.number.locale(.werks))) body entries") }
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
        withAnimation(.easeOut(duration: 0.3)) { progress = .working }
        Task {
            // The importing screen stays up at least this long, so it reads as a step, not a flash.
            let shown = Task { try? await Task.sleep(for: .seconds(1.8)) }
            let outcome: ImportProgressView.Phase
            do {
                let summary = try await FitNotesImporter.run(sets: sets, body: body, merges: merges, container: container)
                resultText = summary.text
                errorText = nil
                outcome = .done(summary)
            } catch {
                errorText = error.localizedDescription
                outcome = .failed(error.localizedDescription)
            }
            await shown.value
            withAnimation(CardMotion.open) { progress = outcome }
            isImporting = false
        }
    }
}

// MARK: - Importing and done screens

/// Full screen over the import page. Importing: the hares breathe while a short accent line runs
/// along a hairline. Done: what came in, in the summary's rows, and a Done pill back to Settings.
struct ImportProgressView: View {
    enum Phase {
        case working
        case done(ImportSummary)
        case failed(String)

        var isWorking: Bool { if case .working = self { true } else { false } }
    }

    let phase: Phase
    var onDone: () -> Void
    var onRetry: () -> Void

    @State private var breathe = false
    @State private var run = false
    @State private var shown = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            if phase.isWorking {
                working.transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else {
                result.transition(.opacity.combined(with: .offset(y: 24)))
            }
        }
        .foregroundStyle(Theme.ink)
        .contentShape(Rectangle())
    }

    private var working: some View {
        VStack(spacing: 0) {
            Image("hares")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 162, height: 202)
                .scaleEffect(breathe ? 1.04 : 0.98)
                .opacity(breathe ? 1 : 0.55)
                .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: breathe)
            Text("IMPORTING")
                .type(.mono(16))
                .padding(.top, 48)
            // A 64 pt accent dash running along a hairline.
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Theme.ink.opacity(0.2)).frame(height: 1)
                    Capsule().fill(Theme.accent)
                        .frame(width: 64, height: 2)
                        .offset(x: run ? proxy.size.width - 64 : 0)
                        .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: run)
                }
                .frame(maxHeight: .infinity)
            }
            .frame(width: 200, height: 2)
            .padding(.top, 24)
            Text("Reading your FitNotes history")
                .type(.rounded(12))
                .padding(.top, 16)
        }
        .onAppear {
            breathe = true
            run = true
        }
    }

    @ViewBuilder private var result: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch phase {
            case .done(let summary):
                Text("Import done")
                    .font(Theme.mono(32))
                    .tracking(-0.64)
                    .buildIn(0, shown: shown)
                Text("Your history is in. Records and History are up to date.")
                    .font(Theme.rounded(12))
                    .frame(maxWidth: 240, alignment: .leading)
                    .padding(.top, 12)
                    .buildIn(1, shown: shown)
                VStack(spacing: 24) {
                    row("Training days", summary.workouts)
                    row("Sets", summary.sets)
                    row("New exercises", summary.exercises)
                    row("Variants", summary.variants)
                    if summary.bodyEntries > 0 { row("Body entries", summary.bodyEntries) }
                    if summary.skippedDays > 0 { row("Days already there", summary.skippedDays) }
                }
                .padding(.top, 48)
                .buildIn(2, shown: shown)
                Spacer(minLength: 0)
                Button("Done", action: onDone)
                    .buttonStyle(PillButtonStyle())
                    .buildIn(3, shown: shown)
            case .failed(let message):
                Text("Import failed")
                    .font(Theme.mono(32))
                    .tracking(-0.64)
                    .buildIn(0, shown: shown)
                Text(message)
                    .font(Theme.rounded(16))
                    .foregroundStyle(Theme.accent)
                    .padding(.top, 24)
                    .buildIn(1, shown: shown)
                Spacer(minLength: 0)
                Button("Back", action: onRetry)
                    .buttonStyle(PillButtonStyle())
                    .buildIn(2, shown: shown)
            case .working:
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Theme.margin)
        .padding(.top, 144 - Theme.safeTop)
        .padding(.bottom, Theme.bottomInset)
        .ignoresSafeArea(edges: .bottom)
        .onAppear { withAnimation(CardMotion.open) { shown = true } }
    }

    private func row(_ label: String, _ value: Int) -> some View {
        HStack(spacing: 0) {
            Text(label).type(.rounded(16))
            Spacer(minLength: 0)
            Text(value.formatted(.number.locale(.werks))).type(.mono(16))
        }
    }
}
