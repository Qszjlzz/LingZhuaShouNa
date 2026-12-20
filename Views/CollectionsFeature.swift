import SwiftUI
import SwiftData
import PhotosUI
import UniformTypeIdentifiers
import CryptoKit

struct CollectionPhoto: Identifiable, Codable {
    var id = UUID()
    var data: Data
}

private struct CollectionEditorRoute: Identifiable {
    let id = UUID()
    var record: InspirationRecord?
    var imported: CollectionImport?
}

struct CollectionsView: View {
    @Environment(\.isDemoAccount) private var isDemo
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query(sort: \InspirationRecord.createdAt, order: .reverse) private var records: [InspirationRecord]
    @State private var route: CollectionEditorRoute?
    @State private var sharing = false
    @State private var searchText = ""
    @State private var selectedTag: String?
    @State private var selectedKind: CollectionKind = .all
    @State private var pending: [CollectionImport] = []
    @State private var inboxError: String?

    private enum CollectionKind: String, CaseIterable, Identifiable {
        case all = "全部"
        case arrangements = "我的摆法"
        case inspiration = "灵感"

        var id: Self { self }
        var accessibilityID: String {
            switch self {
            case .all: "collection-filter-all"
            case .arrangements: "collection-filter-arrangements"
            case .inspiration: "collection-filter-inspiration"
            }
        }
    }

