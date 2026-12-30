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
    @State private var lastImport: Date?
    @State private var confirmDelete = false
    @State private var setRows: [FNSetRow] = []
    @State private var bodyRows: [FNBodyRow] = []
    @State private var suggestions: [MergeSuggestion] = []
    @State private var picking: FileKind = .workouts
    @State private var showPicker = false
    @State private var isImporting = false
    @State private var errorText: String?
    /// The picked file that couldn't be read (sketch "5-import 1").
    @State private var unreadable: String?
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
                    Text("Data saved in CSV format (FitNotes 2 workouts and body tracker) can be imported and added to the training history")
                        .font(Theme.rounded(12)).tracking(0.24)
                        .frame(maxWidth: 240, alignment: .leading)
                        .padding(.top, 12)

                    section("Workouts", top: 32) {
                        fileButton(setRows.isEmpty ? "Tap to add a file" : workoutFile, kind: .workouts)
                    }
                    section("Body tracker", top: 32) {
                        fileButton(bodyRows.isEmpty ? "Tap to add a file" : bodyFile, kind: .body)
                    }
                    // Sketch "09 Settings 2": the newest import can be taken out again.
                    if setRows.isEmpty && bodyRows.isEmpty, let lastImport {
                        section("Last import", top: 32) {
                            Button { confirmDelete = true } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Delete last import").type(.mono(16))
                                    Text(Self.day(lastImport)).type(.rounded(12))
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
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
                            .font(Theme.rounded(12)).tracking(0.24)
                            .frame(maxWidth: 240, alignment: .leading)
                            .padding(.top, 32)
                    }
                    if let resultText {
                        Text(resultText).font(Theme.rounded(16)).tracking(0.16).padding(.top, 32)
                    }
                    if let errorText {
                        Text(errorText).font(Theme.rounded(16)).tracking(0.16).foregroundStyle(Theme.accent).padding(.top, 32)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, 120)
            }
            .scrollFade()

            Button(isImporting ? "Importing…" : "Import") { runImport() }
                .buttonStyle(PillButtonStyle())
                // Sketch "09 Settings 2": no pill until a file is picked.
                .opacity(canImport || isImporting ? 1 : 0)
                .animation(CardMotion.open, value: canImport)
                .disabled(!canImport)
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, Theme.bottomInset)
        }
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .ignoresSafeArea(edges: .bottom)
        .toolbar(.hidden, for: .navigationBar)
        .figmaOverlay(setRows.isEmpty ? "import" : "import-file")
        .onAppear { lastImport = FitNotesImporter.lastImportDate(in: context) }
        .overlay {
            if confirmDelete, let date = lastImport {
                ConfirmCard(title: "Delete last import",
                            message: "This removes the workouts and body entries imported on \(Self.day(date)). Exercises stay.\n\nOnce deleted they can’t be restored.",
                            action: "Delete") {
                    FitNotesImporter.deleteImport(at: date, in: context)
                    lastImport = FitNotesImporter.lastImportDate(in: context)
                    confirmDelete = false
                } onCancel: { confirmDelete = false }
            }
        }
        .overlay {
            if let phase = progress {
                ImportProgressView(phase: phase) {
                    if phase.isWorking { return }
                    progress = nil
                    lastImport = FitNotesImporter.lastImportDate(in: context)
                    dismiss()
                }
                .transition(.opacity)
            }
        }
        .overlay {
            if let name = unreadable {
                FileNotReadView(name: name) {
                    unreadable = nil
                    showPicker = true
                } onCancel: { unreadable = nil }
                .transition(.opacity)
            }
        }
        .fileImporter(isPresented: $showPicker, allowedContentTypes: [.commaSeparatedText, .plainText, .data]) { result in
            load(result)
        }
    }

    /// "19-12-2026"
    static func day(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "dd-MM-yyyy"
        return f.string(from: date)
    }

    private var canImport: Bool { (!setRows.isEmpty || !bodyRows.isEmpty) && !isImporting }

    private var dataSummary: String {
        var parts: [String] = []
        if !setRows.isEmpty {
            parts.append("\(setRows.count.grouped) sets, \(Set(setRows.map(\.day)).count.grouped) days")
        }
        if !bodyRows.isEmpty { parts.append("\(bodyRows.count.grouped) body entries") }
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
            if case .success(let url) = result { unreadable = url.lastPathComponent } else { errorText = error.localizedDescription }
        }
    }

    private func runImport() {
        isImporting = true
        let sets = setRows, body = bodyRows, merges = suggestions
        let container = context.container
        withAnimation(.easeOut(duration: 0.3)) { progress = .working }
        Task {
            // The importing screen stays up at least this long, so it reads as a step, not a flash.
            let shown = Task { try? await Task.sleep(for: .seconds(ImportProgressView.minimumDuration)) }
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

/// Sketches "09 Settings 5/6". Importing: the running hare bounds in place over "Importing" and a
/// percentage; it always runs a few seconds, however fast the import is. Done: "Imported" with
/// what came in, and an X back to Settings.
struct ImportProgressView: View {
    enum Phase {
        case working
        case done(ImportSummary)
        case failed(String)

        var isWorking: Bool { if case .working = self { true } else { false } }
    }

    /// The importing screen stays up at least this long.
    static let minimumDuration: Double = 3.2

    let phase: Phase
    var onClose: () -> Void

    @State private var started = Date()
    @State private var shown = false

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "") {
                IconButton(.close, label: "Close", action: onClose)
            }
            .padding(.horizontal, Theme.margin)
            ZStack(alignment: .topLeading) {
                if phase.isWorking {
                    working.transition(.opacity)
                } else {
                    result.transition(.opacity.combined(with: .offset(y: 16)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .animation(.easeInOut(duration: 0.35), value: phase.isWorking)
    }

    // Hare 249 × 107 centred at y 390 (Figma x 71, y 337); "Importing" at x 64, y 618; % 20 pt below.
    private var working: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSince(started)
            ZStack(alignment: .topLeading) {
                RunningHare(time: t)
                    .frame(width: 249, height: 107)
                    .at(71, 337 - 121)
                Text("Importing").type(.mono(16)).at(64, 618 - 121)
                Text("\(Self.percent(at: t))%").type(.rounded(12)).at(64, 638 - 121)
            }
        }
        .onAppear { started = Date() }
    }

    /// Eases towards 99 % over the minimum duration; the done screen takes over from there.
    private static func percent(at t: Double) -> Int {
        let x = min(1, t / minimumDuration)
        return Int((1 - pow(1 - x, 2.2)) * 99)
    }

    @ViewBuilder private var result: some View {
        switch phase {
        case .done(let summary):
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 0) {
                    Text("Imported").type(.mono(32))
                    Spacer(minLength: 8)
                    Text(ImportView.day(summary.date))
                        .type(.rounded(16))
                        .padding(.top, 2)
                }
                .buildIn(0, shown: shown)

                group("Workouts", top: 24, rows: [
                    ("Sets", summary.sets.grouped),
                    ("Days", summary.workouts.grouped),
                    ("Merged into variants", "\(summary.mergesAccepted) of \(summary.mergesOffered)"),
                ])
                .buildIn(1, shown: shown)

                if let first = summary.renamed.first {
                    let count = summary.renamed.count
                    Text("\(count) \(count == 1 ? "exercise has" : "exercises have") a new name here, the same for everyone. \(first.from) is now \(first.to).")
                        .paragraph(.rounded(12))
                        .padding(.top, 16)
                        .buildIn(1, shown: shown)
                }

                if summary.bodyEntries > 0 {
                    group("Body tracker", top: 24, rows: [("Entries", summary.bodyEntries.grouped)]
                          + summary.bodyKinds.enumerated().map { ($0.offset == 0 ? "Categories" : "", $0.element) })
                        .buildIn(2, shown: shown)
                }

                Hairline().padding(.top, 31)
                    .buildIn(3, shown: shown)
                Text("Labor omnia vincit")
                    .type(.rounded(12))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.top, 15.5)
                    .buildIn(3, shown: shown)
            }
            .padding(.horizontal, 48)
            .padding(.top, 23)
            .onAppear { withAnimation(CardMotion.open) { shown = true } }
        case .failed(let message):
            VStack(alignment: .leading, spacing: 0) {
                Text("Import failed").type(.mono(32))
                Text(message)
                    .font(Theme.rounded(16)).tracking(0.16)
                    .foregroundStyle(Theme.accent)
                    .padding(.top, 24)
            }
            .padding(.horizontal, 48)
            .padding(.top, 23)
        case .working:
            EmptyView()
        }
    }

    /// Rounded 12 label 3 pt in from the rows, then Rounded 16 / Mono 16 rows 24 apart.
    private func group(_ title: String, top: CGFloat, rows: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).type(.rounded(12)).padding(.leading, -3)
            VStack(spacing: 8) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 0) {
                        Text(row.0).type(.rounded(16))
                        Spacer(minLength: 8)
                        Text(row.1).type(.mono(16))
                    }
                }
            }
            .padding(.top, 20)
        }
        .padding(.top, top)
    }
}

