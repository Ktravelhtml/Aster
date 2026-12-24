import SwiftUI
import UIKit
import PhotosUI

struct SettingsView: View {
    @Bindable var store: LocalStorage
    @Environment(\.dismiss) private var dismiss
    @State private var confirmsReset = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Categories") {
                    ForEach(store.data.categories) { category in
                        NavigationLink {
                            CategoryEditorView(store: store, categoryID: category.id)
                        } label: {
                            Label(category.name, systemImage: category.symbolName)
                                .foregroundStyle(.primary)
                        }
                    }
                    .onMove { offsets, destination in
                        store.update { $0.categories.move(fromOffsets: offsets, toOffset: destination) }
                    }
                }
                Section {
                    Toggle("Quick launch", isOn: preference(\.quickLaunchEnabled))
                        .accessibilityIdentifier("quick-launch")
                    Toggle("Haptic feedback", isOn: preference(\.hapticsEnabled))
                } header: {
                    Text("Interaction")
                } footer: {
                    Text("With quick launch, slide farther to open the category, then move onto an app and release.")
                }
                Section("Appearance") {
                    Picker("Appearance", selection: preference(\.appearance)) {
                        Text("System").tag(UserPreferences.Appearance.system)
                        Text("Light").tag(UserPreferences.Appearance.light)
                        Text("Dark").tag(UserPreferences.Appearance.dark)
                    }
                }
                Section {
                    Button("Reset Settings", role: .destructive) { confirmsReset = true }
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) { EditButton() }
            }
            .confirmationDialog("Restore defaults?", isPresented: $confirmsReset, titleVisibility: .visible) {
                Button("Reset Settings", role: .destructive) { store.update { $0 = .defaults() } }
            } message: {
                Text("Your categories, registered apps, and custom icons will be reset.")
            }
            .alert("Couldn’t save settings", isPresented: $store.saveFailed) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    private func preference<Value>(_ keyPath: WritableKeyPath<UserPreferences, Value>) -> Binding<Value> {
        Binding(get: { store.data.preferences[keyPath: keyPath] },
                set: { value in store.update { $0.preferences[keyPath: keyPath] = value } })
    }
}

struct CategoryEditorView: View {
    let store: LocalStorage
    let categoryID: UUID

    private var category: Category? { store.data.categories.first { $0.id == categoryID } }

    var body: some View {
        Form {
            if let category {
                Section("Category") {
                    TextField("Name", text: setting(\.name, fallback: category.name))
                        .onSubmit { normalizeName() }
                    ColorPicker("Color", selection: Binding(
                        get: { Color(asterHex: self.category?.colorHex ?? category.colorHex) },
                        set: updateColor
                    ), supportsOpacity: false)
                    SymbolPicker(selection: setting(\.symbolName, fallback: category.symbolName))
                }
                Section("Apps") {
                    ForEach(category.apps) { app in
                        NavigationLink(app.name) {
                            AppEditorView(store: store, categoryID: categoryID, app: app)
                        }
                    }
                    .onMove { offsets, destination in
                        change { $0.apps.move(fromOffsets: offsets, toOffset: destination) }
                    }
                    .onDelete { offsets in change { $0.apps.remove(atOffsets: offsets) } }
                    NavigationLink {
                        AppEditorView(store: store, categoryID: categoryID, app: nil)
                    } label: {
                        Label("Add App", systemImage: "plus")
                    }
                }
            }
        }
        .navigationTitle(category?.name ?? "Category")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
        .onDisappear(perform: normalizeName)
    }

    private func setting<Value>(_ path: WritableKeyPath<Category, Value>, fallback: Value) -> Binding<Value> {
        Binding(get: { category?[keyPath: path] ?? fallback },
                set: { value in change { $0[keyPath: path] = value } })
    }

    private func change(_ apply: (inout Category) -> Void) {
        store.update { data in
            guard let index = data.categories.firstIndex(where: { $0.id == categoryID }) else { return }
            apply(&data.categories[index])
        }
    }

    private func normalizeName() {
        guard let name = category?.name else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = trimmed.isEmpty ? "Category" : trimmed
        if name != normalized { change { $0.name = normalized } }
    }

    private func updateColor(_ color: Color) {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        guard UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: nil) else { return }
        func channel(_ value: CGFloat) -> Int { Int((min(1, max(0, value)) * 255).rounded()) }
        let hex = String(format: "#%02X%02X%02X", channel(red), channel(green), channel(blue))
        change { $0.colorHex = hex }
    }
}

struct SymbolPicker: View {
    @Binding var selection: String

    private static let symbols = [
        "sparkles", "bubble.left.and.bubble.right", "wrench", "gamecontroller",
        "play.rectangle", "ellipsis", "bolt", "heart", "star", "globe", "book",
        "music.note", "camera", "pencil", "briefcase", "figure.walk", "cart",
        "terminal", "paperplane", "map", "folder", "tram", "bell", "calendar"
    ]

