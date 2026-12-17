import SwiftUI
import PhotosUI
import NumiCore

private extension Optional where Wrapped == PlanLogo {
    var displayName: String {
        switch self {
        case .brand(let id): return PlanLogoCatalog.byID[id]?.displayName ?? NumiLocalized.string("logo.default")
        case .image: return NumiLocalized.string("logo.custom")
        case nil: return NumiLocalized.string("logo.default")
        }
    }
}

struct PlanLogoField: View {
    @Binding var logo: PlanLogo?
    let fallback: String
    var titleKey = "logo.title"
    var suggestion: PlanLogo? = nil
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            HStack(spacing: NumiSpacing.s2) {
                Text(NumiLocalized.string(titleKey))
                Spacer()
                PlanSymbolBadge(iconName: fallback, logo: logo ?? suggestion, size: 32)
                Text((logo ?? suggestion).displayName).font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                NumiSymbol(systemName: "chevron.right", size: 15)
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityIdentifier("logo.open")
        .accessibilityLabel(NumiLocalized.string(titleKey))
        .accessibilityValue((logo ?? suggestion).displayName)
        .numiSheet(isPresented: $showing) {
            PlanLogoPicker(logo: $logo, fallback: fallback)
        }
    }
}

private struct LogoPhoto: Transferable {
    let logo: PlanLogo

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { file in
            LogoPhoto(logo: try PlanLogoImage.fromFile(file.file))
        }
    }
}

