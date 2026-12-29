import SwiftUI
import SwiftData
import PhotosUI

// Gorm's export "11 Tracking 1 - Weight ..." (28 Dec): a measurement's own page (current value,
// chart, Progress compare row, logged data), the entry page with notes and Front / Side / Back
// progress pictures, the picture source card, and the Progress compare view.

private func measureText(_ value: Double, unit: String) -> String {
    value.formatted(.number.locale(.werks).precision(.fractionLength(unit == "cm" ? 0 : 1)))
}

private func dayText(_ date: Date) -> String {
    Calendar.current.isDateInToday(date) ? "Today" : date.werksDay
}

private func matches(_ entry: BodyMeasurement, _ kind: String) -> Bool {
    entry.kind.caseInsensitiveCompare(kind) == .orderedSame
}

extension BodyMeasurement {
    var progressPhotos: [Photo] { photos.filter { $0.kind == .progress } }
    /// " · Apple Health" after the date, for entries read from Health.
    var healthTag: String { fromHealth ? " · Apple Health" : "" }
}

// MARK: - Measurement page

/// "11 Tracking 1 - Weight": "Current weight" (Mono 16) + date, the value in Mono 64 (tap to log
/// a new entry), the chart with its span menu, Compare › Progress (weight only), Logged data
/// (value Mono 16, day Rounded 12, note and picture icons; tap to change an entry).
struct MeasurementDetailView: View {
    let kind: String
    let unit: String

    enum Span: String, CaseIterable, Identifiable {
        case month = "Last 30 days", year = "Last 12 months", all = "All time"
        var id: String { rawValue }
        var days: Int? {
            switch self {
            case .month: 30
            case .year: 365
            case .all: nil
            }
        }
    }

    @Query(sort: \BodyMeasurement.date, order: .reverse) private var all: [BodyMeasurement]
    @State private var span: Span = .year
    /// Gorm (29 Dec): the entry form opens in place instead of sliding in as a new page: the
    /// value glides to the middle between - and +, the rest of the page fades into the form.
    @State private var form: Form?
    @State private var formShown = false

    private struct Form: Identifiable {
        let id = UUID()
        var entry: BodyMeasurement? = nil
        /// Opened from the big value (it travels); from a logged row it fades in.
        var fromValue = false
    }

    private var entries: [BodyMeasurement] { all.filter { matches($0, kind) } }

    private var pictureDays: Int {
        Set(entries.filter { !$0.progressPhotos.isEmpty }.map { Calendar.current.startOfDay(for: $0.date) }).count
    }

    private var chartPoints: [MeasurementChart.Point] {
        let from = span.days.flatMap { Calendar.current.date(byAdding: .day, value: -$0, to: .now) } ?? .distantPast
        return entries.filter { $0.date >= from }.reversed().map { .init(date: $0.date, value: $0.value) }
    }