/// Gorm's running hare with a made-up gallop until the real poses exist: it bounds up and
/// down, pitches nose-up on the way up and nose-down on landing, and stretches a little at
/// the top of each leap.
struct RunningHare: View {
    let time: Double
    /// One leap.
    private let period = 0.42

    var body: some View {
        let phase = time / period * 2 * .pi
        let lift = abs(sin(phase / 2))              // 0 on the ground, 1 at the top
        Image("hare-run")
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .scaleEffect(x: 1 + 0.05 * lift, y: 1 - 0.04 * lift, anchor: .bottom)
            .rotationEffect(.degrees(-6 * sin(phase)), anchor: .center)
            .offset(y: -16 * lift)
            .accessibilityLabel("Importing")
    }
}

/// Bottom sage confirm card with a separate Cancel pill, like Clear records.
struct ConfirmCard<Extra: View>: View {
    let title: String
    let message: String
    let action: String
    /// Gorm (28 Dec): a card opened from a bottom pill grows out of that pill (same motion as
    /// the End workout card) and shrinks back into it.
    var fromPill = false
    /// Accent card (destructive confirms): paper text, paper confirm pill with Accent text.
    var accent = false
    /// How far above the card's bottom edge the pill sat (a pill with another one under it).
    var pillLift: CGFloat = 0
    var cancel = "Cancel"
    /// Options between the message and the buttons (start day, first workout ...).
    @ViewBuilder var extra: () -> Extra
    var onConfirm: () -> Void
    var onCancel: () -> Void
    /// Tapping outside does what the outlined pill does, unless this is set.
    var onOutside: (() -> Void)? = nil

