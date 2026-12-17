import SwiftUI
import PhotosUI
import NumiCore

public struct RecordExtrasActions {
    let load: (NumiCore.Transaction) throws -> [Data]
    let save: (NumiCore.Transaction, [Data], [String], [Data]) throws -> Void

    public init(load: @escaping (NumiCore.Transaction) throws -> [Data],
                save: @escaping (NumiCore.Transaction, [Data], [String], [Data]) throws -> Void) {
        self.load = load
        self.save = save
    }
}

struct TagChoices: View {
    let choices: [String]
    @Binding var selected: [String]
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 8) {
                ForEach(choices, id: \.self) { value in
                    let index = selected.firstIndex { $0.lowercased() == value.lowercased() }
                    Button {
                        withAnimation(NumiMotion.press(reduce: reduce)) {
                            if let index { selected.remove(at: index) } else { selected.append(value) }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text("#" + value).font(NumiFont.bodySmall).lineLimit(1)
                            if index != nil { PicnicIcon(name: "check", size: 15) }
                        }
                        .foregroundStyle(NumiColor.textPrimary)
                        .padding(.horizontal, 12).frame(minHeight: 34)
                        .background(NumiPaper(fill: index == nil ? NumiColor.surfaceCardSubtle : NumiColor.tabMark,
                                              radius: NumiRadius.rail))
                        .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(NumiPressStyle())
                    .accessibilityAddTraits(index == nil ? [] : .isSelected)
                    .accessibilityIdentifier("extras.tag." + value)
                }
            }
            .padding(.horizontal, 2)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct RecordExtrasEditor: View {
    let actions: RecordExtrasActions
    @State private var expected: NumiCore.Transaction
    @State private var text: String
    @State private var suggestions: [String]
    @State private var original: [Data]?
    @State private var pages = [Data]()
    @State private var photo: PhotosPickerItem?
    @State private var showFiles = false
    @State private var busy = false
    @State private var errorKey: String?
    @State private var preview: Preview?
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var typeSize

    private struct Preview: Identifiable { let id: Int }
    private var tags: [String] { RecordTags.parse(text) }
    private var changed: Bool { tags != (expected.tags ?? []) || pages != original }

    init(transaction: NumiCore.Transaction, records: [NumiCore.Transaction], actions: RecordExtrasActions) {
        self.actions = actions
        _expected = State(initialValue: transaction)
        _text = State(initialValue: transaction.tags?.joined(separator: ", ") ?? "")
        _suggestions = State(initialValue: RecordTags.suggestions(records))
    }

    var body: some View {
        NavigationStack {
            NumiEditorContent {
                NumiFormGroup(heading: NumiLocalized.string("extras.tags")) {
                    VStack(alignment: .leading, spacing: 6) {
                        TextField(NumiLocalized.string("extras.placeholder"), text: $text)
                            .textFieldStyle(.plain).font(NumiFont.body).submitLabel(.done)
                            .focused($focused).autocorrectionDisabled()
                            .padding(.horizontal, 12).numiField(active: focused)
                            .contentShape(Rectangle()).onTapGesture { focused = true }
                            .accessibilityIdentifier("extras.input")
                        let selected = Set(tags.map { $0.lowercased() })
                        let choices = tags + suggestions.filter { !selected.contains($0.lowercased()) }
                        if !choices.isEmpty {
                            TagChoices(choices: choices, selected: Binding(get: { tags }, set: { text = $0.joined(separator: ", ") }))
                        }
                        if !RecordTags.valid(tags) {
                            Text(NumiLocalized.string("extras.limit")).font(NumiFont.footnote).foregroundStyle(NumiColor.negativeText)
                        }
                    }
                    .padding(.vertical, 10)
                }
                NumiFormGroup(heading: NumiLocalized.string("extras.pages", pages.count)) {
                    VStack(alignment: .leading, spacing: 10) {
                        if privacy.isHidden {
                            Label(NumiLocalized.string("extras.hidden"), picnicSymbol: "eye.slash")
                                .font(NumiFont.bodySmall).accessibilityIdentifier("extras.hidden")
                        } else if !pages.isEmpty {
                            thumbnails
                        }
                        if busy {
                            ProgressView().frame(maxWidth: .infinity)
                        } else if !privacy.isHidden && pages.count < RecordProof.maxPages && original != nil {
                            sources
                        }
                        if let errorKey {
                            Text(NumiLocalized.string(errorKey)).foregroundStyle(NumiColor.negativeText)
                                .accessibilityIdentifier("extras.error")
                        }
                        if !privacy.isHidden {
                            Text(NumiLocalized.string("extras.files")).foregroundStyle(NumiColor.textSecondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .font(NumiFont.footnote).padding(.vertical, 10)
                    .animation(NumiMotion.panel(reduce: reduce), value: pages.count)
                }
                Label(NumiLocalized.string("extras.privacy"), picnicSymbol: "lock")
                    .font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .navigationTitle(NumiLocalized.string("extras.title"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NumiLocalized.string("common.cancel")) { dismiss() }
                        .accessibilityIdentifier("extras.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(NumiLocalized.string("common.save")) { save() }
                        .disabled(!changed || busy || original == nil || !RecordTags.valid(tags))
                        .accessibilityIdentifier("extras.save")
                }
            }
        }
        .interactiveDismissDisabled(changed || busy)
        .task {
            guard original == nil else { return }
            do {
                pages = try actions.load(expected)
                original = pages
            } catch { errorKey = "extras.failed" }
        }
        .onChange(of: photo) {
            guard let item = photo else { return }
            photo = nil
            add { slots in
                guard let data = try await item.loadTransferable(type: Data.self) else { throw RecordProof.Failure.invalid }
                return try await ProofImporter.pages(data, slots: slots)
            }
        }
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.image, .pdf]) { result in
            guard case .success(let url) = result else { errorKey = "extras.badFile"; return }
            add { try await ProofImporter.file(url, slots: $0) }
        }
        .numiSheet(item: $preview) { item in
            if !privacy.isHidden, pages.indices.contains(item.id) {
                ProofPreview(data: pages[item.id])
            }
        }
        .onChange(of: privacy.isHidden) { if privacy.isHidden { preview = nil } }
    }

    private var sources: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout())
        return layout {
            PhotosPicker(selection: $photo, matching: .images) { Text(NumiLocalized.string("logo.photos")) }
                .buttonStyle(NumiActionStyle(primary: false, icon: "sticker18"))
                .accessibilityIdentifier("extras.photo")
            Button(NumiLocalized.string("logo.files")) { focused = false; showFiles = true }
                .buttonStyle(NumiActionStyle(primary: false, icon: "sticker17"))
                .accessibilityIdentifier("extras.file")
        }
    }

    private var thumbnails: some View {
        HStack(spacing: 10) {
            ForEach(pages.indices, id: \.self) { index in
                VStack(spacing: 0) {
                    Button { preview = Preview(id: index) } label: {
                        ProofImage(data: pages[index])
                            .frame(maxWidth: .infinity).frame(height: 105)
                            .background(NumiPaper(fill: NumiColor.surfaceCardSubtle))
                    }
                    .accessibilityLabel(NumiLocalized.string("extras.view", index + 1))
                    .accessibilityIdentifier("extras.preview.\(index)")
                    Button { pages.remove(at: index); errorKey = nil } label: {
                        Label(NumiLocalized.string("common.delete"), picnicSymbol: "trash")
                            .foregroundStyle(NumiColor.negativeText).frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("extras.remove.\(index)")
                }
            }
        }
        .buttonStyle(NumiPressStyle()).disabled(busy)
    }

    private func add(_ load: @escaping (Int) async throws -> [Data]) {
        focused = false
        busy = true
        errorKey = nil
        Task {
            defer { busy = false }
            do {
                let next = try await load(RecordProof.maxPages - pages.count)
                pages.append(contentsOf: next)
            } catch { errorKey = "extras.badFile" }
        }
    }

    private func save() {
        guard let original else { return }
        do {
            try actions.save(expected, original, tags, pages)
            dismiss()
        } catch RecordProof.Failure.capacity { errorKey = "extras.capacity" }
        catch { errorKey = "extras.failed" }
    }
}

private struct ProofImage: View {
    let data: Data
    var body: some View {
        if let source = CGImageSourceCreateWithData(data as CFData, nil),
           let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            Image(decorative: image, scale: 1).resizable().scaledToFit().privacySensitive()
        }
    }
}

private struct ProofPreview: View {
    let data: Data
    @State private var zoom = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        NavigationStack {
            GeometryReader { frame in
                ScrollView([.horizontal, .vertical]) {
                    ProofImage(data: data)
                        .frame(width: frame.size.width * (zoom ? 2 : 1))
                        .frame(minHeight: frame.size.height)
                        .onTapGesture(count: 2) { toggleZoom() }
                }
            }
            .background(NumiColor.surfacePage)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NumiLocalized.string("common.close")) { dismiss() }.accessibilityIdentifier("extras.close")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(zoom ? "1×" : "2×") { toggleZoom() }
                }
            }
        }
    }

    private func toggleZoom() {
        withAnimation(NumiMotion.panel(reduce: reduce)) { zoom.toggle() }
    }
}
