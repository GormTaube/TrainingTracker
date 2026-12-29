import SwiftUI
import SwiftData
import PhotosUI
import UIKit

// Machine settings (Gorm's 28 Dec export, "14 Workout - Active - Excersise Machine Setting" and
// "06 Exercise detail 3 - Machine Settings"): saved from a set's note, shown as a sage banner the
// next time the exercise is logged at that gym, and kept on the exercise page.

// MARK: - Note card with a picture

/// Sage card in the middle of the page: title + X, a text box with a picture tile beside it,
/// optionally the "Machine setting" radio row, then the pills. With the keyboard up it centres
/// in the space above it.
struct NotePictureCard: View {
    enum PictureChange {
        case keep, remove, new(PhotoStore.Prepared)
    }

    let title: String
    let placeholder: String
    var action = "Save"
    /// Outlined Cancel under the main pill ("Machine Setting - Image Clicked-1").
    var showsCancel = false
    /// The line under "Machine setting"; nil hides the row.
    var settingNote: String? = nil
    let text: String
    let thumbnail: Data?
    var isSetting = false
    var onSave: (String, PictureChange, Bool) -> Void
    var onClosed: () -> Void

    @State private var draft = ""
    @State private var setting = false
    @State private var change: PictureChange = .keep
    @State private var image: UIImage?
    @State private var shown = false
    @State private var choosing = false
    @State private var cameraShown = false
    @State private var pickerShown = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var keyboard = KeyboardWatch.shared
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            Theme.background.opacity(shown || choosing ? 0.7 : 0)
                // A stray tap doesn't throw away what was written: it only puts the keyboard down.
                .onTapGesture { if untouched { close() } else { focused = false } }

            VStack(spacing: 0) {
                Spacer(minLength: Theme.safeTop)
                card
                Spacer(minLength: 16)
            }
            .padding(.bottom, keyboard.height)
            .animation(.easeOut(duration: 0.25), value: keyboard.height)