    @State private var shown = false

    private var fill: Color { accent ? Theme.accent : Theme.sage }
    private var ink: Color { accent ? Theme.paper : Theme.ink }

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.background.opacity(shown ? 0.7 : 0)
                .ignoresSafeArea()
                .onTapGesture { close(then: onOutside ?? onCancel) }
            PillCover(shown: shown)

            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title.uppercased()).type(.mono(16)).buildIn(0, shown: shown)
                    Text(message)
                        .font(Theme.rounded(16)).tracking(0.16)
                        .lineSpacing(4)
                        .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 24)
                        .buildIn(1, shown: shown)
                    VStack(alignment: .leading, spacing: 24) { extra() }
                        .padding(.top, Extra.self == EmptyView.self ? 0 : 32)
                        .buildIn(2, shown: shown)
                    Button(action) { close(then: onConfirm) }
                        .buttonStyle(accent ? CardPillStyle(background: Theme.paper, foreground: Theme.accent)
                                            : CardPillStyle())
                        .padding(.top, 32)
                        .buildIn(2, shown: shown)
                    Button(cancel) { close(then: onCancel) }
                        .buttonStyle(CardPillStyle(foreground: ink, outlined: true))
                        .padding(.top, 8)
                        .buildIn(3, shown: shown)
                }
                .padding(32)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(fill)
                // From a pill: the plate opens upwards out of the 48 pt pill.
                .mask {
                    GeometryReader { g in
                        RoundedRectangle(cornerRadius: shown || !fromPill ? 40 : 24)
                            .frame(height: shown || !fromPill ? g.size.height : 48)
                            .padding(.bottom, shown || !fromPill ? 0 : pillLift)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                }
                .cardOutline(cornerRadius: 40, shown: shown || !fromPill)
                .cardShadow(shown)
            }
            .foregroundStyle(ink)
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, Theme.bottomInset)
            .offset(y: shown || fromPill ? 0 : 72)
            .scaleEffect(shown || fromPill ? 1 : 0.96, anchor: .bottom)
            .opacity(shown || fromPill ? 1 : 0)
        }
        .ignoresSafeArea(edges: .bottom)
        .onAppear { withAnimation(fromPill ? CardMotion.grow : CardMotion.open) { shown = true } }
    }

    private func close(then next: @escaping () -> Void) {
        withAnimation(fromPill ? CardMotion.shrink : CardMotion.close) { shown = false } completion: { next() }
    }
}