    var body: some View {
        ZStack(alignment: .top) {
            page
                .allowsHitTesting(form == nil)
            if let form {
                MeasurementEntryView(kind: kind, unit: unit, entry: form.entry,
                                     fromValue: form.fromValue, shown: $formShown) {
                    self.form = nil
                }
                .id(form.id)
            }
        }
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(leading: { BackButton() }, trailing: { EmptyView() })
                .opacity(form == nil ? 1 : 0)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Button { form = Form(fromValue: true) } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Current \(kind.lowercased())").type(.mono(16))
                            Text(entries.first.map { dayText($0.date) } ?? "Nothing logged yet")
                                .type(.rounded(12))
                                .padding(.top, 8)
                            Text(entries.first.map { measureText($0.value, unit: unit) + unit } ?? "Add")
                                .type(.mono(64))
                                .padding(.top, 22)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Log a new entry")
                    // The form draws these itself, in the same place, while it's open.
                    .opacity(form?.fromValue == true ? 0 : 1)
                    .padding(.top, 28)

                    HStack(spacing: 0) {
                        Text(span.rawValue).type(.rounded(12))
                        Spacer(minLength: 8)
                        Menu {
                            Picker("Span", selection: $span) {
                                ForEach(Span.allCases) { Text($0.rawValue).tag($0) }
                            }
                        } label: {
                            IconView(.adjust, size: 24)
                                // 40 pt to tap, 24 pt drawn, still ending at the margin.
                                .frame(width: 40, height: 40)
                                .contentShape(Rectangle())
                        }
                        .padding(-8)
                        .accessibilityLabel("Change span")
                    }
                    .padding(.top, 52)
                    MeasurementChart(points: chartPoints)
                        .frame(height: 100)
                        .padding(.top, 24)
                    Hairline()
                        .padding(.horizontal, -Theme.margin)
                        .padding(.top, 19)

                    if kind == "Weight" {
                        NavigationLink {
                            ProgressCompareView()
                        } label: {
                            InfoRow(label: "Compare", value: "Progress",
                                    detail: pictureDays == 1 ? "1 day with pictures" : "\(pictureDays) days with pictures")
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 32)
                    }

                    if !entries.isEmpty {
                        Text("Logged data").type(.rounded(12)).padding(.top, 34)
                        LazyVStack(alignment: .leading, spacing: 20) {
                            ForEach(entries) { entry in
                                Button { form = Form(entry: entry) } label: { row(entry) }
                                    .buttonStyle(.plain)
                            }
                        }
                        .padding(.top, 20)
                    }
                }
                .padding(.bottom, 40)
            }
            .scrollFade()
            .opacity(formShown ? 0 : 1)
        }
        .padding(.horizontal, Theme.margin)
    }

    private func row(_ entry: BodyMeasurement) -> some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text(measureText(entry.value, unit: unit)).type(.mono(16))
                // Gorm (29 Dec): the Apple Health tag follows the date on the same line.
                Text(entry.date.werksDay + entry.healthTag).type(.rounded(12))
            }
            Spacer(minLength: 8)
            HStack(spacing: 16) {
                if !entry.notes.isEmpty { IconView(.comment, size: 24) }
                if !entry.progressPhotos.isEmpty { IconView(.image, size: 24) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// Accent line over the span, the scale (three values, Rounded 12) at the right.
struct MeasurementChart: View {
    struct Point {
        let date: Date
        let value: Double
    }

    let points: [Point]
    @State private var drawn: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            if points.count > 1, let lo0 = points.map(\.value).min(), let hi0 = points.map(\.value).max() {
                let lo = (lo0 / 5).rounded(.down) * 5
                let hi = max((hi0 / 5).rounded(.up) * 5, lo + 5)
                let plot = proxy.size.width - 40
                let t0 = points[0].date.timeIntervalSince1970
                let t1 = max(points[points.count - 1].date.timeIntervalSince1970, t0 + 1)
                let y: (Double) -> CGFloat = { proxy.size.height * (1 - CGFloat(($0 - lo) / (hi - lo))) }
                ZStack(alignment: .topLeading) {
                    Path { path in
                        for (i, point) in points.enumerated() {
                            let p = CGPoint(x: plot * CGFloat((point.date.timeIntervalSince1970 - t0) / (t1 - t0)),
                                            y: y(point.value))
                            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
                        }
                    }
                    .trim(from: 0, to: drawn)
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                    ForEach([hi, (hi + lo) / 2, lo], id: \.self) { value in
                        Text(value.formatted(.number.locale(.werks).precision(.fractionLength(0...1))))
                            .type(.rounded(12))
                            .foregroundStyle(Theme.secondaryInk)
                            .frame(width: 32, alignment: .trailing)
                            .position(x: proxy.size.width - 16, y: y(value))
                    }
                }
            } else {
                Text("Log a few days to see the line.")
                    .type(.rounded(12))
                    .foregroundStyle(Theme.secondaryInk)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear { draw() }
        .onChange(of: points.count) { draw() }
    }

    private func draw() {
        drawn = 0
        withAnimation(.timingCurve(0.3, 0.7, 0.3, 1, duration: 1).delay(0.15)) { drawn = 1 }
    }
}

// MARK: - Entry page

/// "11 Tracking 1 - Weight - Clicked ...": "Current weight" + day, the value between 56 pt − / +,
/// Notes ("How do you feel today?", comment icon), Progress picture tiles (weight only).
/// Save is on for a new entry (the same weight as last time counts too, Gorm 29 Dec); for a
/// logged one it stays dimmed until something changed. The pen changes the day; Cancel (or, for a logged entry, Delete entry)
/// under it as an outlined pill.
struct MeasurementEntryView: View {
    let kind: String
    let unit: String
    var entry: BodyMeasurement? = nil
    /// The value starts where the page showed it and glides to the middle.
    var fromValue = false
    /// Owned by the page, which fades out as this fades in.
    @Binding var shown: Bool
    var onClosed: () -> Void

    @Environment(\.modelContext) private var context
    @Query(sort: \BodyMeasurement.date, order: .reverse) private var all: [BodyMeasurement]
    @State private var value: Double = 0
    @State private var notes = ""
    @State private var original: (value: Double, notes: String) = (0, "")
    /// The entry's day. A new one is today until another is picked.
    @State private var day = Date.now
    @State private var dayChanged = false
    @State private var pickingDay = false
    @State private var asking = false
    @State private var loaded = false
    /// New pictures by pose, kept until Save.
    @State private var pending: [Photo.Pose: PhotoStore.Prepared] = [:]
    @State private var removed: Set<Photo.Pose> = []
    /// The tile whose source card is up.
    @State private var choosing: Photo.Pose?
    @State private var camera: Photo.Pose?
    @State private var pickerPose: Photo.Pose?
    @State private var pickerShown = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var deleting = false
    @FocusState private var notesFocused: Bool

    /// 0.1 kg for weights, 1 cm for height.
    private var step: Double { unit == "cm" ? 1 : 0.1 }
    private var start: Double { unit == "cm" ? 175 : kind == "Weight" ? 75 : 60 }
    private var withPictures: Bool { kind == "Weight" }

    private var changed: Bool {
        abs(value - original.value) > step / 2 || notes != original.notes || !pending.isEmpty || !removed.isEmpty
            || dayChanged
    }
    private var canSave: Bool { entry == nil || changed }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(leading: { IconButton(.arrowLeft, label: "Back") { leave() } }, trailing: { EmptyView() })
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Current \(kind.lowercased())").type(.mono(16)).padding(.top, 28)
                        .opacity(shown || fromValue ? 1 : 0)
                    Text(dayText(day) + (entry?.healthTag ?? "")).type(.rounded(12)).padding(.top, 8)
                        .opacity(shown ? 1 : 0)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture { if canMove { pickDay() } }
                        .overlay(alignment: .trailing) {
                            // One from Apple Health keeps the day it has there.
                            if canMove {
                                IconButton(.edit, glyph: 24, label: "Change date") { pickDay() }
                                    .padding(.trailing, -8)
                                    .offset(y: -6)
                                    .opacity(shown ? 1 : 0)
                            }
                        }

                    valueRow

                    VStack(alignment: .leading, spacing: 0) {
                    Text("Notes").type(.rounded(12)).padding(.top, 52)
                    HStack(alignment: .top, spacing: 8) {
                        TextField("", text: $notes,
                                  prompt: Text("How do you feel today?").foregroundStyle(Theme.secondaryInk),
                                  axis: .vertical)
                            .font(Theme.mono(16))
                            .lineLimit(1...4)
                            .focused($notesFocused)
                        IconButton(.commentAdd, size: 24, label: "Write a note") { notesFocused = true }
                    }
                    .padding(.top, 14)

                    if withPictures {
                        Text("Progress picture").type(.rounded(12)).padding(.top, 44)
                        HStack(spacing: 24) {
                            ForEach(Photo.Pose.allCases) { tile($0) }
                        }
                        .padding(.top, 16)
                    }
                    }
                    .opacity(shown ? 1 : 0)
                    .offset(y: shown ? 0 : 12)
                }
                .padding(.bottom, 32)
            }
            .scrollFade()
            .scrollDismissesKeyboard(.immediately)

            VStack(spacing: 8) {
                Button("Save") { save() }
                    .buttonStyle(PillButtonStyle(background: canSave ? Theme.ink : Theme.dimmedInk))
                    .disabled(!canSave)
                if entry != nil {
                    Button("Delete entry") { deleting = true }
                        .buttonStyle(PillButtonStyle.secondary)
                } else {
                    Button("Cancel") { close() }
                        .buttonStyle(PillButtonStyle.secondary)
                }
            }
            .padding(.bottom, Theme.bottomInset)
            .hiddenWhileTyping()
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 16)
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .ignoresSafeArea(.container, edges: .bottom)
        .overlay {
            if let pose = choosing {
                PictureSourceCard(title: "\(pose.title) picture", hasPicture: thumbnail(pose) != nil) {
                    choosing = nil
                    camera = pose
                } onLibrary: {
                    choosing = nil
                    pickerPose = pose
                    pickerShown = true
                } onRemove: {
                    choosing = nil
                    pending[pose] = nil
                    removed.insert(pose)
                } onClose: { choosing = nil }
            }
            if deleting, let entry {
                ConfirmCard(title: "Delete entry",
                            message: entry.fromHealth
                                ? "\(kind) from \(entry.date.werksDay) is removed from WERKS, with its note and pictures. It stays in Apple Health."
                                : "\(kind) from \(entry.date.werksDay) is deleted, with its note and pictures.",
                            action: "Delete", fromPill: true, accent: true) {
                    deleting = false
                    let store = context
                    // Gone only once the form has closed: it still reads the entry until then.
                    close {
                        DispatchQueue.main.async {
                            BodySync.shared.forget(entry)
                            store.delete(entry)
                            try? store.save()
                        }
                    }
                } onCancel: { deleting = false }
            }
            if pickingDay {
                DateCard(day: day, marked: loggedDays) { picked in
                    let calendar = Calendar.current
                    guard !calendar.isDate(picked, inSameDayAs: day) else { return }
                    if let entry, calendar.isDate(picked, inSameDayAs: entry.date) {
                        day = entry.date
                        dayChanged = false
                    } else if calendar.isDateInToday(picked) {
                        day = .now
                        dayChanged = entry != nil
                    } else {
                        // Noon: the same day also after a change of time zone.
                        day = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: picked) ?? picked
                        dayChanged = true
                    }
                } onClosed: { pickingDay = false }
            }
            if asking {
                SaveChangesCard(message: entry == nil
                                    ? "The changes to this entry aren’t saved yet."
                                    : "The changes to this \(kind.lowercased()) entry aren’t saved yet.") {
                    asking = false
                    save()
                } onDrop: {
                    asking = false
                    close()
                } onStay: { asking = false }
            }
        }
        .photosPicker(isPresented: $pickerShown, selection: $pickerItem, matching: .images)
        .onChange(of: pickerItem) { _, item in
            guard let item, let pose = pickerPose else { return }
            pickerItem = nil
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self) else { return }
                await add(data, as: pose)
            }
        }
        .fullScreenCover(item: $camera) { pose in
            ProgressCameraView(pose: pose, ghost: lastPicture(pose)) { data in
                Task { await add(data, as: pose) }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            value = entry?.value ?? all.first(where: { matches($0, kind) })?.value ?? start
            notes = entry?.notes ?? ""
            day = entry?.date ?? .now
            original = (value, notes)
            withAnimation(CardMotion.open) { shown = true }
        }
    }

    /// The value between 56 pt − / +. Closed, it stands where the page has it: at the margin,
    /// 2 pt higher, with its unit.
    private var valueRow: some View {
        ZStack {
            HStack(spacing: 0) {
                IconButton(.minus, size: 56, label: "Less") { change(-1) }
                Spacer(minLength: 0)
                IconButton(.plus, size: 56, label: "More") { change(1) }
            }
            .scaleEffect(x: shown ? 1 : 0.9, y: shown ? 1 : 0.6)
            .opacity(shown ? 1 : 0)
            Text(measureText(value, unit: unit))
                .type(.mono(64))
                .monospacedDigit()
                .contentTransition(.numericText())
                .overlay(alignment: .trailing) {
                    Text(unit).type(.mono(64))
                        .fixedSize()
                        .alignmentGuide(.trailing) { $0[.leading] }
                        .opacity(shown ? 0 : 1)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, alignment: shown || !fromValue ? .center : .leading)
                .opacity(shown || fromValue ? 1 : 0)
                .allowsHitTesting(false)
        }
        .frame(height: 56)
        .padding(.top, shown || !fromValue ? 28 : 26)
        .padding(.bottom, shown || !fromValue ? 0 : 2)
    }

    private var canMove: Bool { entry?.fromHealth != true }

    private var loggedDays: Set<Date> {
        Set(all.filter { matches($0, kind) }.map { Calendar.current.startOfDay(for: $0.date) })
    }

    private func pickDay() {
        notesFocused = false
        pickingDay = true
    }

    /// The back arrow: asks when something would be lost.
    private func leave() {
        notesFocused = false
        if changed { asking = true } else { close() }
    }

    /// Back to the page in place, then `then`.
    private func close(then: @escaping () -> Void = {}) {
        notesFocused = false
        withAnimation(CardMotion.shrink) { shown = false } completion: {
            onClosed()
            then()
        }
    }

    /// 104 pt square: dashed outline with the add-photo icon, or the picture with a camera badge.
    private func tile(_ pose: Photo.Pose) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { choosing = pose } label: {
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        if let image = thumbnail(pose) {
                            Image(uiImage: image).resizable().scaledToFill()
                        } else {
                            IconView(.addPhoto, size: 24)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(alignment: .bottomTrailing) {
                        if thumbnail(pose) != nil {
                            IconView(.photo, size: 24).foregroundStyle(Theme.paper).padding(6)
                        }
                    }
                    .overlay {
                        if thumbnail(pose) == nil {
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(Theme.dimmedInk, style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                        }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(pose.title) picture")
            Text(pose.title).type(.rounded(12))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func thumbnail(_ pose: Photo.Pose) -> UIImage? {
        if let new = pending[pose] { return UIImage(data: new.thumbnail) }
        guard !removed.contains(pose),
              let photo = entry?.progressPhotos.first(where: { $0.pose == pose }) else { return nil }
        return UIImage(data: photo.thumbnailData)
    }

    /// The newest earlier picture of this pose (the camera's ghost).
    private func lastPicture(_ pose: Photo.Pose) -> Photo? {
        all.lazy.filter { matches($0, kind) }
            .compactMap { $0.progressPhotos.first(where: { $0.pose == pose }) }
            .first
    }

    @MainActor
    private func add(_ data: Data, as pose: Photo.Pose) async {
        guard let prepared = try? await PhotoStore.prepare(data) else { return }
        withAnimation(.snappy) {
            pending[pose] = prepared
            removed.remove(pose)
        }
    }

    private func change(_ direction: Double) {
        withAnimation(.snappy) { value = max(0, ((value + direction * step) / step).rounded() * step) }
    }

    private func save() {
        let target: BodyMeasurement
        let newValue = entry == nil || abs(value - original.value) > step / 2 || dayChanged
        if let entry {
            entry.value = value
            entry.notes = notes
            if dayChanged { entry.date = day }
            target = entry
        } else {
            target = BodyMeasurement(date: dayChanged ? day : .now, kind: kind, value: value, unit: unit, notes: notes)
            context.insert(target)
        }
        let replaced = removed.union(pending.keys)
        let old = target.progressPhotos.filter { $0.pose.map(replaced.contains) ?? false }
        for photo in old { context.delete(photo) }
        for (pose, prepared) in pending {
            let photo = Photo(kind: .progress, image: prepared, pose: pose)
            context.insert(photo)
            photo.bodyEntry = target
        }
        try? context.save()
        if newValue { BodySync.shared.push(target, in: context) }
        close()
    }
}

// MARK: - Picture source card

/// "11 Tracking 1 - Weight - Add Picture": sage card, "FRONT PICTURE" with an X, a line on taking
/// comparable pictures, Take picture, Choose from Photos, then Remove picture (when there is
/// one) or Cancel, outlined.
struct PictureSourceCard: View {
    let title: String
    var message = "Same spot, same light, same distance each time makes the pictures easy to compare."
    let hasPicture: Bool
    var onCamera: () -> Void
    var onLibrary: () -> Void
    var onRemove: () -> Void
    var onClose: () -> Void

    @State private var shown = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.background.opacity(shown ? 0.7 : 0)
                .ignoresSafeArea()
                .onTapGesture { close(then: onClose) }
            PillCover(shown: shown)

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 0) {
                    Text(title.uppercased()).type(.mono(16)).padding(.top, 12)
                    Spacer(minLength: 8)
                    IconButton(.close, label: "Close") { close(then: onClose) }
                        .padding(.trailing, -12)
                }
                .buildIn(0, shown: shown)
                Text(message)
                    .font(Theme.rounded(16)).tracking(0.16)
                    .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
                    .buildIn(1, shown: shown)
                Button("Take picture") { close(then: onCamera) }
                    .buttonStyle(CardPillStyle())
                    .padding(.top, 32)
                    .buildIn(2, shown: shown)
                Button("Choose from Photos") { close(then: onLibrary) }
                    .buttonStyle(CardPillStyle())
                    .padding(.top, 8)
                    .buildIn(2, shown: shown)
                Button(hasPicture ? "Remove picture" : "Cancel") {
                    close(then: hasPicture ? onRemove : onClose)
                }
                .buttonStyle(CardPillStyle(foreground: Theme.ink, outlined: true))
                .padding(.top, 24)
                .buildIn(3, shown: shown)
            }
            .padding(.horizontal, 32)
            .padding(.top, 20)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.sage, in: RoundedRectangle(cornerRadius: 40))
            .cardOutline(cornerRadius: 40)
            .cardShadow(shown)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, Theme.bottomInset)
            .offset(y: shown ? 0 : 72)
            .scaleEffect(shown ? 1 : 0.96, anchor: .bottom)
            .opacity(shown ? 1 : 0)
        }
        .ignoresSafeArea(edges: .bottom)
        .onAppear { withAnimation(CardMotion.grow) { shown = true } }
    }

    private func close(then next: @escaping () -> Void) {
        withAnimation(CardMotion.close) { shown = false } completion: { next() }
    }
}