            if choosing {
                PictureSourceCard(title: "Picture",
                                  message: "Get the seat, pin and pads in the picture, so the setup is easy to repeat.",
                                  hasPicture: image != nil) {
                    choosing = false
                    cameraShown = true
                    show()
                } onLibrary: {
                    choosing = false
                    pickerShown = true
                    show()
                } onRemove: {
                    choosing = false
                    image = nil
                    change = .remove
                    show()
                } onClose: {
                    choosing = false
                    show()
                }
            }
        }
        // The card places itself from the keyboard's height, whatever the page behind does.
        .ignoresSafeArea()
        .photosPicker(isPresented: $pickerShown, selection: $pickerItem, matching: .images)
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            pickerItem = nil
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self) else { return }
                await use(data)
            }
        }
        .fullScreenCover(isPresented: $cameraShown) {
            SystemCamera { data in Task { await use(data) } }
                .ignoresSafeArea()
        }
        .onAppear {
            draft = text
            setting = isSetting
            image = thumbnail.flatMap(UIImage.init(data:))
            show()
            focused = true
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text(title.uppercased()).type(.mono(16)).truncationMode(.tail)
                Spacer(minLength: 8)
                IconButton(.close, label: "Close") { close() }
                    .padding(.trailing, -12)
            }
            .frame(height: 16)
            .buildIn(0, shown: shown)

            HStack(spacing: 8) {
                TextField("", text: $draft,
                          prompt: Text(placeholder).foregroundStyle(Theme.ink.opacity(0.4)), axis: .vertical)
                    .lineLimit(3...)
                    .font(Theme.rounded(16)).tracking(0.16)
                    .tint(Theme.accent)
                    .focused($focused)
                    .padding(16)
                    .frame(height: 91, alignment: .topLeading)
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.ink, lineWidth: 1))
                tile
            }
            .padding(.top, 36)
            .buildIn(1, shown: shown)

            if let settingNote {
                Button { setting.toggle() } label: {
                    HStack(spacing: 8) {
                        RadioDot(on: setting)
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Machine setting").type(.mono(16))
                            Text(settingNote).paragraph(.rounded(12))
                                .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(setting ? .isSelected : [])
                .padding(.top, 24)
                .buildIn(2, shown: shown)
            }

            Button(action) { save() }
                .buttonStyle(CardPillStyle())
                .padding(.top, 24)
                .buildIn(3, shown: shown)
            if showsCancel {
                Button("Cancel") { close() }
                    .buttonStyle(CardPillStyle(foreground: Theme.ink, outlined: true))
                    .padding(.top, 8)
                    .buildIn(4, shown: shown)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Theme.ink)
        .background(Theme.sage, in: RoundedRectangle(cornerRadius: 40))
        .cardOutline(cornerRadius: 40)
        .cardShadow(shown)
        .scaleEffect(shown ? 1 : 0.94, anchor: .top)
        .offset(y: shown ? 0 : 24)
        .opacity(shown ? 1 : 0)
        .padding(.horizontal, Theme.margin)
    }

    /// 59 x 91: dashed with the add-photo icon, or the picture with a camera badge.
    private var tile: some View {
        Button {
            focused = false
            withAnimation(CardMotion.close) { shown = false } completion: { choosing = true }
        } label: {
            Color.clear
                .frame(width: 59, height: 91)
                .overlay {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        IconView(.addPhoto, size: 24)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(alignment: .bottomTrailing) {
                    if image != nil { IconView(.photo, size: 24).foregroundStyle(Theme.paper).padding(6) }
                }
                .overlay {
                    if image == nil {
                        RoundedRectangle(cornerRadius: 16)
                            .strokeBorder(Theme.dimmedInk, style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                    } else {
                        RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.paper, lineWidth: 1)
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(image == nil ? "Add picture" : "Change picture")
    }

    @MainActor
    private func use(_ data: Data) async {
        guard let prepared = try? await PhotoStore.prepare(data) else { return }
        withAnimation(.snappy) {
            change = .new(prepared)
            image = UIImage(data: prepared.thumbnail)
        }
    }

    private func save() {
        onSave(draft.trimmingCharacters(in: .whitespacesAndNewlines), change, setting)
        close()
    }

    private var untouched: Bool {
        guard case .keep = change else { return false }
        return draft == text && setting == isSetting
    }

    private func show() { withAnimation(CardMotion.open) { shown = true } }

    private func close() {
        focused = false
        withAnimation(CardMotion.close) { shown = false } completion: { onClosed() }
    }
}

/// The system camera, for note and machine pictures (progress pictures have their own).
struct SystemCamera: UIViewControllerRepresentable {
    var onPicture: (Data) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        // The Simulator has no camera: the photo library stands in.
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onPicture: onPicture, dismiss: { dismiss() })
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onPicture: (Data) -> Void
        let dismiss: () -> Void

        init(onPicture: @escaping (Data) -> Void, dismiss: @escaping () -> Void) {
            self.onPicture = onPicture
            self.dismiss = dismiss
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage, let data = image.jpegData(compressionQuality: 0.95) {
                onPicture(data)
            }
            dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { dismiss() }
    }
}

// MARK: - Logger banner

/// "Machine Setting - Image" / "- No Image": 80 pt sage strip under the header line, pushing the
/// page down. Tap to open.
struct MachineSettingBanner: View {
    let setting: MachineSetting
    /// One line, 56 pt, when the logger is short of room.
    var slim = false
    var onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            MachineSettingStrip(setting: setting, slim: slim)
                .background(Theme.sage, in: RoundedRectangle(cornerRadius: 16))
                .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the machine setting")
    }
}

/// The closed strip's content (also the first frame of the open card).
private struct MachineSettingStrip: View {
    let setting: MachineSetting
    var slim = false
    var showsChevron = true
    private var height: CGFloat { slim ? 56 : 80 }

    var body: some View {
        // The text keeps its place when the strip slims down; only the picture shrinks.
        HStack(alignment: .top, spacing: slim ? 20 : 12) {
            if let image = setting.thumbnail {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: slim ? 40 : 48, height: slim ? 40 : 48)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.paper, lineWidth: 1))
            }
            VStack(alignment: .leading, spacing: slim ? 4 : 8) {
                Text(setting.title).type(.rounded(12))
                Text(setting.shownText).type(.mono(16)).lineLimit(slim ? 1 : 2).truncationMode(.tail)
            }
            .padding(.top, slim ? 4 : 0)
            Spacer(minLength: 0)
            IconView(.chevronDown, size: 24)
                .padding(.top, slim ? 8 : 4)
                .opacity(showsChevron ? 1 : 0)
        }
        .padding(.vertical, slim ? 8 : 16)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
    }
}