/// Hides the page's bottom pills behind a card: they peeked out at its rounded corners.
/// Goes at the bottom of the card's ZStack, between the dim and the card.
struct PillCover: View {
    let shown: Bool

    var body: some View {
        Theme.background
            .frame(height: 64)
            .opacity(shown ? 1 : 0)
            .allowsHitTesting(false)
    }
}

extension ConfirmCard where Extra == EmptyView {
    init(title: String, message: String, action: String, fromPill: Bool = false, accent: Bool = false,
         pillLift: CGFloat = 0, cancel: String = "Cancel",
         onConfirm: @escaping () -> Void, onCancel: @escaping () -> Void,
         onOutside: (() -> Void)? = nil) {
        self.init(title: title, message: message, action: action, fromPill: fromPill, accent: accent,
                  pillLift: pillLift, cancel: cancel, extra: { EmptyView() }, onConfirm: onConfirm, onCancel: onCancel,
                  onOutside: onOutside)
    }
}


/// Sketch "5-import 1": the picked file isn't a CSV the app can read. Full page over Import:
/// title, warning, FILE NOT READ, what to do; Choose another file + outlined Cancel.
struct FileNotReadView: View {
    let name: String
    var onChoose: () -> Void
    var onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(leading: { IconButton(.arrowLeft, label: "Back") { onCancel() } }, trailing: { EmptyView() })
            Text("Import").type(.mono(32)).padding(.top, 23)
            Text("CSV-format").type(.rounded(12)).padding(.top, 12)
            Spacer(minLength: 24)
            IconView(.warning, size: 48)
                .foregroundStyle(Theme.accent)
                .padding(.leading, 16)
            Text("FILE NOT READ").type(.mono(32)).padding(.top, 24)
            Text("“\(name)” isn’t a CSV file WERKS knows. Select another CSV and try again.")
                .paragraph(.rounded(16))
                .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 260, alignment: .leading)
                .padding(.top, 16)
            Spacer(minLength: 24)
            Spacer(minLength: 24)
            Button("Choose another file") { onChoose() }
                .buttonStyle(PillButtonStyle())
            Button("Cancel") { onCancel() }
                .buttonStyle(PillButtonStyle.secondary)
                .padding(.top, 8)
                .padding(.bottom, Theme.bottomInset)
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .ignoresSafeArea(edges: .bottom)
    }
}