    private var searchTerm: String { searchText.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var filtered: [InspirationRecord] {
        let term = searchTerm
        return records.filter { record in
            if selectedKind == .arrangements && record.arrangementData == nil { return false }
            if selectedKind == .inspiration && record.arrangementData != nil { return false }
            if let selectedTag, !record.tags.contains(selectedTag) { return false }
            let searchable = [record.title, record.note, record.sourceURL, record.originalText ?? "",
                              record.author ?? "", record.tags.joined(separator: " ")]
            return term.isEmpty || searchable.contains { $0.localizedStandardContains(term) }
        }
    }
    private var tags: [String] { Array(Set(records.flatMap(\.tags))).sorted() }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let inboxError { Text(inboxError).font(.footnote).foregroundStyle(NestStyle.muted) }
                    if !pending.isEmpty {
                        VStack(spacing: 8) {
                            ForEach(pending) { value in
                                Button { route = CollectionEditorRoute(imported: value) } label: {
                                    Label("有一份分享待确认 · \(value.images.count) 张图片", systemImage: "tray.and.arrow.down")
                                        .font(.subheadline).frame(maxWidth: .infinity, alignment: .leading).padding(14).background(NestStyle.paper, in: RoundedRectangle(cornerRadius: 18))
                                }.accessibilityIdentifier("pending-\(value.id)")
                            }
                        }
                    }
                    let importLayout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout())
                    importLayout {
                        Label("粘贴小红书等 App 的分享内容", systemImage: "square.and.arrow.down")
                            .font(.caption).foregroundStyle(NestStyle.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        PasteButton(payloadType: String.self) { values in
                            if let text = values.first { route = CollectionEditorRoute(imported: CollectionImport(text: text, images: [])) }
                        }.accessibilityLabel("粘贴分享内容").accessibilityIdentifier("paste-shared-collection")
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10).nestPaperSurface(cornerRadius: 18)
                    if !records.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(CollectionKind.allCases) { kind in
                                    Button(kind.rawValue) { selectedKind = kind }
                                        .buttonStyle(NestFilterPill(selected: selectedKind == kind))
                                        .accessibilityIdentifier(kind.accessibilityID)
                                }
                                if !tags.isEmpty {
                                    Menu {
                                        Picker("标签", selection: $selectedTag) {
                                            Text("全部标签").tag(nil as String?)
                                            ForEach(tags, id: \.self) { tag in Text(tag).tag(Optional(tag)) }
                                        }
                                    } label: {
                                        Label(selectedTag ?? "标签", systemImage: "line.3.horizontal.decrease")
                                            .font(.subheadline.weight(.semibold)).foregroundStyle(NestStyle.ink)
                                            .padding(.horizontal, 14).frame(minHeight: 44)
                                            .background(NestStyle.paper, in: .capsule)
                                    }
                                }
                            }
                        }
                    }
                    if records.isEmpty {
                        NestLibraryEmptyState(title: "把喜欢的摆法留下",
                                              detail: "整理好后可以收藏自己的摆法，也可以先存下想试的照片和链接。",
                                              symbol: "bookmark", actionTitle: "收藏一条灵感", embedded: true) { route = CollectionEditorRoute() }
                    } else if filtered.isEmpty {
                        if !searchTerm.isEmpty {
                            ContentUnavailableView.search(text: searchText)
                        } else if selectedKind == .arrangements && selectedTag == nil {
                            ContentUnavailableView("还没有收藏自己的摆法", systemImage: "bookmark",
                                                   description: Text("整理完一处，点「收藏我的摆法」就能在这里找到。"))
                        } else {
                            ContentUnavailableView("没有符合筛选的收藏", systemImage: "bookmark")
                        }
                    } else if typeSize.isAccessibilitySize {
                        collectionColumn(filtered)
                    } else {
                        let visibleRecords = filtered
                        HStack(alignment: .top, spacing: 12) {
                            collectionColumn(visibleRecords.enumerated().filter { $0.offset.isMultiple(of: 2) }.map(\.element))
                            collectionColumn(visibleRecords.enumerated().filter { !$0.offset.isMultiple(of: 2) }.map(\.element))
                        }.accessibilityIdentifier("collection-two-columns")
                    }
                }.padding(20)
            }
            .background { NestWarmBackdrop() }
            .navigationTitle("收藏").navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "找标题、作者、标签或喜欢之处")
            .sheet(isPresented: $sharing) { SharedInspiration() }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("分享导入", systemImage: "square.and.arrow.down") { sharing = true }.accessibilityIdentifier("share-import")
                }
                ToolbarItem(placement: .topBarTrailing) {
                Button("收藏灵感", systemImage: "plus") { route = CollectionEditorRoute() }.accessibilityIdentifier("add-inspiration")
            } }
            .sheet(item: $route, onDismiss: refreshInbox) { route in
                InspirationEditorView(record: route.record, imported: route.imported)
            }
            .task { refreshInbox() }
            .onChange(of: scenePhase) { _, phase in if phase == .active { refreshInbox() } }
            .onChange(of: tags) { _, values in
                if let selectedTag, !values.contains(selectedTag) { self.selectedTag = nil }
            }
        }
    }
    private func collectionColumn(_ records: [InspirationRecord]) -> some View {
        LazyVStack(spacing: 14) {
            ForEach(records) { record in
                NavigationLink { InspirationDetailView(record: record) } label: { CollectionCard(record: record) }
                    .buttonStyle(NestSpringButton()).accessibilityIdentifier("inspiration-\(record.id)")
            }
        }.frame(maxWidth: .infinity)
    }
    private func refreshInbox() {
        guard !isDemo, !NestLocal.testing else { pending = []; return }
        do {
            let directory = try CollectionInbox.directory()
            pending = try CollectionInbox.read(from: directory).filter { value in !records.contains { $0.importToken == value.id } }
            inboxError = nil
        } catch { inboxError = "分享待处理暂时不可读取，仍可手动添加收藏。" }
    }
}

private struct CollectionCard: View {
    let record: InspirationRecord
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let data = record.imageData, let image = LibraryImageData.thumbnail(data, maxPixel: 680) {
                Image(uiImage: image).resizable().scaledToFit().accessibilityHidden(true)
                    .overlay(alignment: .topTrailing) { if record.images.count > 1 {
                        Text("\(record.images.count) 图").font(.caption2).padding(6).background(.regularMaterial, in: Capsule()).padding(8)
                    } }
            } else {
                Image(systemName: record.sourceURL.isEmpty ? "text.quote" : "link")
                    .font(.largeTitle).foregroundStyle(NestStyle.accent).frame(maxWidth: .infinity).frame(height: 110).background(NestStyle.accent.opacity(0.08))
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(record.title).font(.system(.subheadline, design: .rounded, weight: .semibold)).foregroundStyle(NestStyle.ink).lineLimit(2)
                if !record.note.isEmpty { Text(record.note).font(.caption).foregroundStyle(NestStyle.muted).lineLimit(2) }
                if record.arrangementData != nil {
                    Label("我的摆法", systemImage: "bookmark.fill").font(.caption2.weight(.semibold)).foregroundStyle(NestStyle.moss)
                } else {
                    Text([record.platform, record.author ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption2).foregroundStyle(NestStyle.muted).lineLimit(1)
                }
                if !record.tags.isEmpty { Text(record.tags.prefix(2).map { "#" + $0 }.joined(separator: " ")).font(.caption2).foregroundStyle(NestStyle.ink.opacity(0.7)).lineLimit(1) }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 11).padding(.bottom, 13)
        }.nestPaperSurface().clipShape(.rect(cornerRadius: 22))
    }
}