/// "Machine Setting - Image Clicked": the strip opens downwards into a card with the whole text,
/// the picture, Edit and Don't show again. The picture grows out of its thumbnail.
struct MachineSettingCard: View {
    let setting: MachineSetting
    /// The banner it opens from is the slim one.
    var slim = false
    var onEdit: () -> Void
    var onHide: () -> Void
    var onClosed: () -> Void

    @State private var shown = false

    var body: some View {
        ZStack(alignment: .top) {
            Theme.background.opacity(shown ? 0.7 : 0)
                .ignoresSafeArea()
                .onTapGesture { close(then: onClosed) }

            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(setting.title).type(.rounded(12))
                    Text(setting.shownText).paragraph(.mono(16))
                        .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.trailing, 32)
                .contentShape(Rectangle())
                .onTapGesture { close(then: onClosed) }
                .opacity(shown ? 1 : 0)

                if let image = setting.fullImage {
                    Color.clear
                        .aspectRatio(1, contentMode: .fit)
                        .overlay { GeometryReader { g in picture(image, g) } }
                        .padding(.top, 24)
                }

                Button("Edit") { close(then: onEdit) }
                    .buttonStyle(CardPillStyle())
                    .padding(.top, setting.photo == nil ? 24 : 16)
                    .buildIn(1, shown: shown)
                Button("Don’t show again") { close(then: onHide) }
                    .buttonStyle(CardPillStyle(foreground: Theme.ink, outlined: true))
                    .padding(.top, 8)
                    .buildIn(2, shown: shown)
            }
            .padding(32)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .topLeading) {
                MachineSettingStrip(setting: setting, slim: slim, showsChevron: false)
                    .opacity(shown ? 0 : 1)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .topTrailing) {
                Button { close(then: onClosed) } label: {
                    IconView(.chevronDown, size: 24)
                        .rotationEffect(.degrees(shown ? 180 : 0))
                        .frame(width: 40, height: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
                .padding(.trailing, 8)
                .padding(.top, slim && !shown ? 8 : 12)
            }
            .background(Theme.sage)
            .coordinateSpace(name: "machineCard")
            .mask(alignment: .top) {
                GeometryReader { g in
                    RoundedRectangle(cornerRadius: 16)
                        .frame(height: shown ? g.size.height : (slim ? 56 : 80))
                }
            }
            .cardOutline(cornerRadius: 16, shown: shown)
            .cardShadow(shown)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, Theme.margin)
            .padding(.top, 128 - Theme.safeTop)
        }
        .onAppear { withAnimation(CardMotion.grow) { shown = true } }
    }

    /// Full size in its place; closed, it sits exactly on the strip's thumbnail.
    private func picture(_ image: UIImage, _ g: GeometryProxy) -> some View {
        let place = g.frame(in: .named("machineCard"))
        let side = shown ? g.size.width : (slim ? 40 : 48)
        let inset: CGFloat = slim ? 8 : 16
        return Image(uiImage: image).resizable().scaledToFill()
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: shown ? 16 : 8))
            .overlay(RoundedRectangle(cornerRadius: shown ? 16 : 8).strokeBorder(Theme.paper, lineWidth: 1))
            .offset(x: shown ? 0 : 16 - place.minX, y: shown ? 0 : inset - place.minY)
    }

    private func close(then next: @escaping () -> Void) {
        withAnimation(CardMotion.shrink) { shown = false } completion: { next() }
    }
}