    var body: some View {
        NavigationLink {
            SymbolSelection(selection: $selection, symbols: Self.symbols)
        } label: {
            HStack {
                Text("Symbol")
                Spacer()
                Image(systemName: selection)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct SymbolSelection: View {
    @Binding var selection: String
    let symbols: [String]
    @State private var custom = ""

    var body: some View {
        Form {
            Section("System Symbol") {
                TextField("SF Symbol name", text: $custom)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Use Symbol") { selection = custom }
                    .disabled(UIImage(systemName: custom) == nil)
            }
            Section("Suggestions") {
                ForEach(symbols, id: \.self) { symbol in
                    Button {
                        selection = symbol
                    } label: {
                        HStack {
                            Label(symbol.replacingOccurrences(of: ".", with: " "), systemImage: symbol)
                            Spacer()
                            if selection == symbol { Image(systemName: "checkmark") }
                        }
                    }
                    .accessibilityAddTraits(selection == symbol ? .isSelected : [])
                }
            }
        }
        .navigationTitle("Symbol")
    }
}

struct AppEditorView: View {
    let store: LocalStorage
    let categoryID: UUID
    let existing: LauncherApp?

    @Environment(\.dismiss) private var dismiss
    @State private var draft: LauncherApp
    @State private var destination: UUID
    @State private var symbol: String
    @State private var photo: PhotosPickerItem?
    @State private var saving = false
    @State private var failure = false
    @State private var confirmsDelete = false

    init(store: LocalStorage, categoryID: UUID, app: LauncherApp?) {
        self.store = store
        self.categoryID = categoryID
        existing = app
        _destination = State(initialValue: categoryID)
        _draft = State(initialValue: app ?? LauncherApp(name: "", launchURL: "", iconReference: "app"))
        _symbol = State(initialValue: app?.iconType == .symbol ? (app?.iconReference ?? "app") : "app")
    }

    private var canSave: Bool {
        !saving && !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        LaunchAddress.parse(draft.launchURL) != nil &&
        (draft.iconType == .symbol || photo != nil || existing?.iconType == .photo)
    }

    var body: some View {
        Form {
            if existing == nil {
                Section {
                    Menu("Choose Preset") {
                        ForEach(AppPreset.all) { preset in
                            Button(preset.name) {
                                draft = preset.makeApp(at: 0)
                                symbol = preset.symbol
                                photo = nil
                            }
                        }
                    }
                }
            }
            Section {
                TextField("App name", text: $draft.name)
                TextField("URL or URL scheme", text: Binding(get: { draft.launchURL }, set: { url in
                    if url != draft.launchURL { draft.browserFallbackURL = nil }
                    draft.launchURL = url
                }))
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Picker("Category", selection: $destination) {
                    ForEach(store.data.categories) { category in Text(category.name).tag(category.id) }
                }
            } header: {
                Text("Launch")
            } footer: {
                Text("Use a published link or scheme, such as https://www.youtube.com.")
            }
            Section("Icon") {
                Picker("Source", selection: $draft.iconType) {
                    Text("Symbol").tag(LauncherApp.IconType.symbol)
                    Text("Photo").tag(LauncherApp.IconType.photo)
                }
                if draft.iconType == .symbol {
                    SymbolPicker(selection: $symbol)
                } else {
                    PhotosPicker(selection: $photo, matching: .images) {
                        Label(photo == nil ? "Choose Photo" : "Photo Selected", systemImage: "photo")
                    }
                }
            }
            if let existing {
                Section {
                    Button("Delete App", role: .destructive) { confirmsDelete = true }
                }
                .confirmationDialog("Delete \(existing.name)?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                    Button("Delete App", role: .destructive) {
                        store.update { data in
                            if let index = data.categories.firstIndex(where: { $0.id == categoryID }) {
                                data.categories[index].apps.removeAll { $0.id == existing.id }
                            }
                        }
                        dismiss()
                    }
                }
            }
        }
        .disabled(saving)
        .interactiveDismissDisabled(saving)
        .navigationTitle(existing == nil ? "Add App" : "Edit App")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                if existing == nil { Button("Cancel") { dismiss() }.disabled(saving) }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { Task { await save() } }.disabled(!canSave)
            }
        }
        .alert("Couldn’t save app", isPresented: $failure) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Check the icon photo and available storage.")
        }
    }

    private func save() async {
        guard canSave else { return }
        saving = true
        defer { saving = false }
        var result = draft
        var newFile: String?
        result.name = result.name.trimmingCharacters(in: .whitespacesAndNewlines)
        result.launchURL = result.launchURL.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if result.iconType == .symbol {
                result.iconReference = symbol
            } else if let photo {
                guard let bytes = try await photo.loadTransferable(type: Data.self) else { throw IconFiles.ImageError.invalid }
                let (name, _) = try await IconFiles.shared.write(bytes)
                newFile = name
                result.iconReference = name
            }
            guard let target = store.data.categories.firstIndex(where: { $0.id == destination }),
                  let source = store.data.categories.firstIndex(where: { $0.id == categoryID }) else {
                throw IconFiles.ImageError.invalid
            }
            let saved = store.update { data in
                if let existing, let index = data.categories[source].apps.firstIndex(where: { $0.id == existing.id }) {
                    if source == target {
                        data.categories[source].apps[index] = result
                        return
                    }
                    data.categories[source].apps.remove(at: index)
                }
                data.categories[target].apps.append(result)
            }
            guard saved else { throw IconFiles.ImageError.invalid }
            dismiss()
        } catch {
            if let newFile { await IconFiles.shared.remove(newFile) }
            failure = true
        }
    }
}
