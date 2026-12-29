import SwiftUI
import SwiftData
import MapKit

// MARK: - Plate card

/// Bottom sage card from "Plates" in the logger: the bar drawn with one side's plates (height by
/// size), "20kg bar + 25 + 15 each side", and when the plates can't make the weight exactly,
/// the closest load under it with "Use 97.5kg". Done closes it.
struct PlateCard: View {
    let target: Double
    /// The weight to use (closest load), or nil to keep the stepper as it is.
    var onClose: (Double?) -> Void

    @State private var shown = false
    @State private var closing = false

    var body: some View {
        let load = PlateLoad.make(target: target)
        let exact = abs(load.total - target) < 0.001
        let underBar = target < load.bar
        ZStack(alignment: .bottom) {
            Theme.background.opacity(shown ? 0.7 : 0)
                .ignoresSafeArea()
                .onTapGesture { close(nil) }

            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        Text("PLATES").type(.mono(16))
                        Spacer(minLength: 8)
                        Text(target.oneDecimal + "kg").type(.mono(16))
                    }
                    .padding(.top, 32)
                    .buildIn(0, shown: shown)

                    BarDrawing(plates: load.perSide)
                        .frame(height: 120)
                        .padding(.top, 32)
                        .buildIn(1, shown: shown)

                    Group {
                        if underBar {
                            Text("Under the \(load.bar.clean)kg bar. Tap the bar weight to change it.")
                        } else if load.perSide.isEmpty {
                            Text("Just the \(load.bar.clean)kg bar.")
                        } else {
                            Text("\(load.bar.clean)kg bar + " + load.perSide.map(\.clean).joined(separator: " + ") + " each side")
                        }
                    }
                    .paragraph(.rounded(16))
                    .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 24)
                    .buildIn(2, shown: shown)

                    if !exact && !underBar {
                        VStack(alignment: .leading, spacing: 16) {
                            Text("Your plates can't make \(target.oneDecimal)kg. Closest under it is \(load.total.oneDecimal)kg.")
                                .paragraph(.rounded(12))
                                .foregroundStyle(Theme.accent)
                                .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                            Button("Use \(load.total.oneDecimal)kg") { close(load.total) }
                                .buttonStyle(CardPillStyle())
                        }
                        .padding(.top, 16)
                        .buildIn(3, shown: shown)
                    }
                    // Done inside the card, outlined (28 Dec export: secondary actions outlined, 32 pt to the bottom).
                    Button("Done") { close(nil) }
                        .buttonStyle(CardPillStyle(foreground: Theme.ink, outlined: true))
                        .padding(.top, !exact && !underBar ? 8 : 24)
                        .buildIn(4, shown: shown)
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(Theme.ink)
                .background(Theme.sage, in: RoundedRectangle(cornerRadius: 40))
                .cardOutline(cornerRadius: 40)
                .cardShadow(shown)
                .rise(shown, distance: 72)
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, Theme.bottomInset)
        }
        .ignoresSafeArea(edges: .bottom)
        .allowsHitTesting(!closing)
        .onAppear { withAnimation(CardMotion.open) { shown = true } }
    }

    private func close(_ value: Double?) {
        guard !closing else { return }
        closing = true
        withAnimation(.timingCurve(0.45, 0, 0.25, 1, duration: 0.3)) { shown = false } completion: {
            onClose(value)
        }
    }
}

/// One side of a loaded bar: the sleeve as a line, plates as rounded bars from the collar out,
/// height by weight (25 kg full height), each labelled under it.
private struct BarDrawing: View {
    let plates: [Double]

    var body: some View {
        GeometryReader { proxy in
            let h = proxy.size.height - 20
            HStack(alignment: .center, spacing: 3) {
                Rectangle().fill(Theme.ink).frame(width: 40, height: 6)
                Rectangle().fill(Theme.ink).frame(width: 6, height: 24)
                ForEach(Array(plates.enumerated()), id: \.offset) { _, plate in
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Theme.ink)
                            .frame(width: plate >= 5 ? 14 : 9, height: max(24, h * plateScale(plate)))
                        Text(plate.clean).type(.rounded(12)).fixedSize()
                    }
                    .frame(width: 22)
                }
                Rectangle().fill(Theme.ink).frame(height: 6).frame(maxWidth: .infinity)
            }
            .frame(maxHeight: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(plates.isEmpty ? "Empty bar" : "Each side: " + plates.map { "\($0.clean) kilos" }.joined(separator: ", "))
    }