/// The card behind Edit: same text box and picture tile, "MACHINE SETTING, CITY GYM".
struct MachineSettingEditCard: View {
    let setting: MachineSetting
    var onClosed: () -> Void
    @Environment(\.modelContext) private var context

    var body: some View {
        NotePictureCard(title: setting.title, placeholder: "Seat, pin, pads, grip",
                        showsCancel: true,
                        text: setting.text, thumbnail: setting.photo?.thumbnailData) { text, change, _ in
            setting.update(text: text, picture: change, in: context)
            try? context.save()
        } onClosed: { onClosed() }
    }
}

// MARK: - Exercise page

/// "Machine Settings - If Multiple": every gym's setting for the exercise, under one switch for
/// the logger's banner (Gorm, 29 Dec: here, not on each setting).
struct MachineSettingsView: View {
    @Bindable var exercise: Exercise
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(leading: { BackButton() }, trailing: { EmptyView() })
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Machine settings").type(.mono(32)).padding(.top, 23)
                    Toggle(isOn: $exercise.showsMachineSetting) {
                        Text("Show in logger").type(.rounded(16))
                    }
                    .toggleStyle(WerksToggleStyle())
                    .padding(.top, 32)
                    Text("Saved settings").type(.rounded(12)).padding(.top, 32)
                    VStack(spacing: 16) {
                        ForEach(exercise.savedSettings) { setting in
                            NavigationLink { MachineSettingView(setting: setting) } label: { row(setting) }
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(.top, 12)
                }
                .padding(.bottom, 32)
            }
            .scrollFade()
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: exercise.showsMachineSetting) { try? context.save() }
        // The last one was deleted: back to the exercise.
        .onChange(of: exercise.machineSettings.isEmpty) { _, empty in if empty { dismiss() } }
    }

    private func row(_ setting: MachineSetting) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(setting.shownText).type(.mono(16)).truncationMode(.tail)
                Spacer(minLength: 0)
                if setting.photo != nil { IconView(.image, size: 24) }
                IconView(.arrowRight, size: 24)
            }
            .frame(height: 24)
            Text(setting.detail).type(.rounded(12))
        }
        .contentShape(Rectangle())
    }
}

/// "Exercise detail 3 - Machine Settings": the text large, day and gym, the picture, then
/// Delete. The pen opens the edit card, as on the exercise page (Gorm, 29 Dec: a big "Update"
/// read as an OK button).
struct MachineSettingView: View {
    let setting: MachineSetting
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var deleting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(leading: { BackButton() }, trailing: {
                IconButton(.edit, label: "Edit") { editing = true }
            })
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(setting.shownText).paragraph(.mono(32))
                        .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 23)
                    Text(setting.detail).type(.rounded(12)).padding(.top, 16)
                    if let image = setting.fullImage {
                        Color.clear
                            .aspectRatio(1, contentMode: .fit)
                            .overlay { Image(uiImage: image).resizable().scaledToFill() }
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .padding(.top, 32)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 32)
            }
            .scrollFade()

            Button("Delete") { deleting = true }
                .buttonStyle(PillButtonStyle.secondary)
                .padding(.bottom, Theme.bottomInset)
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .ignoresSafeArea(.container, edges: .bottom)
        .ignoresSafeArea(.keyboard)
        .toolbar(.hidden, for: .navigationBar)
        .overlay {
            if editing {
                MachineSettingEditCard(setting: setting) { editing = false }
            }
            if deleting {
                ConfirmCard(title: "Delete setting",
                            message: "This machine setting and its picture are removed. Your sets stay.",
                            action: "Delete", fromPill: true, accent: true) {
                    deleting = false
                    let gone = setting, store = context
                    dismiss()
                    // After the page has slid away: it still reads the setting while it leaves.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                        store.delete(gone)
                        try? store.save()
                    }
                } onCancel: { deleting = false }
            }
        }
    }
}