private struct InspirationDetailView: View {
    let record: InspirationRecord
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var deleting = false
    @State private var organizing = false
    @State private var showingLegacyTask = false
    @State private var error: String?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if !record.images.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(detailPhotos) { photo in
                                if let image = UIImage(data: photo.data) {
                                    Image(uiImage: image).resizable().scaledToFit().containerRelativeFrame(.horizontal)
                                        .clipShape(RoundedRectangle(cornerRadius: 20)).accessibilityLabel("收藏图片 \(photo.number)")
                                }
                            }
                        }.scrollTargetLayout()
                    }.scrollTargetBehavior(.viewAligned).accessibilityIdentifier("inspiration-images")
                    Text("\(record.images.count) 张图片 · 左右滑动查看").font(.caption).foregroundStyle(.secondary)
                } else if LibraryLink.normalizedURL(record.sourceURL) != nil {
                    Text("这份收藏没有配图，可以打开原帖。").font(.caption).foregroundStyle(.secondary)
                }
                HStack { Text(record.platform); if let media = record.mediaRaw { Text("· " + media) }; if let author = record.author, !author.isEmpty { Text("· \(author)") } }.font(.caption).foregroundStyle(.secondary)
                Text(record.title).font(.system(.title2, design: .rounded, weight: .bold)).foregroundStyle(NestStyle.ink)
                if let body = record.originalText, !body.isEmpty { Text(body).textSelection(.enabled) }
                if !record.note.isEmpty {
                    VStack(alignment: .leading, spacing: 8) { Text("我喜欢的地方").font(.headline); Text(record.note).textSelection(.enabled) }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(16).background(NestStyle.paper, in: RoundedRectangle(cornerRadius: 18))
                }
                if !record.tags.isEmpty { Text(record.tags.map { "#" + $0 }.joined(separator: "  ")).font(.subheadline).foregroundStyle(NestStyle.ink) }
                if let layout = record.savedArrangement {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("我整理好的摆法", systemImage: "checkmark.seal").font(.headline)
                        ForEach(layout.placements, id: \.group) { placement in
                            LabeledContent(placement.title, value: placement.position.rawValue)
                                .font(.subheadline)
                        }
                    }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .background(NestStyle.paper, in: .rect(cornerRadius: 18))
                }
                if let reactions = record.reactionsText, !reactions.isEmpty { Text(reactions).font(.title2) }
                if let status = record.previewStatus, !status.isEmpty { Text(status).font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("inspiration-preview-status") }
                if let url = LibraryLink.normalizedURL(record.sourceURL) {
                    Link(destination: url) { Label("打开原帖", systemImage: "arrow.up.right.square").frame(maxWidth: .infinity, minHeight: 44) }
                        .buttonStyle(NestSecondaryButton()).accessibilityIdentifier("open-inspiration-source")
                    Text(record.sourceURL).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                }
                Button("用到我的空间", systemImage: "sparkles") { organizing = true }
                    .buttonStyle(NestPrimaryButton()).accessibilityIdentifier("apply-inspiration")
                if !record.organizingSteps.isEmpty {
                    Button(record.organizingComplete ? "查看旧整理清单" : "继续原有的整理清单") { showingLegacyTask = true }
                        .buttonStyle(.bordered).accessibilityIdentifier("open-legacy-organizing")
                }
                Text(record.createdAt, style: .date).font(.caption).foregroundStyle(.tertiary)
            }.padding(20)
        }.background { NestWarmBackdrop() }
            .navigationTitle("收藏详情").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("编辑", systemImage: "pencil") { editing = true }
                    Button("删除收藏", systemImage: "trash", role: .destructive) { deleting = true }
                } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel("收藏操作")
            } }
            .sheet(isPresented: $editing) { InspirationEditorView(record: record) }
            .sheet(isPresented: $organizing) { OrganizingStartView(reference: record) }
            .sheet(isPresented: $showingLegacyTask) { OrganizingTaskView(record: record) }
            .confirmationDialog("删除这条收藏？", isPresented: $deleting, titleVisibility: .visible) {
                Button("删除收藏", role: .destructive) {
                    context.delete(record)
                    do { try context.save(); dismiss() } catch { context.rollback(); self.error = "收藏还在，请稍后重试。" }
                }
            } message: { Text("只删除灵爪收纳里的记录与图片，不影响原帖。") }
            .alert("没有删除成功", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("知道了", role: .cancel) {} } message: { Text(error ?? "") }
    }
    private var detailPhotos: [DetailPhoto] {
        var occurrences: [String: Int] = [:]
        return record.images.enumerated().map { number, data in
            let key = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            let occurrence = occurrences[key, default: 0]; occurrences[key] = occurrence + 1
            return DetailPhoto(id: key + "-" + String(occurrence), number: number + 1, data: data)
        }
    }
    private struct DetailPhoto: Identifiable { let id: String; let number: Int; let data: Data }
}