// MARK: - Progress compare

/// "11 Tracking 1 - Weight - Compare": "Progress" (Mono 32), Front / Side / Back tabs (Mono 16,
/// 1 pt line under the picked one), the two pictures full width with a 2 pt line to drag
/// (chevrons on it), then each side's day (tap to pick another) and weight in Mono 32.
struct ProgressCompareView: View {
    @Query(sort: \BodyMeasurement.date, order: .reverse) private var entries: [BodyMeasurement]
    @State private var pose: Photo.Pose = .front
    @State private var split: CGFloat = 0.36
    @State private var leftID: PersistentIdentifier?
    @State private var rightID: PersistentIdentifier?
    @State private var leftImage: UIImage?
    @State private var rightImage: UIImage?

    private struct Day: Identifiable {
        let entry: BodyMeasurement
        let photo: Photo
        var id: PersistentIdentifier { photo.persistentModelID }
    }

    /// Entries with a picture of this pose, newest first.
    private var days: [Day] {
        entries.compactMap { entry in
            entry.progressPhotos.first(where: { $0.pose == pose }).map { Day(entry: entry, photo: $0) }
        }
    }

    private var left: Day? { days.first(where: { $0.id == leftID }) ?? days.last }
    private var right: Day? { days.first(where: { $0.id == rightID }) ?? days.first }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                ScreenHeader(leading: { BackButton() }, trailing: { EmptyView() })
                Text("Progress").type(.mono(32)).padding(.top, 28)
                HStack(spacing: 32) {
                    ForEach(Photo.Pose.allCases) { item in
                        Button {
                            withAnimation(.snappy) {
                                pose = item
                                leftID = nil
                                rightID = nil
                            }
                        } label: {
                            Text(item.title).type(.mono(16))
                                .padding(.bottom, 5)
                                .overlay(alignment: .bottom) {
                                    Rectangle().fill(Theme.ink).frame(height: 1).opacity(pose == item ? 1 : 0)
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 24)
            }
            .padding(.horizontal, Theme.margin)

            pictures
                .frame(height: 460)
                .padding(.top, 16)

            Group {
                HStack(alignment: .top, spacing: 0) {
                    side(left, alignment: .leading) { leftID = $0 }
                    Spacer(minLength: 16)
                    side(right, alignment: .trailing) { rightID = $0 }
                }
                .padding(.top, 24)
                Text(days.isEmpty ? "Add pictures when you log your weight."
                                  : "Drag the line to compare. Tap a date to pick another day.")
                    .paragraph(.rounded(12))
                    .foregroundStyle(Theme.secondaryInk)
                    .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 14)
            }
            .padding(.horizontal, Theme.margin)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .task(id: left?.id) { leftImage = await Self.decode(left?.photo.imageData) }
        .task(id: right?.id) { rightImage = await Self.decode(right?.photo.imageData) }
    }