    private func plateScale(_ kg: Double) -> CGFloat {
        switch kg {
        case 20...: 1
        case 15..<20: 0.85
        case 10..<15: 0.7
        case 5..<10: 0.5
        default: 0.32
        }
    }
}

// MARK: - Settings > Gym

/// Settings section: barbell weight, plates, and the weight steps new exercises start with.
/// Tap a row to step through its values (like Appearance).
/// Gyms (Gorm, 27 Dec) are optional: "Add a gym" gives a gym its own kit; with gyms saved they
/// are listed first and the rows below become the setup for workouts without a gym.
struct GymSection: View {
    @AppStorage(GymSettings.barKey) private var bar = 20.0
    @AppStorage(GymSettings.barbellStepKey) private var barbellStep = 2.5
    @AppStorage(GymSettings.dumbbellStepKey) private var dumbbellStep = 2.0
    @AppStorage(GymSettings.machineStepKey) private var machineStep = 5.0
    /// Read so the Plates row updates when coming back from the plate list.
    @AppStorage(GymSettings.platesKey) private var platesText = ""
    @AppStorage(GymSettings.collarKey) private var collar = 0.0
    @AppStorage(GymStore.listKey) private var gymsData = Data()
    @State private var addingGym = false

    var body: some View {
        let gyms = (try? JSONDecoder().decode([Gym].self, from: gymsData)) ?? []
        SettingsSection("Gym", top: 32) {
            VStack(alignment: .leading, spacing: 28) {
                ForEach(gyms) { gym in
                    NavigationLink {
                        GymEditView(id: gym.id)
                    } label: {
                        SettingsRowLabel(gym.name, icon: .arrowRight,
                                         note: gym.location == nil ? nil : "Picked when you're there", monoTitle: true)
                    }
                    .buttonStyle(.plain)
                }
                AddRow(title: gyms.isEmpty ? "Add a gym" : "Add another gym") { addingGym = true }
                if gyms.isEmpty {
                    Text("Optional. Train at more than one place? Each gym gets its own plates, steps and exercises.")
                        .type(.rounded(12))
                        .padding(.top, -16)
                } else {
                    Text("Without a gym").type(.rounded(12))
                }
                SettingsRow("Barbell", value: bar.clean + "kg", note: "Used by the plate calculator and warm-ups") {
                    bar = KitCycle.next(bar, [20, 15, 10])
                }
                NavigationLink {
                    PlatesView(target: .standard)
                } label: {
                    SettingsRowLabel("Plates", value: (platesText.isEmpty ? GymSettings.defaultPlates : GymSettings.defaultPlatesSetting)
                        .map(\.clean).joined(separator: ", "))
                }
                .buttonStyle(.plain)
                SettingsRow("Collars", value: KitCycle.collarText(collar),
                             note: "Clips weigh nothing; competition collars count") {
                    collar = KitCycle.next(collar, KitCycle.collars)
                }
                SettingsRow("Barbell step", value: barbellStep.clean + "kg") {
                    barbellStep = KitCycle.next(barbellStep, KitCycle.barbellSteps)
                }
                SettingsRow("Dumbbell step", value: dumbbellStep.clean + "kg") {
                    dumbbellStep = KitCycle.next(dumbbellStep, KitCycle.dumbbellSteps)
                }
                SettingsRow("Machine and cable step", value: machineStep.clean + "kg",
                            note: "Exercises follow these steps unless you set one on the exercise") {
                    machineStep = KitCycle.next(machineStep, KitCycle.machineSteps)
                }
            }
        }
        .navigationDestination(isPresented: $addingGym) { NearbyGymsView() }
    }
}

/// The values the kit rows step through.
enum KitCycle {
    static let bars: [Double] = [20, 15, 10]
    static let collars: [Double] = [0, 2.5, -1]
    static let barbellSteps: [Double] = [1, 1.25, 2, 2.5, 5]
    static let dumbbellSteps: [Double] = [1, 1.5, 2, 2.5, 5]
    static let machineSteps: [Double] = [1, 2.5, 5, 10]

    static func next(_ value: Double, _ options: [Double]) -> Double {
        let index = options.firstIndex(of: value) ?? -1
        return options[(index + 1) % options.count]
    }