struct SavedInspirationDraft: Identifiable, Codable {
    var id = UUID()
    var edited: UUID?
    var imported: CollectionImport?
    var draft: InspirationDraft
    var date = Date()
}

struct InspirationDraft: Codable {
    var media: InspirationMedia?
    var title = ""
    var source = ""
    var author = ""
    var body = ""
    var note = ""
    var tags = ""
    var reactions = ""
    var status = ""
    var resolved = ""
    var photos: [CollectionPhoto] = []
    init(record: InspirationRecord? = nil, imported: CollectionImport? = nil) {
        if let record {
            media = record.mediaRaw.flatMap(InspirationMedia.init(rawValue:))
            title = record.title; source = record.sourceURL; author = record.author ?? ""; body = record.originalText ?? ""; note = record.note
            tags = record.tagsText ?? ""; reactions = record.reactionsText ?? ""; status = record.previewStatus ?? ""; resolved = record.resolvedURL ?? ""
            photos = record.images.map { CollectionPhoto(data: $0) }
        } else if let imported {
            body = imported.text; source = InspirationInput.firstURL(in: imported.text)?.absoluteString ?? ""
            if let shared = InspirationInput.sharedNote(in: imported.text) { title = shared.title; author = shared.author }
            status = imported.warning ?? "来自系统分享，等待确认"; photos = imported.images.map { CollectionPhoto(data: $0) }
        }
    }
    func apply(to record: InspirationRecord) {
        let link = LibraryLink.normalizedURL(source)
        record.title = String((title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? (link?.host ?? String(body.prefix(36)).trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty ?? "图片收藏") : title).prefix(120))
        record.sourceURL = link?.absoluteString ?? ""; record.note = String(note.prefix(5000)); record.originalText = String(body.prefix(20000)); record.author = String(author.prefix(100))
        record.tagsText = InspirationInput.tags(tags).joined(separator: ","); record.reactionsText = reactions; record.previewStatus = status; record.resolvedURL = resolved
        record.mediaRaw = media?.rawValue
        record.images = photos.map(\.data); record.updatedAt = Date()
    }
}
private extension String { var nonEmpty: String? { isEmpty ? nil : self } }