    private var pictures: some View {
        GeometryReader { proxy in
            let x = proxy.size.width * split
            ZStack(alignment: .topLeading) {
                picture(rightImage, fill: Theme.secondarySage)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                picture(leftImage, fill: Theme.sage)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .mask(alignment: .leading) { Rectangle().frame(width: days.isEmpty ? 0 : x) }
                if !days.isEmpty {
                    Rectangle().fill(Theme.ink)
                        .frame(width: 2, height: proxy.size.height)
                        .offset(x: x - 1)
                    HStack(spacing: 22) {
                        IconView(.chevronLeft, size: 24)
                        IconView(.chevronRight, size: 24)
                    }
                    .position(x: x, y: proxy.size.height / 2)
                }
                if days.isEmpty {
                    Text("No \(pose.rawValue) pictures yet")
                        .type(.rounded(16))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .clipped()
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                split = min(max(drag.location.x / proxy.size.width, 0.03), 0.97)
            })
        }
    }

    @ViewBuilder
    private func picture(_ image: UIImage?, fill: Color) -> some View {
        if let image {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            fill
        }
    }

    /// Day (Rounded 16, a menu of the days with pictures) and the weight that day (Mono 32).
    private func side(_ day: Day?, alignment: HorizontalAlignment,
                      pick: @escaping (PersistentIdentifier) -> Void) -> some View {
        VStack(alignment: alignment, spacing: 8) {
            Menu {
                ForEach(days) { option in
                    Button(dayLabel(option.entry.date)) { pick(option.id) }
                }
            } label: {
                Text(day.map { dayLabel($0.entry.date) } ?? "–").type(.rounded(16))
            }
            .disabled(days.count < 2)
            Text(day.map { measureText($0.entry.value, unit: $0.entry.unit) + $0.entry.unit } ?? " ")
                .type(.mono(32))
        }
    }

    private func dayLabel(_ date: Date) -> String {
        Calendar.current.isDateInToday(date) ? "Today" : date.werksShort
    }

    private static func decode(_ data: Data?) async -> UIImage? {
        guard let data else { return nil }
        return await Task.detached(priority: .userInitiated) { UIImage(data: data)?.preparingForDisplay() }.value
    }
}