    static func collarText(_ collar: Double) -> String {
        collar < 0 ? "None" : collar == 0 ? "Clips" : collar.clean + "kg each"
    }
}

/// One gym: its name (typed in place, Mono 32), kit, where it is and which exercises it lacks.
struct GymEditView: View {
    let id: UUID
    var isNew = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var gym: Gym?
    @State private var locating = false
    @State private var locationNote: String?
    @State private var confirmDelete = false
    @FocusState private var naming: Bool
    @Query private var allExercises: [Exercise]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(leading: { BackButton() }, trailing: { EmptyView() })
            if let gym = Binding($gym) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        TextField("Name", text: gym.name)
                            .font(Theme.mono(32))
                            .focused($naming)
                            .submitLabel(.done)
                            .autocorrectionDisabled()
                            .frame(height: 40)
                            .padding(.top, 23)
                        SettingsRow("Barbell", value: gym.wrappedValue.barKg.clean + "kg") {
                            gym.wrappedValue.barKg = KitCycle.next(gym.wrappedValue.barKg, KitCycle.bars)
                        }
                        NavigationLink {
                            PlatesView(target: .gym(id))
                        } label: {
                            SettingsRowLabel("Plates", value: gym.wrappedValue.plates.sorted(by: >).map(\.clean).joined(separator: ", "))
                        }
                        .buttonStyle(.plain)
                        SettingsRow("Collars", value: KitCycle.collarText(gym.wrappedValue.collar)) {
                            gym.wrappedValue.collar = KitCycle.next(gym.wrappedValue.collar, KitCycle.collars)
                        }
                        SettingsRow("Barbell step", value: gym.wrappedValue.barbellStep.clean + "kg") {
                            gym.wrappedValue.barbellStep = KitCycle.next(gym.wrappedValue.barbellStep, KitCycle.barbellSteps)
                        }
                        SettingsRow("Dumbbell step", value: gym.wrappedValue.dumbbellStep.clean + "kg") {
                            gym.wrappedValue.dumbbellStep = KitCycle.next(gym.wrappedValue.dumbbellStep, KitCycle.dumbbellSteps)
                        }
                        SettingsRow("Weight stacks step in", value: (gym.wrappedValue.machineLb ?? false) ? "lb" : "kg",
                                    note: (gym.wrappedValue.machineLb ?? false) ? "Weights still show in kg" : nil) {
                            gym.wrappedValue.machineLb = !(gym.wrappedValue.machineLb ?? false)
                        }
                        if gym.wrappedValue.machineLb ?? false {
                            SettingsRow("Machine and cable step", value: (gym.wrappedValue.lbStep ?? 5).clean + "lb") {
                                gym.wrappedValue.lbStep = KitCycle.next(gym.wrappedValue.lbStep ?? 5, [2.5, 5, 10, 15, 20])
                            }
                        } else {
                            SettingsRow("Machine and cable step", value: gym.wrappedValue.machineStep.clean + "kg") {
                                gym.wrappedValue.machineStep = KitCycle.next(gym.wrappedValue.machineStep, KitCycle.machineSteps)
                            }
                        }
                        NavigationLink {
                            GymEquipmentView(id: id)
                        } label: {
                            let count = gym.wrappedValue.equipment?.count ?? GymEquipment.allCases.count
                            SettingsRowLabel("Equipment",
                                             value: count == GymEquipment.allCases.count ? "Everything" : "\(count) of \(GymEquipment.allCases.count)",
                                             note: "What the gym has decides which exercises can be done here")
                        }
                        .buttonStyle(.plain)
                        NavigationLink {
                            GymExercisesView(id: id)
                        } label: {
                            let missing = allExercises.filter { gym.wrappedValue.isMissing($0.name) }.count
                            SettingsRowLabel("Exercises", value: missing == 0 ? "All possible" : "\(missing) not here",
                                             note: "Plan workouts swap what can't be done here")
                        }
                        .buttonStyle(.plain)
                        SettingsRow("Location",
                                    value: locating ? "Finding…" : gym.wrappedValue.location == nil ? "Set to here" : "Saved",
                                    note: locationNote ?? (gym.wrappedValue.location == nil
                                        ? "Optional. Tap while at the gym and it's picked for you on Start."
                                        : "Picked for you on Start when you're here. Tap to set again.")) {
                            setLocation()
                        }
                        // Sketch "3-location 1": Location is off for the app.
                        if GymLocator.shared.isDenied {
                            WarningCard(text: "Location is off for WERKS, so the app can't see when you arrive at \(gym.wrappedValue.name). You can still pick the gym when you start a workout.",
                                        action: "Turn on Location in Settings") {
                                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                            }
                        }
                        if gym.wrappedValue.location != nil {
                            SettingsRow("Forget location") {
                                gym.wrappedValue.latitude = nil
                                gym.wrappedValue.longitude = nil
                            }
                        }
                    }
                    .padding(.bottom, 40)
                }
                .scrollFade()
                // A bottom pill like the other delete actions (Gorm, 29 Dec); away while typing the name.
                if !naming {
                    Button("Delete gym") { confirmDelete = true }
                        .buttonStyle(PillButtonStyle.secondary)
                        .padding(.bottom, Theme.bottomInset)
                }
            }
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .ignoresSafeArea(.container, edges: .bottom)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            gym = GymStore.gym(id)
            if isNew { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { naming = true } }
        }
        // Plates and exercises are edited on their own pages: pick up their changes.
        .onChange(of: gym) { _, new in if let new { GymStore.save(new) } }
        .overlay {
            if confirmDelete {
                ConfirmCard(title: "Delete gym",
                            message: "\(gym?.name ?? "This gym") and its plates, steps and exercises are deleted. Workouts done there stay in History.",
                            action: "Delete", fromPill: true, accent: true) {
                    GymStore.delete(id)
                    gym = nil
                    dismiss()
                } onCancel: { confirmDelete = false }
            }
        }
    }

    private func setLocation() {
        locating = true
        Task {
            let here = await GymLocator.shared.locate(asking: true)
            locating = false
            if let here {
                gym?.latitude = here.coordinate.latitude
                gym?.longitude = here.coordinate.longitude
                locationNote = nil
            } else {
                locationNote = GymLocator.shared.isDenied ? nil : "Couldn't find where you are. Try again in a moment."
            }
        }
    }
}