struct InspirationEditorView: View {
    @Environment(\.isDemoAccount) private var isDemo
    let savedDraft: SavedInspirationDraft?
    let confirmed: (() -> Void)?
    let record: InspirationRecord?
    let imported: CollectionImport?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft: InspirationDraft
    @FocusState private var editingTitle: Bool
    @State private var photos: [PhotosPickerItem] = []
    @State private var loading = false
    @State private var fileImporter = false
    @State private var previewTask: Task<Void, Never>?
    @State private var previewLoader: InspirationPreviewLoader?
    @State private var previewBusy = false
    @State private var autoImportSource: String?
    @State private var error: String?
    @State private var discard = false
    @State private var changed = false
    init(record: InspirationRecord? = nil, imported: CollectionImport? = nil, draft: SavedInspirationDraft? = nil, startingDraft: InspirationDraft? = nil, confirmed: (() -> Void)? = nil) {
        savedDraft = draft
        self.confirmed = confirmed
        let imported = draft?.imported ?? imported
        self.record = record; self.imported = imported
        _draft = State(initialValue: startingDraft ?? draft?.draft ?? InspirationDraft(record: record, imported: imported))
        _autoImportSource = State(initialValue: draft != nil ? nil : imported.flatMap { InspirationInput.firstURL(in:$0.text)?.absoluteString })
    }
    private var canSave: Bool { InspirationInput.canSave(title: draft.title, source: draft.source, body: draft.body, images: draft.photos.map(\.data)) && !loading && !previewBusy }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("标题", text: $draft.title)
                            .focused($editingTitle)
                            .accessibilityIdentifier("inspiration-title")
                        if !draft.title.isEmpty {
                            Button {
                                draft.title = ""
                                editingTitle = true
                            } label: {
                                Label("清空标题", systemImage: "xmark.circle.fill")
                                    .labelStyle(.iconOnly)
                                    .frame(minWidth: 44, minHeight: 44)
                                    .contentShape(Rectangle())
                            }.buttonStyle(.borderless)
                                .foregroundStyle(NestStyle.muted)
                                .accessibilityIdentifier("clear-inspiration-title")
                        }
                    }
                    TextField("作者或账号（选填）", text: $draft.author).accessibilityIdentifier("inspiration-author")
                    TextField("原帖链接（选填）", text: $draft.source).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityIdentifier("inspiration-url")
                    PasteButton(payloadType: String.self) { values in
                        if let text = values.first {
                            draft.body = text; draft.source = InspirationInput.firstURL(in: text)?.absoluteString ?? ""
                            autoImportSource = draft.source
                            if let shared = InspirationInput.sharedNote(in: text) {
                                if draft.title.isEmpty { draft.title = shared.title }
                                if draft.author.isEmpty { draft.author = shared.author }
                            }
                            changed = true
                        }
                    }.accessibilityIdentifier("paste-inspiration")
                    Button { preview() } label: { if previewBusy { ProgressView("正在获取网页预览") } else { Label(LibraryLink.normalizedURL(draft.source).map(PublicNote.accepts) == true ? "导入公开图文" : "获取链接预览", systemImage: "link") } }
                        .disabled(LibraryLink.normalizedURL(draft.source) == nil || previewBusy).accessibilityIdentifier("fetch-inspiration-preview")
                    if !draft.status.isEmpty { Text(draft.status).font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("inspiration-status") }
                } header: { Text("来源") } footer: { Text("小红书可尝试读取公开图文，受限时保留来源，图片可手动补全。") }
                Section("图片 · 最多 20 张") {
                    MediaOptions(selection: $draft.media)
                    if !draft.photos.isEmpty {
                        ScrollView(.horizontal) {
                            HStack(alignment: .top) { ForEach(draft.photos) { photo in
                                VStack { LibraryThumbnail(data: photo.data, symbol: "photo"); Button("移除", role: .destructive) { draft.photos.removeAll { $0.id == photo.id }; changed = true }.font(.caption) }
                            } }
                        }
                    }
                    PhotosPicker(selection: $photos, maxSelectionCount: max(1, 20 - draft.photos.count), matching: .images) { Label("从相册添加图片", systemImage: "photo.on.rectangle") }.disabled(loading || draft.photos.count >= 20).accessibilityIdentifier("inspiration-photos")
                    Button("从文件添加图片", systemImage: "folder") { fileImporter = true }.disabled(loading || draft.photos.count >= 20).accessibilityIdentifier("inspiration-files")
                    if loading { ProgressView("正在读取图片") }
                }
                Section("原帖文字或自己的记录") {
                    TextField("可以粘贴分享文字，也可以只写一段话", text: $draft.body, axis: .vertical).lineLimit(3...10).accessibilityIdentifier("inspiration-body")
                }
                Section("灵爪收纳标注") {
                    TextField("喜欢之处", text: $draft.note, axis: .vertical).lineLimit(2...5).accessibilityIdentifier("inspiration-note")
                    TextField("标签，用逗号分隔", text: $draft.tags).accessibilityIdentifier("inspiration-tags")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 42))]) { ForEach(["😍", "🧺", "🎨", "📐", "💡", "🛠️"], id: \.self) { emoji in
                        Button(emoji) { if draft.reactions.contains(emoji) { draft.reactions = draft.reactions.replacingOccurrences(of: emoji, with: "") } else { draft.reactions += emoji }; changed = true }
                            .buttonStyle(.bordered).tint(draft.reactions.contains(emoji) ? NestStyle.accent : .secondary).accessibilityLabel("标记\(emoji)")
                    } }
                }
                if !draft.source.isEmpty && LibraryLink.normalizedURL(draft.source) == nil { Text("链接需要以 http:// 或 https:// 开头；分享文字请放到下方正文。").font(.footnote).foregroundStyle(.orange) }
            }.nestFormBackdrop()
                .onChange(of: draft.media) { _, _ in changed = true }
                .navigationTitle(imported != nil || confirmed != nil ? "确认分享内容" : record == nil ? "收藏灵感" : "编辑收藏").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { if changed { discard = true } else { dismiss() } } }
                    ToolbarItem(placement: .confirmationAction) { Button("保存") { save() }.disabled(!canSave).accessibilityIdentifier("save-inspiration") }
                }
                .confirmationDialog("保留这次输入？", isPresented: $discard, titleVisibility: .visible) {
                    if !isDemo {
                        Button("存为草稿") {
                            let copy = SavedInspirationDraft(id: savedDraft?.id ?? UUID(), edited: record?.id, imported: imported, draft: draft)
                            do { try NestDrafts.save(copy, id: copy.id, kind: "collections"); confirmed?(); dismiss() }
                            catch { self.error = "无法保存草稿，请保留页面并重试。" }
                        }.accessibilityIdentifier("draft-collection")
                    }
                    Button("继续编辑", role: .cancel) {}
                    Button("放弃修改", role: .destructive) { dismiss() }
                } message: { Text(isDemo ? "退出演示后会清除演示内容。" : "保存后可从「我的」里的未完成记录继续。") }
                .alert("暂时没有完成", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("知道了", role: .cancel) {} } message: { Text(error ?? "") }
                .fileImporter(isPresented: $fileImporter, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
                    do { for url in try result.get().prefix(20 - draft.photos.count) {
                        let access = url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }
                        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                        guard size < 20_000_000, let data = LibraryImageData.downsample(try Data(contentsOf: url)) else { throw CocoaError(.fileReadCorruptFile) }
                        draft.photos.append(CollectionPhoto(data: data)); changed = true
                    } } catch { self.error = "有图片没能读取，已添加的图片和输入仍然保留。" }
                }
                .onChange(of: draft.title) { changed = true }.onChange(of: draft.note) { changed = true }.onChange(of: draft.body) { changed = true }.onChange(of: draft.author) { changed = true }.onChange(of: draft.tags) { changed = true }
                .onChange(of: draft.source) { _, _ in previewTask?.cancel(); previewLoader?.cancel(); previewBusy = false; changed = true; draft.status = "链接已变更，可重新获取预览" }
                .task(id: photos) { await loadPhotos() }
                .task(id: autoImportSource) {
                    guard let source=autoImportSource, let url=LibraryLink.normalizedURL(source),PublicNote.accepts(url) else { return }
                    try? await Task.sleep(for:.milliseconds(250))
                    guard !Task.isCancelled, !previewBusy, draft.source==source else { return }
                    preview()
                }
                .onDisappear { previewTask?.cancel(); previewLoader?.cancel() }
        }.interactiveDismissDisabled(changed || loading || previewBusy)
    }
    @MainActor private func loadPhotos() async {
        guard !photos.isEmpty else { return }; loading = true; defer { loading = false }
        for photo in photos.prefix(20 - draft.photos.count) {
            do {
                guard let raw = try await photo.loadTransferable(type: Data.self), raw.count < 20_000_000, let data = LibraryImageData.downsample(raw) else { throw CocoaError(.fileReadCorruptFile) }
                try Task.checkCancellation(); draft.photos.append(CollectionPhoto(data: data)); changed = true
            } catch { if !Task.isCancelled { self.error = "有图片没能读取，已添加的图片仍然保留。" } }
        }
        photos = []
    }
    @MainActor private func preview() {
        guard let url = LibraryLink.normalizedURL(draft.source) else { return }
        previewTask?.cancel(); previewLoader?.cancel()
        let loader = InspirationPreviewLoader(); previewLoader = loader; previewBusy = true; draft.status = "正在请求公开网页预览…"
        previewTask = Task { @MainActor in
            do {
                if PublicNote.accepts(url),let (note,images,final)=try? await PublicNote.fetch(url) {
                    guard !Task.isCancelled, LibraryLink.normalizedURL(draft.source)==url else { return }
                    if draft.title.isEmpty { draft.title=note.title }
                    if draft.author.isEmpty { draft.author=note.author }
                    if !note.body.isEmpty && (draft.body.isEmpty || InspirationInput.firstURL(in:draft.body)==url) { draft.body=note.body }
                    let before=draft.photos.count
                    for data in images where draft.photos.count<20 && !draft.photos.contains(where:{$0.data==data}) {
                        draft.photos.append(CollectionPhoto(data:data))
                    }
                    draft.resolved=final.absoluteString
                    if before==0 && images.count==note.urls.count && !images.isEmpty && note.completeList && draft.body==note.body && !note.body.isEmpty {
                        draft.status="已取得正文和 \(images.count) 张图片，请核对顺序。"
                    } else {
                        draft.status="仅取得部分公开信息，新增 \(draft.photos.count-before) 张图，原链接已保留。"
                    }
                    changed=true;previewBusy=false;return
                }
                try Task.checkCancellation()
                guard !PublicNote.accepts(url) else {
                    draft.status = "没有读到公开图文。已保留分享内容，可以补图或更换原帖链接。"
                    previewBusy=false
                    return
                }
                let result = try await loader.load(url)
                guard !Task.isCancelled, LibraryLink.normalizedURL(draft.source) == url else { return }
                if draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { draft.title = result.title }
                if draft.photos.isEmpty, let image = result.image { draft.photos = [CollectionPhoto(data: image)] }
                draft.resolved = result.resolvedURL?.absoluteString ?? ""
                draft.status = result.image == nil ? "已获取标题，但未取得可用封面；可从相册补图，原链接仍保留。" : "已获取网页标题与预览图，请核对是否为原帖封面。"
                changed = true
            } catch {
                guard !Task.isCancelled else { return }
                draft.status = "未取得网页预览，原链接已保留。可添加照片和文字后直接保存。"
            }
            previewBusy = false
        }
    }
    @MainActor private func save() {
        guard canSave else { return }
        if let imported, let existing = try? context.fetch(FetchDescriptor<InspirationRecord>()).first(where: { $0.importToken == imported.id }) {
            _ = existing
            if let savedDraft { try? NestDrafts.remove(savedDraft.id, kind: "collections") }
            dismiss(); return
        }
        let target = record ?? InspirationRecord(title: "", sourceURL: "")
        let old = InspirationDraft(record: target), oldDate = target.updatedAt
        draft.apply(to: target); target.importToken = imported?.id ?? target.importToken
        if record == nil { context.insert(target) }
        do {
            try context.save()
            if let savedDraft { try? NestDrafts.remove(savedDraft.id, kind: "collections") }
            if let imported, !isDemo, !NestLocal.testing { try? CollectionInbox.remove(imported.id, from: CollectionInbox.directory()) }
            confirmed?()
            dismiss()
        } catch {
            if record == nil { context.delete(target) } else { old.apply(to: target); target.updatedAt = oldDate }
            self.error = "输入和照片仍留在页面，请稍后重试。"
        }
    }
}