private struct PlanLogoPicker: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var logo: PlanLogo?
    let fallback: String
    @State private var draft: PlanLogo?
    @State private var category: String
    @State private var search = ""
    @State private var photo: PhotosPickerItem?
    @State private var showFiles = false
    @State private var showLink = false
    @State private var link = ""
    @State private var loading: Task<Void, Never>?
    @State private var problem: String?
    private enum Field { case search, url }
    @FocusState private var focus: Field?

    init(logo: Binding<PlanLogo?>, fallback: String) {
        _logo = logo
        self.fallback = fallback
        _draft = State(initialValue: logo.wrappedValue)
        let initial = fallback == "creditcard" ? "gear" : "media"
        if case .brand(let id) = logo.wrappedValue {
            _category = State(initialValue: PlanLogoCatalog.byID[id]?.category ?? initial)
        } else {
            _category = State(initialValue: initial)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: NumiSpacing.s3) {
                    preview
                    sources
                    if showLink { linkForm }
                    if let problem {
                        Text(problem).font(NumiFont.footnote).foregroundStyle(NumiColor.negativeText)
                            .accessibilityIdentifier("logo.error")
                    }
                    library
                }
                .padding(NumiSpacing.s4)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(NumiColor.surfacePage)
            .foregroundStyle(NumiColor.textPrimary)
            .navigationTitle(NumiLocalized.string("logo.title"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NumiLocalized.string("common.cancel")) { dismiss() }
                        .accessibilityIdentifier("logo.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(NumiLocalized.string("common.done")) { logo = draft; dismiss() }
                        .disabled(loading != nil)
                        .accessibilityIdentifier("logo.apply")
                }
            }
        }
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.image]) { result in
            load { try PlanLogoImage.fromFile(result.get()) }
        }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            photo = nil
            load {
                guard let photo = try await item.loadTransferable(type: LogoPhoto.self) else {
                    throw PlanLogoError.invalidImage
                }
                return photo.logo
            }
        }
        .onDisappear { stop() }
    }

    private var preview: some View {
        HStack(spacing: NumiSpacing.s3) {
            PlanSymbolBadge(iconName: fallback, logo: draft, size: 48)
                .id(draft).transition(.opacity)
            Text(draft.displayName).font(NumiFont.bodyStrong)
                .accessibilityIdentifier("logo.preview")
            Spacer(minLength: 0)
            if loading != nil {
                ProgressView()
                Button(NumiLocalized.string("common.cancel")) { stop() }
                    .accessibilityIdentifier("logo.stop")
            } else if draft != nil {
                Button(NumiLocalized.string("logo.remove")) { select(nil) }
                    .accessibilityIdentifier("logo.remove")
            }
        }
        .font(NumiFont.bodySmall)
        .padding(NumiSpacing.s3)
        .numiCard()
    }

    private var sources: some View {
        HStack(spacing: NumiSpacing.s2) {
            PhotosPicker(selection: $photo, matching: .images) {
                sourceLabel("logo.photos", "paintpalette", false)
            }
            .accessibilityIdentifier("logo.photos")
            Button { showFiles = true } label: { sourceLabel("logo.files", "folder", false) }
                .accessibilityIdentifier("logo.files")
            Button {
                stop()
                withAnimation(NumiMotion.press(reduce: reduceMotion)) { showLink.toggle() }
                focus = showLink ? .url : nil
            } label: { sourceLabel("logo.link", "globe", showLink) }
            .accessibilityIdentifier("logo.link")
        }
        .buttonStyle(NumiPressStyle())
        .disabled(loading != nil)
    }

    private func sourceLabel(_ key: String, _ symbol: String, _ active: Bool) -> some View {
        HStack(spacing: 4) {
            NumiSymbol(systemName: symbol, size: 22)
            Text(NumiLocalized.string(key)).font(NumiFont.bodySmall)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .numiChoice(selected: active)
    }

    private var linkForm: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s2) {
            HStack {
                HStack(spacing: 0) {
                    TextField(NumiLocalized.string("logo.address"), text: $link)
                        .keyboardForLink()
                        .textFieldStyle(.plain).focused($focus, equals: .url)
                        .accessibilityIdentifier("logo.url")
                        .onSubmit { if canExtract { extract() } }
                    if !link.isEmpty { NumiClearFieldButton(text: $link) }
                }
                .padding(.horizontal, NumiSpacing.s3)
                .numiField(active: focus == .url)
                Button(NumiLocalized.string("logo.extract")) { extract() }
                    .font(NumiFont.bodyStrong).frame(minHeight: 44)
                    .disabled(!canExtract)
                    .accessibilityIdentifier("logo.extract")
            }
            .disabled(loading != nil)
            Text(NumiLocalized.string("logo.privacy")).font(NumiFont.footnote)
                .foregroundStyle(NumiColor.textSecondary)
        }
    }

    private var canExtract: Bool {
        loading == nil && !link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func extract() {
        let input = link
        load { try await PlanLogoLink.load(input) }
    }

    private var library: some View {
        let searching = !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let brands = searching ? PlanLogoCatalog.search(search) : PlanLogoCatalog.brands.filter { $0.category == category }
        return VStack(spacing: NumiSpacing.s3) {
            HStack(spacing: NumiSpacing.s2) {
                NumiSymbol(systemName: "magnifyingglass", size: 21)
                TextField(NumiLocalized.string("logo.search"), text: $search)
                    .textFieldStyle(.plain).autocorrectionDisabled()
                    .focused($focus, equals: .search)
                    .onSubmit { focus = nil }
                    .accessibilityIdentifier("logo.search")
                if !search.isEmpty { NumiClearFieldButton(text: $search) }
            }
            .padding(.horizontal, NumiSpacing.s3)
            .numiField(active: focus == .search)
            if !searching { categories }
            if brands.isEmpty {
                Text(NumiLocalized.string("logo.empty")).font(NumiFont.bodySmall)
                    .foregroundStyle(NumiColor.textSecondary).padding()
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 8)], spacing: 12) {
                ForEach(brands) { brand in
                    let selected = draft == .brand(brand.id)
                    Button { select(.brand(brand.id)) } label: {
                        VStack(spacing: 6) {
                            PlanSymbolBadge(iconName: fallback, logo: .brand(brand.id), size: 48)
                                .overlay(alignment: .topTrailing) {
                                    if selected {
                                        NumiSymbol(systemName: "checkmark.circle.fill", size: 18)
                                            .numiIconTile(size: 20, fill: NumiColor.tabMark)
                                            .offset(x: 7, y: -4)
                                    }
                                }
                            Text(brand.displayName).font(NumiFont.caption)
                                .lineLimit(1).minimumScaleFactor(0.75)
                        }
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .background {
                            if selected { NumiPaper(fill: NumiColor.tabMark, strong: true) }
                        }
                    }
                    .accessibilityIdentifier("logo.brand." + brand.id)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .buttonStyle(NumiPressStyle())
        }
    }

    private var categories: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: NumiSpacing.s2) {
                    ForEach(PlanLogoCatalog.categories, id: \.self) { item in
                        Button {
                            category = item
                            focus = nil
                            withAnimation(NumiMotion.tab(reduce: reduceMotion)) { proxy.scrollTo(item, anchor: .center) }
                        } label: {
                            Text(NumiLocalized.string("logo.category." + item))
                                .font(NumiFont.bodySmall)
                                .padding(.horizontal, NumiSpacing.s3).frame(minHeight: 40)
                                .numiChoice(selected: item == category)
                        }
                        .buttonStyle(NumiPressStyle())
                        .accessibilityIdentifier("logo.category." + item)
                        .accessibilityAddTraits(item == category ? .isSelected : [])
                        .id(item)
                    }
                }
            }
            .onAppear { proxy.scrollTo(category, anchor: .center) }
        }
    }

    private func stop() {
        loading?.cancel()
        loading = nil
        problem = nil
    }

    private func select(_ value: PlanLogo?) {
        stop()
        focus = nil
        withAnimation(NumiMotion.orange(reduce: reduceMotion)) {
            draft = value
            showLink = false
            link = ""
        }
    }

    private func load(_ operation: @escaping @Sendable () async throws -> PlanLogo) {
        stop()
        focus = nil
        loading = Task { @MainActor in
            do {
                let image = try await operation()
                guard !Task.isCancelled else { return }
                select(image)
            } catch {
                guard !Task.isCancelled else { return }
                loading = nil
                switch error as? PlanLogoError {
                case .invalidLink: problem = NumiLocalized.string("logo.invalidLink")
                case .tooLarge: problem = NumiLocalized.string("logo.large")
                case .invalidImage: problem = NumiLocalized.string("logo.invalidImage")
                default: problem = NumiLocalized.string("logo.failed")
                }
            }
        }
    }
}

private extension View {
    @ViewBuilder func keyboardForLink() -> some View {
        #if os(iOS)
        self.keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
        #else
        self.autocorrectionDisabled()
        #endif
    }
}