/// Which exercises a gym has: every exercise A to Z, tap to mark it "not here".
struct GymExercisesView: View {
    let id: UUID
    @Query(sort: \Exercise.name) private var all: [Exercise]
    @State private var gym: Gym?
    @State private var query = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(leading: { BackButton() }, trailing: { EmptyView() })
            Text("Exercises").type(.mono(32)).padding(.top, 23)
            Text("Worked out from the gym's equipment. Tap one to change it by hand. Plan workouts here swap what can't be done for the closest one that can.")
                .paragraph(.rounded(12))
                .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
            TextField("Search", text: $query)
                .font(Theme.mono(16))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .frame(height: 48)
                .padding(.top, 12)
            Hairline()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(all.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }) { exercise in
                        let gone = gym?.isMissing(exercise.name) ?? false
                        let byHand = gym?.exercises[exercise.name]?.available != nil
                        let lacks = gym?.lacks(for: exercise.name) ?? []
                        Button { toggle(exercise.name) } label: {
                            HStack(spacing: 12) {
                                GroupDot(group: exercise.category?.name)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(exercise.name.uppercased()).type(.mono(16)).lineLimit(1)
                                        .opacity(gone ? 0.35 : 1)
                                    if byHand {
                                        Text(gone ? "Not here (set by hand)" : "Here (set by hand)").type(.rounded(12))
                                    } else if gone {
                                        Text("Needs " + lacks.map { $0.title.lowercased() }.joined(separator: ", ")).type(.rounded(12))
                                    }
                                }
                                Spacer(minLength: 8)
                                Text(gone ? "Not here" : "").type(.rounded(12)).foregroundStyle(Theme.accent)
                            }
                            .frame(minHeight: 48)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(gone ? "Not at this gym" : "At this gym")
                    }
                }
                .padding(.bottom, 40)
            }
            .scrollFade()
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { gym = GymStore.gym(id) }
    }

    /// Flips the exercise; back to "by equipment" when that already gives the new answer.
    private func toggle(_ name: String) {
        guard var current = gym else { return }
        let nowHere = current.isMissing(name)
        var entry = current.exercises[name] ?? GymExercise()
        let byEquipment = current.lacks(for: name).isEmpty
        entry.available = byEquipment == nowHere ? nil : nowHere
        current.exercises[name] = entry.isEmpty ? nil : entry
        gym = current
        GymStore.save(current)
    }
}