struct OrganizingTaskView: View {
    let record: InspirationRecord
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var habitats: [HabitatRecord]
    @State private var error: String?
    @State private var newStep = ""
    private var targets: [(HabitatRecord, FurniturePlacement)] {
        habitats.flatMap { h in ((try? h.decodedLayout())?.furniture ?? []).map { (h, $0) } }
    }
    var body: some View {
        NavigationStack {
            List {
                Section("整理哪一处") {
                    if targets.isEmpty { Text("先到空间中添加一件真实家具。").foregroundStyle(.secondary) }
                    ForEach(targets, id: \.1.id) { h, f in
                        Button {
                            let oldH = record.organizingHabitatID, oldF = record.organizingFurnitureID
                            let oldSteps = record.organizingSteps
                            record.organizingHabitatID = h.id; record.organizingFurnitureID = f.id
                            if oldSteps.isEmpty { record.organizingSteps = [OrganizingStep(title: "挑出常用的物品"), OrganizingStep(title: "调整格位并确认实际位置"), OrganizingStep(title: "把物品放回，核对记录")] }
                            do { try context.save() } catch { record.organizingHabitatID = oldH; record.organizingFurnitureID = oldF; record.organizingSteps = oldSteps; self.error = "目标还没有保存，请重试。" }
                        } label: {
                            HStack { Text(h.name + " · " + f.name); Spacer(); if record.organizingFurnitureID == f.id { Image(systemName: "checkmark") } }
                        }
                    }
                }.listRowBackground(NestStyle.paper)
                if !record.organizingSteps.isEmpty {
                    Section("每次完成一点") {
                        ForEach(record.organizingSteps) { step in
                            Button { toggle(step.id) } label: {
                                Label(step.title, systemImage: step.completed ? "checkmark.circle.fill" : "circle")
                            }.foregroundStyle(step.completed ? NestStyle.actionTint : NestStyle.ink)
                                .accessibilityLabel(step.title)
                                .accessibilityAddTraits(step.completed ? .isSelected : [])
                                .accessibilityValue(step.completed ? "已完成" : "待完成")
                                .swipeActions {
                                    Button("删除", role: .destructive) {
                                        let old = record.organizingSteps
                                        record.organizingSteps = old.filter { $0.id != step.id }
                                        do { try context.save() } catch { record.organizingSteps = old; self.error = "步骤未删除，请重试。" }
                                    }
                                }
                        }
                        HStack {
                            TextField("添加自己的步骤", text: $newStep)
                            Button("添加") { appendStep() }.disabled(newStep.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }.listRowBackground(NestStyle.paper)
                    Section {
                        Text("请在实际放好后，到物品记录中确认位置。完成清单不会自动移动物品。")
                            .font(.footnote).foregroundStyle(NestStyle.muted)
                    }.listRowBackground(NestStyle.paper)
                }
            }.nestFormBackdrop().navigationTitle("这次整理").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
                .alert("没有保存", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("知道了", role: .cancel) {} } message: { Text(error ?? "") }
        }
    }
    private func toggle(_ id: UUID) {
        let old = record.organizingSteps, award = record.organizingAwardedAt
        let home = habitats.first { $0.id == record.organizingHabitatID }
        let oldRewards = home?.rewardedTaskIDsData
        var steps = old
        guard let i = steps.firstIndex(where: { $0.id == id }) else { return }
        steps[i].completed.toggle(); record.organizingSteps = steps
        if record.organizingComplete && record.organizingAwardedAt == nil {
            record.organizingAwardedAt = Date()
            if let home { var ids = home.rewardedTaskIDs; ids.insert(record.id); home.rewardedTaskIDs = ids }
        }
        do { try context.save() } catch { record.organizingSteps = old; record.organizingAwardedAt = award; home?.rewardedTaskIDsData = oldRewards; self.error = "进度仍未保存，请重试。" }
    }
    private func appendStep() {
        let title = String(newStep.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
        guard !title.isEmpty else { return }
        let old = record.organizingSteps
        record.organizingSteps = old + [OrganizingStep(title: title)]
        do { try context.save(); newStep = "" } catch { record.organizingSteps = old; self.error = "步骤未保存，请重试。" }
    }
}