/// What a gym has: every kind of equipment, tap to say whether it's there (like Plates).
struct GymEquipmentView: View {
    let id: UUID
    @State private var have: Set<GymEquipment> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(leading: { BackButton() }, trailing: { EmptyView() })
            // Gorm's "22 Settings - Gym section 1 - Equipment" (29 Dec): text 225 pt wide, group names
            // and radios at x 32, names (Mono 16) at x 80, 48 pt rows; what isn't there is dimmed.
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Equipment").type(.mono(32)).padding(.top, 23)
                    Text("Tap what this gym has. Exercises that need something it doesn't have are swapped in planned workouts.")
                        .paragraph(.rounded(12))
                        .frame(maxWidth: 240, alignment: .leading)
                        .padding(.top, 7)
                    ForEach(GymEquipment.Group.allCases) { group in
                        Text(group.rawValue).type(.rounded(12))
                            .padding(.leading, 16)
                            .padding(.top, group == GymEquipment.Group.allCases.first ? 42 : 19)
                            .padding(.bottom, 13)
                        ForEach(group.items) { item in
                            let on = have.contains(item)
                            Button { toggle(item) } label: {
                                HStack(spacing: 24) {
                                    RadioDot(on: on)
                                    Text(item.title).type(.mono(16))
                                        .foregroundStyle(on ? Theme.ink : Theme.secondaryInk)
                                    Spacer(minLength: 0)
                                }
                                .padding(.leading, 16)
                                .frame(height: 48)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                }
                .padding(.bottom, 40)
            }
            .scrollFade()
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { have = GymStore.gym(id)?.equipment ?? Set(GymEquipment.allCases) }
    }

    private func toggle(_ item: GymEquipment) {
        if have.contains(item) { have.remove(item) } else { have.insert(item) }
        guard var gym = GymStore.gym(id) else { return }
        gym.equipment = have.count == GymEquipment.allCases.count ? nil : have
        GymStore.save(gym)
    }
}

/// Which plates the list edits.
enum PlatesTarget: Hashable {
    /// The gym of the workout in progress, else the setup without a gym (from the logger).
    case current
    /// The setup without a gym (Settings).
    case standard
    case gym(UUID)
}

/// Settings > Gym > Plates (Gorm, 29 Dec): every plate size, tap to say whether the gym has it,
/// and how many with − / +. An empty amount puts no limit on the plate calculator.
struct PlatesView: View {
    var target: PlatesTarget = .current
    @State private var have: Set<Double> = []
    @State private var counts: [Double: Int] = [:]

    /// The sizes on offer, plus any the gym already has that aren't offered any more.
    private var sizes: [Double] {
        Set(GymSettings.allPlates).union(have).sorted(by: >)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(leading: { BackButton() }, trailing: { EmptyView() })
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Plates").type(.mono(32)).padding(.top, 23)
                    Text("Select the plates available. Leave an amount empty and the plate calculator won't limit it.")
                        .paragraph(.rounded(12))
                        .frame(maxWidth: 240, alignment: .leading)
                        .padding(.top, 7)
                        .padding(.bottom, 26)
                    ForEach(sizes, id: \.self) { plate in
                        row(plate)
                    }
                }
                .padding(.bottom, 40)
            }
            .scrollFade()
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onAppear(perform: load)
    }

    /// 56 pt rows: radio at x 32, Mono 24 weight at x 80; on ticked plates − at x 237, the amount
    /// right-aligned at x 313 and + at x 337 (24 pt icons in 40 pt targets).
    private func row(_ plate: Double) -> some View {
        let on = have.contains(plate)
        let count = counts[plate]
        return HStack(spacing: 0) {
            Button {
                if on { have.remove(plate) } else { have.insert(plate) }
                save()
            } label: {
                HStack(spacing: 24) {
                    RadioDot(on: on)
                    Text(plate.clean + "kg").type(.mono(24))
                        .foregroundStyle(on ? Theme.ink : Theme.secondaryInk)
                    Spacer(minLength: 0)
                }
                .frame(height: 56)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
            if on {
                IconButton(.minus, glyph: 24, label: "Fewer \(plate.clean) kg plates") { change(plate, by: -1) }
                    .opacity(count == nil ? 0.3 : 1)
                    .disabled(count == nil)
                Text(count.map { "\($0)" } ?? "").type(.mono(24))
                    .contentTransition(.numericText())
                    .frame(width: 44, alignment: .trailing)
                    .accessibilityLabel(count.map { "\($0) plates" } ?? "No limit")
                IconButton(.plus, glyph: 24, label: "More \(plate.clean) kg plates") { change(plate, by: 1) }
                    .padding(.leading, 16)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
    }

    /// From empty the first + gives a pair; − below 1 empties it again.
    private func change(_ plate: Double, by step: Int) {
        let now = counts[plate] ?? 0
        let next = step > 0 ? (now == 0 ? 2 : min(20, now + 1)) : now - 1
        withAnimation(.snappy) { counts[plate] = next > 0 ? next : nil }
        save()
    }

    private func load() {
        switch target {
        case .current:
            have = Set(GymSettings.plates)
            counts = GymSettings.plateCounts
        case .standard:
            have = Set(GymSettings.defaultPlatesSetting)
            counts = GymSettings.defaultPlateCounts
        case .gym(let id):
            let gym = GymStore.gym(id)
            have = Set(gym?.plates ?? GymSettings.defaultPlates)
            counts = GymSettings.counts(from: gym?.plateCounts ?? "")
        }
    }

    private func save() {
        let plates = have.sorted(by: >)
        switch target {
        case .current:
            GymSettings.plates = plates
            GymSettings.plateCounts = counts
        case .standard:
            GymSettings.setDefaultPlates(plates)
            GymSettings.defaultPlateCounts = counts
        case .gym(let id):
            guard var gym = GymStore.gym(id) else { return }
            gym.plates = plates
            gym.plateCounts = GymSettings.text(from: counts)
            GymStore.save(gym)
        }
    }
}

/// "Add a gym": the gyms around you from Apple Maps (fitness centres within 3 km, nearest first),
/// further away on request, or found by name or town with the search icon (Gorm, 29 Dec: you might
/// be at home setting it up). Pick one and it's saved with its name and its own place, not the
/// phone's; or name one yourself.
struct NearbyGymsView: View {
    struct Place: Identifiable {
        let name: String
        let address: String
        let location: CLLocation
        /// nil when the phone's own place isn't known.
        let meters: Double?
        /// About 100 m of rounding: the two kinds of search place the same gym slightly apart.
        var id: String { String(format: "%@|%.3f|%.3f", name, location.coordinate.latitude, location.coordinate.longitude) }
    }

    @Environment(\.dismiss) private var dismiss
    @State private var places: [Place] = []
    @State private var state: LoadState = .loading
    @State private var named: UUID?
    @State private var here: CLLocation?
    /// How far the nearby list reaches: an index into `reaches`.
    @State private var reach = 0
    @State private var searching = false
    @State private var query = ""
    @State private var found: [Place] = []
    @State private var searchState: SearchState = .idle
    @FocusState private var searchFocused: Bool

    enum LoadState { case loading, done, noLocation, failed }
    enum SearchState { case idle, loading, done, failed }
    private static let reaches: [CLLocationDistance] = [3000, 10_000, 25_000]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if searching {
                // The same search header as on Exercises.
                ScreenHeader(leading: {
                    HStack(spacing: 8) {
                        IconView(.search, size: 40)
                        TextField("Gym name or town", text: $query)
                            .font(Theme.mono(16))
                            .autocorrectionDisabled()
                            .submitLabel(.search)
                            .focused($searchFocused)
                            .onAppear { searchFocused = true }
                    }
                }, trailing: {
                    HStack(spacing: 8) {
                        Rectangle().fill(Theme.ink).frame(width: 0.5, height: 40)
                        IconButton(.close, label: "Close search") {
                            searchFocused = false
                            withAnimation(CardMotion.open) { searching = false }
                            query = ""
                        }
                    }
                })
                results
            } else {
                ScreenHeader(leading: { BackButton() }, trailing: { EmptyView() })
                nearby
            }
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $named) { id in GymEditView(id: id, isNew: true) }
        .task(id: reach) { await lookNearby() }
        .task(id: query) { await lookUp() }
    }

    // MARK: Nearby

    private var nearby: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Sketch "22 Settings - Gym section 1 - Location Not Added": search beside the title.
            HStack(spacing: 0) {
                Text("Add a gym").type(.mono(32))
                Spacer(minLength: 8)
                IconButton(.search, label: "Search for a gym") {
                    withAnimation(CardMotion.open) { searching = true }
                }
            }
            .padding(.top, 19)
            Text(subtitle)
                .paragraph(.rounded(12))
                .padding(.top, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(places) { row($0) }
                    VStack(alignment: .leading, spacing: 24) {
                        if state == .failed {
                            searchRow("Try again") { Task { await lookNearby() } }
                        } else if state == .done, reach < Self.reaches.count - 1 {
                            searchRow("Look further away") { reach += 1 }
                        }
                        // Home gym (Gorm, 27 Dec): no machines or cables; saved where you are now.
                        AddRow(title: "Home gym") { addHome() }
                        AddRow(title: "Name it myself") { nameIt() }
                    }
                    .padding(.top, 24)
                }
                .padding(.bottom, 40)
            }
            .scrollFade()
        }
    }

    /// As AddRow, with a magnifier.
    private func searchRow(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                IconView(.search, size: 16)
                Text(title).type(.rounded(12))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var subtitle: String {
        let km = Int(Self.reaches[reach] / 1000)
        return switch state {
        case .loading: "Looking for gyms within \(km) km…"
        case .done: places.isEmpty ? "No gyms found within \(km) km. Look further away, or search by name or town."
                                   : "Gyms within \(km) km from Apple Maps. Tap yours."
        case .noLocation: "Search for your gym by name or town. Allow location to see the gyms near you."
        case .failed: "Couldn't look up gyms right now. Try again, or name it yourself below."
        }
    }

    private func lookNearby() async {
        state = .loading
        if here == nil { here = await GymLocator.shared.locate(asking: true) }
        guard let here else { state = .noLocation; return }
        let radius = Self.reaches[reach]
        do {
            let items: [MKMapItem]
            if reach == 0 {
                let request = MKLocalPointsOfInterestRequest(center: here.coordinate, radius: radius)
                request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.fitnessCenter])
                items = try await MKLocalSearch(request: request).start().mapItems
            } else {
                // Wider than the nearby request is meant for: a search for gyms in the area.
                let request = Self.request("gym", around: here, meters: radius * 2)
                items = try await MKLocalSearch(request: request).start().mapItems
            }
            guard !Task.isCancelled else { return }
            // What was found closer by stays in the list.
            places = Self.unique(places + items.compactMap { place($0) })
                .filter { ($0.meters ?? 0) <= radius }
                .sorted { ($0.meters ?? 0) < ($1.meters ?? 0) }
            state = .done
        } catch {
            guard !Task.isCancelled else { return }
            state = .failed
        }
    }

    // MARK: Search

    @ViewBuilder
    private var results: some View {
        let text = query.trimmingCharacters(in: .whitespaces)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if text.isEmpty {
                    Text("Search by gym name or town. You don't need to be there.")
                        .paragraph(.rounded(12))
                        .padding(.top, 24)
                } else if !found.isEmpty {
                    ForEach(found) { row($0) }
                } else if searchState == .failed || searchState == .done {
                    Text(searchState == .failed ? "Couldn't search right now. Check your connection and try again."
                                                : "No gym matches “\(text)”.")
                        .paragraph(.rounded(16))
                        .opacity(0.6)
                        .padding(.top, 24)
                    AddRow(title: "Name it myself") { nameIt() }
                        .padding(.top, 32)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 40)
        }
        .scrollDismissesKeyboard(.immediately)
        .scrollFade()
    }

    /// Runs again for every change to the text, half a second after the last letter.
    private func lookUp() async {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { found = []; searchState = .idle; return }
        searchState = .loading
        try? await Task.sleep(for: .milliseconds(500))
        guard !Task.isCancelled else { return }
        // As typed finds a gym's name; with "gym" in front a town gives the gyms there.
        async let byName = Self.items(Self.request(text, around: here, meters: 100_000))
        async let byTown = Self.items(Self.request("gym \(text)", around: here, meters: 100_000))
        let (names, towns) = await (byName, byTown)
        guard !Task.isCancelled else { return }
        found = Self.unique(((names ?? []) + (towns ?? [])).compactMap { place($0) })
        searchState = names == nil && towns == nil ? .failed : .done
    }

    /// Gyms only. The area is a hint, not a limit: a gym in another town is found too.
    private static func request(_ text: String, around here: CLLocation?, meters: CLLocationDistance) -> MKLocalSearch.Request {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        request.resultTypes = .pointOfInterest
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.fitnessCenter])
        if let here {
            request.region = MKCoordinateRegion(center: here.coordinate, latitudinalMeters: meters, longitudinalMeters: meters)
        }
        return request
    }

    /// nil when the search failed; nothing found is an empty list.
    private static func items(_ request: MKLocalSearch.Request) async -> [MKMapItem]? {
        do {
            return try await MKLocalSearch(request: request).start().mapItems
        } catch let error as MKError where error.code == .placemarkNotFound {
            return []
        } catch {
            return nil
        }
    }

    // MARK: Places

    private func place(_ item: MKMapItem) -> Place? {
        guard let name = item.name else { return nil }
        let mark = item.placemark
        let location = mark.location ?? CLLocation(latitude: mark.coordinate.latitude, longitude: mark.coordinate.longitude)
        let street = [mark.thoroughfare, mark.subThoroughfare].compactMap { $0 }.joined(separator: " ")
        let address = [street, mark.locality ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
        return Place(name: name, address: address, location: location, meters: here.map { location.distance(from: $0) })
    }

    private static func unique(_ list: [Place]) -> [Place] {
        var seen = Set<String>()
        return list.filter { seen.insert($0.id).inserted }
    }

    /// Name (Mono 16) with the distance, the address under it.
    private func row(_ place: Place) -> some View {
        Button { add(place.name, at: place.location) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(place.name).font(Theme.mono(16)).lineLimit(2).multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    if let meters = place.meters { Text(Self.distance(meters)).type(.rounded(12)) }
                }
                if !place.address.isEmpty { Text(place.address).type(.rounded(12)).lineLimit(1) }
            }
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { Hairline() }
        }
        .buttonStyle(.plain)
    }

    private func nameIt() {
        let gym = Gym.new(named: "Gym \(GymStore.gyms.count + 1)")
        GymStore.save(gym)
        named = gym.id
    }

    /// Saved where the gym is on the map, wherever the phone is.
    private func add(_ name: String, at location: CLLocation) {
        var gym = Gym.new(named: name)
        gym.latitude = location.coordinate.latitude
        gym.longitude = location.coordinate.longitude
        GymStore.save(gym)
        dismiss()
    }

    private func addHome() {
        var gym = Gym.new(named: "Home")
        gym.equipment = GymEquipment.home
        gym.latitude = here?.coordinate.latitude
        gym.longitude = here?.coordinate.longitude
        GymStore.save(gym)
        named = gym.id
    }

    static func distance(_ meters: Double) -> String {
        meters < 1000 ? "\(Int((meters / 10).rounded()) * 10) m" : String(format: "%.1f km", locale: Locale.werks, meters / 1000)
    }
}


/// Sketch "3-location 1": Accent card, radius 20, warning icon and Rounded 12 text in Base A,
/// with a tappable last line that fixes it (e.g. opens Settings).
struct WarningCard: View {
    let text: String
    var action: String? = nil
    var onAction: () -> Void = {}

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            IconView(.warning, size: 40)
            VStack(alignment: .leading, spacing: 8) {
                Text(text).paragraph(.rounded(12)).lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                if let action {
                    Button(action) { onAction() }.type(.rounded(12)).buttonStyle(.plain)
                }
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Theme.paper)
        .background(Theme.accent, in: RoundedRectangle(cornerRadius: 20))
    }
}

/// Radio from the Plates sketch: 24 pt; on = ink disc with an 8 pt hole, off = 1 pt ring.
struct RadioDot: View {
    var on: Bool
    var body: some View {
        ZStack {
            if on {
                Circle().fill(Theme.ink)
                Circle().fill(Theme.background).frame(width: 8, height: 8)
            } else {
                Circle().strokeBorder(Theme.ink, lineWidth: 1)
            }
        }
        .frame(width: 24, height: 24)
        .animation(.easeOut(duration: 0.15), value: on)
    }
}
