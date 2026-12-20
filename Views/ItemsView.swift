import SwiftUI
import SwiftData
import AVFoundation

struct ItemsView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query(sort: \InventoryRecord.updatedAt, order: .reverse) private var records: [InventoryRecord]
    @Query private var habitats: [HabitatRecord]
    @State private var showingAdd = false
    @State private var searchText = ""
    @State private var selectedCategory: String?
    @State private var pendingOnly = false
    @State private var manageCategories = false
    @State private var filters = false
    @State private var archived = false
    @State private var alphabetical = false
    @State private var withPhoto = false
    @State private var state: ItemState?

    private func clearFilters() {
        pendingOnly = false; archived = false; selectedCategory = nil
        withPhoto = false; searchText = ""; state = nil
    }

    private var categories: [String] { Array(Set(records.map(\.category))).sorted() }
    private var filtered: [InventoryRecord] {
        let term = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let values = records.filter { item in
            (archived == (item.stateRaw == ItemState.archived.rawValue)) &&
            (!withPhoto || item.imageData != nil) &&
            (state == nil || (item.stateRaw ?? ItemState.inUse.rawValue) == state?.rawValue) &&
            (!pendingOnly || item.isPendingPlacement) && (selectedCategory == nil || item.category == selectedCategory) &&
            (term.isEmpty || item.name.localizedStandardContains(term) || item.category.localizedStandardContains(term) ||
             item.location.localizedStandardContains(term) || LibraryItemLocation.displayName(for: item, in: habitats).localizedStandardContains(term) ||
             item.note.localizedStandardContains(term))
        }
        return alphabetical ? values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } : values
    }

    var body: some View {
        NavigationStack {
            Group {
                if records.isEmpty {
                    NestLibraryEmptyState(title: "东西放在哪，记在这里", detail: "给物品分个类，再记下位置，下次就更好找了。",
                                          symbol: "shippingbox", actionTitle: "记下第一件") { showingAdd = true }
                } else {
                    VStack(spacing: 0) {
                        categoryFilter
                        if filtered.isEmpty {
                            ContentUnavailableView {
                                Label("没有找到物品", systemImage: "magnifyingglass")
                            } description: {
                                Text("试试其他名称、分类或存放位置。")
                            } actions: {
                                Button("清空搜索和筛选", action: clearFilters).buttonStyle(NestSecondaryButton())
                            }
                        } else {
                            itemGrid
                        }
                    }
                }
            }
            .background { NestWarmBackdrop() }
            .navigationTitle(archived ? "已归档" : "我的物品").navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "找名称、分类或存放位置")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu("筛选和分类", systemImage: "line.3.horizontal.decrease") {
                        Button("筛选排序", systemImage: "slider.horizontal.3") { filters = true }.accessibilityIdentifier("inventory-filters")
                        Button("分类管理", systemImage: "tag") { manageCategories = true }.accessibilityIdentifier("inventory-categories")
                        Button(archived ? "查看使用中" : "查看归档", systemImage: "archivebox") {
                            let wasArchived = archived
                            clearFilters()
                            archived = !wasArchived
                        }
                    }.accessibilityIdentifier("inventory-options")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("添加物品", systemImage: "plus") { showingAdd = true }.accessibilityIdentifier("add-item")
                }
            }
            .sheet(isPresented: $showingAdd) { ItemEditorView() }
            .sheet(isPresented: $manageCategories) { CategoryManager() }
            .sheet(isPresented: $filters) {
                NavigationStack {
                    Form {
                        Section("显示") {
                            Toggle("仅待归位", isOn: $pendingOnly)
                            Toggle("仅有照片", isOn: $withPhoto)
                            if !archived {
                                Picker("物品状态", selection: $state) {
                                    Text("全部").tag(Optional<ItemState>.none)
                                    ForEach(ItemState.allCases.filter { $0 != .archived }, id: \.self) { value in
                                        Text(value.rawValue).tag(Optional(value))
                                    }
                                }
                            }
                        }.listRowBackground(NestStyle.paper)
                        Section("顺序") {
                            Picker("排序", selection: $alphabetical) {
                                Text("最近更新").tag(false)
                                Text("按名称").tag(true)
                            }.pickerStyle(.segmented)
                        }.listRowBackground(NestStyle.paper)
                        Button("清空条件") { clearFilters(); alphabetical = false }.listRowBackground(NestStyle.paper)
                    }.nestFormBackdrop().navigationTitle("筛选排序").navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { filters = false } } }
                }.presentationDetents([.medium, .large])
            }
            .onChange(of: categories) { _, values in
                if let selectedCategory, !values.contains(selectedCategory) { self.selectedCategory = nil }
            }
        }
    }

    private var itemGrid: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .topLeading),
                                     count: typeSize.isAccessibilitySize ? 1 : 2), spacing: 18) {
                ForEach(filtered) { item in
                    let location = LibraryItemLocation.displayName(for: item, in: habitats)
                    NavigationLink { ItemDetailView(record: item) } label: {
                        InventoryCard(item: item, location: location)
                    }
                    .buttonStyle(NestSpringButton())
                    .accessibilityLabel([item.name, item.category, location].filter { !$0.isEmpty }.joined(separator: "，"))
                    .accessibilityIdentifier("item-\(item.id)")
                }
            }.padding(.horizontal, 20).padding(.top, 2).padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var categoryFilter: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterButton("全部", value: nil)
                Button { pendingOnly.toggle() } label: {
                    Label("待归位", systemImage: pendingOnly ? "checkmark.circle.fill" : "circle")
                }.buttonStyle(NestFilterPill(selected: pendingOnly)).accessibilityIdentifier("pending-items-filter")
                ForEach(categories, id: \.self) { category in filterButton(category, value: category) }
            }.padding(.horizontal, 20).padding(.vertical, 10)
        }
    }

    private func filterButton(_ title: String, value: String?) -> some View {
        Button(title) { selectedCategory = value; if value == nil { pendingOnly = false } }
            .buttonStyle(NestFilterPill(selected: selectedCategory == value))
    }
}

private struct InventoryCard: View {
    let item: InventoryRecord
    let location: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            cover
            Text(item.name).font(.system(.headline, design: .rounded)).foregroundStyle(NestStyle.ink)
                .lineLimit(2)
            Text(item.category).font(.caption).foregroundStyle(NestStyle.moss)
                .lineLimit(1)
            if !location.isEmpty {
                Label(location, systemImage: item.isPendingPlacement ? "clock" : "mappin")
                    .font(.caption).foregroundStyle(NestStyle.muted).lineLimit(2)
            }
            if item.plannedLocation != nil {
                Label("有移位计划", systemImage: "arrow.right").font(.caption).foregroundStyle(NestStyle.honey)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(12).nestPaperSurface()
            .contentShape(Rectangle())
    }

    private var cover: some View {
        Rectangle().fill(NestStyle.wash).aspectRatio(1.16, contentMode: .fit)
            .overlay {
                if let data = item.imageData, let image = LibraryImageData.thumbnail(data, maxPixel: 580) {
                    GeometryReader { geometry in
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(width: geometry.size.width, height: geometry.size.height)
                    }
                } else {
                    Image(systemName: "shippingbox").font(.system(.title, design: .rounded))
                        .foregroundStyle(NestStyle.moss)
                }
            }
            .clipShape(.rect(cornerRadius: 18))
            .overlay(alignment: .topLeading) {
                if item.isPendingPlacement {
                    Text("待归位").font(.caption.weight(.semibold))
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .foregroundStyle(NestStyle.actionTint).background(NestStyle.paper, in: .capsule)
                        .padding(8)
                }
            }
            .padding(.bottom, 3)
            .accessibilityHidden(true)
    }
}

struct ItemDetailView: View {
    let record: InventoryRecord
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var habitats: [HabitatRecord]
    @State private var showingEdit = false
    @State private var showingDelete = false
    @State private var position = false
    @State private var picked: InventoryPlacement?
    @State private var reviewing: InventoryPlacement?
    @State private var statePicker = false
    @State private var archive = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let data = record.imageData, let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFit().padding(14)
                        .frame(maxWidth: .infinity).frame(height: record.plannedLocation == nil ? 226 : 152)
                        .background(RadialGradient(colors: [NestStyle.paper, NestStyle.sand],
                                                   center: .center, startRadius: 20, endRadius: 270),
                                    in: .rect(cornerRadius: 26))
                        .accessibilityLabel(record.name + "的照片")
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(record.category).font(.caption.bold()).foregroundStyle(NestStyle.honey)
                        .padding(.vertical, 6).padding(.horizontal, 12)
                        .background(NestStyle.sky.opacity(0.55), in: .capsule)
                        .accessibilityIdentifier("item-detail-category")
                    Text(record.name).font(.system(.title, design: .rounded, weight: .bold)).textSelection(.enabled)
                    if !record.note.isEmpty {
                        Text(record.note).font(.body).foregroundStyle(NestStyle.muted).textSelection(.enabled)
                    }
                }
                VStack(alignment: .leading, spacing: 13) {
                    HStack(spacing: 13) {
                        detailIcon("mappin.and.ellipse", tint: NestStyle.berry)
                        VStack(alignment: .leading, spacing: 5) {
                            Text("当前位置").font(.subheadline.bold())
                            Text(displayedLocation.isEmpty ? "待归位" : displayedLocation)
                                .foregroundStyle(NestStyle.muted).font(.subheadline)
                                .accessibilityIdentifier("item-detail-location")
                        }
                        Spacer(minLength: 0)
                    }.frame(minHeight: 44)
                    locationLink
                    Divider()
                    Button { statePicker = true } label: {
                        HStack(spacing: 13) {
                            detailIcon("checkmark", tint: NestStyle.moss)
                            VStack(alignment: .leading, spacing: 5) {
                                Text("物品状态").font(.subheadline.bold())
                                Text(record.stateRaw ?? ItemState.inUse.rawValue)
                                    .foregroundStyle(NestStyle.muted).font(.subheadline)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(NestStyle.muted)
                        }.multilineTextAlignment(.leading).frame(minHeight: 44).contentShape(.rect)
                    }.buttonStyle(NestSpringButton())
                        .accessibilityLabel("物品状态")
                        .accessibilityValue(record.stateRaw ?? ItemState.inUse.rawValue)
                        .accessibilityHint("轻点修改状态")
                        .accessibilityIdentifier("set-item-state")
                }.padding(16).nestPaperSurface()
                if let plan = record.plannedLocation {
                    let target = plan.resolved(in: habitats.filter { $0.archivedAt == nil })
                    VStack(alignment: .leading, spacing: 11) {
                        Label("计划位置", systemImage: "clock").font(.subheadline.bold()).foregroundStyle(NestStyle.honey)
                        Text(target?.location ?? "位置已变更，需重新选择").accessibilityIdentifier("item-plan")
                        if let target {
                            Button("按计划归位", systemImage: "checkmark.circle") { reviewing = target }
                                .buttonStyle(NestPrimaryButton()).accessibilityIdentifier("follow-plan")
                        }
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 12) { planActions }
                            VStack(spacing: 6) { planActions }
                        }.frame(maxWidth: .infinity)
                    }.padding(16).nestPaperSurface()
                } else {
                    Button("移位或归位", systemImage: "arrow.left.arrow.right") { position = true }
                        .buttonStyle(NestPrimaryButton()).accessibilityIdentifier("move-item")
                }
            }.padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24).foregroundStyle(NestStyle.ink)
                .frame(maxWidth: 600).frame(maxWidth: .infinity)
        }.background { NestWarmBackdrop() }
        .navigationTitle("物品详情").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("编辑", systemImage: "pencil") { showingEdit = true }
                    if record.stateRaw == ItemState.archived.rawValue {
                        Button("恢复物品", systemImage: "arrow.uturn.backward") { updateState(.inUse) }
                    } else {
                        Button("归档物品", systemImage: "archivebox") { archive = true }
                    }
                    Button("删除物品", systemImage: "trash", role: .destructive) { showingDelete = true }
                } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel("物品操作")
            }
        }
        .sheet(isPresented: $showingEdit) { ItemEditorView(record: record) }
        .sheet(isPresented: $position, onDismiss: { reviewing = picked; picked = nil }) {
            PlacementPicker(original: record.placement) { picked = $0 }
        }
        .sheet(item: $reviewing) { value in MoveReview(item: record, target: value) }
        .confirmationDialog("修改物品状态", isPresented: $statePicker, titleVisibility: .visible) {
            ForEach(ItemState.allCases.filter { $0 != .archived }, id: \.self) { state in
                Button(state.rawValue) { updateState(state) }
            }
        }
        .confirmationDialog("归档后可在物品库的归档中找回。", isPresented: $archive, titleVisibility: .visible) {
            Button("确认归档") { updateState(.archived) }
        }
        .confirmationDialog("删除这件物品记录？", isPresented: $showingDelete, titleVisibility: .visible) {
            Button("删除物品", role: .destructive) { delete() }
        }
        .alert("没有保存成功", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("知道了", role: .cancel) {}
        } message: { Text(errorMessage ?? "") }
    }

    @ViewBuilder private var planActions: some View {
        Button("更换位置", systemImage: "arrow.left.arrow.right") { position = true }
            .buttonStyle(NestSecondaryButton()).accessibilityIdentifier("move-item")
        Button("取消计划") { record.plannedLocationData = nil; persist() }
            .buttonStyle(NestSecondaryButton()).accessibilityIdentifier("cancel-plan")
    }

    private func detailIcon(_ symbol: String, tint: Color) -> some View {
        Image(systemName: symbol).font(.headline).foregroundStyle(tint)
            .frame(width: 40, height: 40).background(tint.opacity(0.13), in: .rect(cornerRadius: 14))
            .accessibilityHidden(true)
    }

    @ViewBuilder private var locationLink: some View {
        if let habitat = habitats.first(where: { $0.id == record.habitatID && $0.archivedAt == nil }),
           let roomID = record.roomID, !record.isPendingPlacement,
           record.placement.resolved(in: [habitat]) != nil {
            NavigationLink {
                HabitatHouseView(record: habitat, initialRoomID: roomID, initialFurnitureID: record.furnitureID, initialStorageSlot: record.storageSlot)
            } label: {
                HStack {
                    Label("去存放位置", systemImage: "location")
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption)
                }.frame(minHeight: 44).contentShape(.rect).foregroundStyle(NestStyle.moss).font(.subheadline.bold())
            }.buttonStyle(NestSpringButton()).accessibilityIdentifier("locate-item")
        }
    }

    private var displayedLocation: String { LibraryItemLocation.displayName(for: record, in: habitats) }

    private func updateState(_ value: ItemState) {
        let wasArchived = record.stateRaw == ItemState.archived.rawValue
        record.stateRaw = value.rawValue
        persist()
        if errorMessage == nil && (wasArchived || value == .archived) { dismiss() }
    }
    private func persist() {
        record.updatedAt = Date()
        do { try context.save() }
        catch { context.rollback(); errorMessage = "修改没有保存，请再试一次。" }
    }
    private func delete() {
        context.delete(record)
        do { try context.save(); dismiss() }
        catch { context.rollback(); errorMessage = "物品记录还在，请稍后再试。" }
    }
}

struct ItemEditorView: View {
    @State private var record: InventoryRecord?
    private let originalDraft: ItemDraft?
    private let sourceCapture: UUID?
    private let originalPhoto: Data?
    private let onSaved: (() -> Void)?
    @Environment(\.isDemoAccount) private var isDemo
    @AppStorage(NestLocal.categories) private var extraCategories = ""
    @State private var duplicate = false
    @State private var leaving = false
    @State private var positionPicker = false
    @State private var changed = false
    @State private var finished = false
    @State private var draftID = UUID()
    private var matches: [InventoryRecord] { records.filter { $0.id != record?.id && $0.matches(validName) } }
    private var input: ItemDraft {
        ItemDraft(id: draftID, name: name, category: category, note: note, image: imageData,
                  placement: InventoryPlacement(habitat: habitatID, room: roomID, furniture: furnitureID, slot: slot, location: location),
                  capture: sourceCapture, originalPhoto: originalPhoto, edited: record?.id, created: .distantPast)
    }
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \InventoryRecord.category) private var records: [InventoryRecord]
    @Query(sort: \HabitatRecord.createdAt) private var habitats: [HabitatRecord]
    @State private var name: String
    @State private var category: String
    @State private var location: String
    @State private var note: String
    @State private var imageData: Data?
    @State private var habitatID: UUID?
    @State private var roomID: UUID?
    @State private var furnitureID: UUID?
    @State private var slot: StorageSlot?
    @State private var showingItemCamera = false
    @State private var loadingPhoto = false
    @State private var errorMessage: String?
    private let suggestedCategories = ["书籍", "电子产品", "文具", "衣物", "玩偶杂物", "待丢弃", "收纳工具"]

    init(record: InventoryRecord? = nil, habitatID: UUID? = nil, roomID: UUID? = nil,
         furnitureID: UUID? = nil, drawer: DeskDrawer? = nil, storageSlot: StorageSlot? = nil, location: String = "", imageData: Data? = nil,
         suggestedName: String = "", sourceCapture: UUID? = nil, originalPhoto: Data? = nil, draft: ItemDraft? = nil, onSaved: (() -> Void)? = nil) {
        _record = State(initialValue: record)
        self.originalDraft = draft
        self.sourceCapture = draft?.capture ?? sourceCapture
        self.originalPhoto = draft?.originalPhoto ?? originalPhoto
        self.onSaved = onSaved
        _draftID = State(initialValue: draft?.id ?? UUID())
        _name = State(initialValue: draft?.name ?? record?.name ?? suggestedName)
        _category = State(initialValue: draft?.category ?? record?.category ?? "")
        _location = State(initialValue: draft?.placement.location ?? record?.location ?? location)
        _note = State(initialValue: draft?.note ?? record?.note ?? "")
        _imageData = State(initialValue: draft != nil ? draft?.image : record?.imageData ?? imageData)
        _habitatID = State(initialValue: draft != nil ? draft?.placement.habitat : record?.habitatID ?? habitatID)
        _roomID = State(initialValue: draft != nil ? draft?.placement.room : record?.roomID ?? roomID)
        _furnitureID = State(initialValue: draft != nil ? draft?.placement.furniture : record?.furnitureID ?? furnitureID)
        let previous = record?.storageSlot ?? storageSlot ?? drawer.flatMap { StorageSlot(rawValue: "desk-" + $0.rawValue) }
        _slot = State(initialValue: draft != nil ? draft?.placement.slot : previous)
    }

    private var validName: String { String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100)) }

    var body: some View {
        NavigationStack {
            Form {
                Section("这是什么") {
                    TextField("物品名称", text: $name).accessibilityIdentifier("item-name")
                    HStack {
                        TextField("分类（可不填）", text: $category).accessibilityIdentifier("item-category")
                        Menu {
                            ForEach(categoryOptions, id: \.self) { value in
                                Button(value) { category = value }
                            }
                        } label: { Image(systemName: "chevron.down.circle").frame(minWidth: 44, minHeight: 44) }
                            .accessibilityLabel("选择已有分类")
                    }
                }
                Section("放在哪里") {
                    Button {
                        positionPicker = true
                    } label: {
                        Label(habitatID == nil ? "选择空间与位置" : "更换位置", systemImage: "mappin.and.ellipse")
                    }.accessibilityIdentifier("pick-position")
                    locationPicker
                }.listRowBackground(NestStyle.paper)
                Section("物品照片") {
                    LibraryPhotoPicker(data: $imageData, loading: $loadingPhoto, errorMessage: $errorMessage)
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button("拍摄物品", systemImage: "camera") {
                            Task { @MainActor in
                                let status = AVCaptureDevice.authorizationStatus(for: .video)
                                let allowed = status == .authorized ? true : status == .notDetermined ? await AVCaptureDevice.requestAccess(for: .video) : false
                                if allowed { showingItemCamera = true }
                                else { errorMessage = "请在系统设置中允许相机访问，或使用相册选择照片。" }
                            }
                        }
                    }
                }
                Section("备注") {
                    TextField("颜色、用途，或其他方便找到它的信息", text: $note, axis: .vertical).lineLimit(3...8)
                        .accessibilityIdentifier("item-note")
                }
            }.nestFormBackdrop()
            .navigationTitle(record == nil ? "记下物品" : "编辑物品").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { if changed { leaving = true } else { dismiss() } }.accessibilityIdentifier("cancel-item")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        if !matches.isEmpty && record?.matches(validName) != true { duplicate = true }
                        else { save() }
                    }.disabled(validName.isEmpty || loadingPhoto || finished).accessibilityIdentifier("save-item")
                }
            }
            .alert("暂时没有保存", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("知道了", role: .cancel) {}
            } message: { Text(errorMessage ?? "") }
            .fullScreenCover(isPresented: $showingItemCamera) {
                GuidedCamera(subject: "单件") { image in
                    if let data = image?.jpegData(compressionQuality: 0.9) {
                        if let scaled = LibraryImageData.downsample(data) { imageData = scaled }
                        else { errorMessage = "这张照片无法读取，请重试。" }
                    }
                    showingItemCamera = false
                }.ignoresSafeArea()
            }
        }.interactiveDismissDisabled(loadingPhoto || changed)
            .onChange(of: input) { _, _ in changed = true }
            .sheet(isPresented: $positionPicker) {
                PlacementPicker(original: input.placement) { choice in
                    habitatID = choice.habitat; roomID = choice.room; furnitureID = choice.furniture
                    slot = choice.slot; location = choice.location
                }
            }
            .sheet(isPresented: $duplicate) {
                SimilarItemReview(input: input, matches: matches) { existing in
                    record = existing
                    name = existing.name; category = existing.category; note = existing.note
                    location = existing.location; habitatID = existing.habitatID
                    roomID = existing.roomID; furnitureID = existing.furnitureID; slot = existing.storageSlot
                    imageData = existing.imageData
                    duplicate = false
                } add: {
                    duplicate = false
                    save()
                }
            }
            .confirmationDialog("保存这次填写的内容？", isPresented: $leaving, titleVisibility: .visible) {
                if !isDemo {
                    Button("存为草稿") {
                        var draft = input
                        draft.created = Date()
                        do { try NestDrafts.save(draft, id: draft.id, kind: "items"); dismiss() }
                        catch { errorMessage = "未能保存草稿，请重试。" }
                    }.accessibilityIdentifier("draft-item")
                }
                Button("放弃这次修改", role: .destructive) { dismiss() }
                Button("继续填写", role: .cancel) {}
            }
    }

    private var categoryOptions: [String] {
        let extra = isDemo ? [] : extraCategories.components(separatedBy: "\n")
        return Set(suggestedCategories + records.map(\.category) + extra).subtracting([""]).sorted()
    }

    private func complete() {
        finished = true
        if let originalDraft { try? NestDrafts.remove(originalDraft.id, kind: "items") }
        dismiss()
        onSaved?()
    }

    private var locationChoices: [FurnitureLocationChoice] {
        habitats.filter { $0.archivedAt == nil || $0.id == habitatID }.flatMap { habitat in
            guard let layout = try? habitat.decodedLayout(), layout.isValid else { return [FurnitureLocationChoice]() }
            return (layout.furniture ?? []).compactMap { furniture in
                guard let room = layout.rooms.first(where: { $0.id == furniture.roomID }) else { return nil }
                return FurnitureLocationChoice(habitatID: habitat.id, roomID: room.id, furnitureID: furniture.id,
                    title: "\(habitat.name) · \(room.name) · \(furniture.name)", symbol: furniture.kind.symbol, entries: furniture.sections)
            }
        }
    }

    private var selectedLocation: FurnitureLocationChoice? {
        locationChoices.first { $0.habitatID == habitatID && $0.roomID == roomID && $0.furnitureID == furnitureID }
    }

    private var displayedLocation: String {
        let base = selectedLocation?.title ?? (furnitureID == nil ? "选择家具" : location)
        return locationWithDrawer(base)
    }

    private func locationWithDrawer(_ base: String) -> String {
        guard furnitureID != nil, let slot else { return base }
        let name = selectedLocation?.entries.first(where: { $0.id == slot })?.name ?? slot.title
        return base.hasSuffix(" · " + name) ? base : base + " · " + name
    }

    @ViewBuilder private var locationPicker: some View {
        if !locationChoices.isEmpty || furnitureID != nil {
            Menu {
                Button("手动记位置", systemImage: "pencil") {
                    if furnitureID != nil { location = displayedLocation }
                    habitatID = nil; roomID = nil; furnitureID = nil
                    slot = nil
                }
                ForEach(locationChoices) { choice in
                    Button(choice.title, systemImage: choice.symbol) {
                        if habitatID != choice.habitatID || roomID != choice.roomID || furnitureID != choice.furnitureID {
                            slot = nil
                        }
                        habitatID = choice.habitatID; roomID = choice.roomID; furnitureID = choice.furnitureID
                        location = choice.title
                    }.accessibilityIdentifier("item-location-choice-\(choice.furnitureID)")
                }
            } label: {
                LabeledContent("收纳家具") {
                    Text(displayedLocation)
                        .multilineTextAlignment(.trailing)
                }
            }.accessibilityIdentifier("item-location-picker")
        }
        if let choice = selectedLocation, !choice.entries.isEmpty {
            Picker("收纳格位", selection: $slot) {
                Text("家具内（未细分）").tag(Optional<StorageSlot>.none)
                ForEach(choice.entries) { value in Text(value.name).tag(Optional(value.id)) }
            }.accessibilityIdentifier("item-slot-picker")
        }
        if habitatID != nil && furnitureID == nil {
            Text(location).foregroundStyle(NestStyle.muted)
        } else if furnitureID == nil {
            TextField("例如：书桌左侧抽屉", text: $location).accessibilityIdentifier("item-location")
        } else {
            Label("家具挪动后，物品会跟着它。", systemImage: "link")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func save() {
        guard !validName.isEmpty, !finished else { return }
        if habitatID != nil, input.placement.resolved(in: habitats) == nil {
            errorMessage = "原来的位置已变更，请重新选择。"; return
        }
        let trimmedCategory = String(category.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        let storedCategory = trimmedCategory.isEmpty ? "未分类" : trimmedCategory
        let baseLocation = input.placement.resolved(in: habitats)?.location ?? location
        let drawerLocation = locationWithDrawer(baseLocation)
        let storedLocation = String(drawerLocation.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
        let storedSlot = furnitureID == nil ? nil : slot
        let storedDrawer = storedSlot?.deskDrawer?.rawValue
        let storedNote = String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(5000))
        if let record {
            let updatedPlace = InventoryPlacement(habitat: habitatID, room: roomID, furniture: furnitureID,
                                                  slot: storedSlot, location: storedLocation)
            let moved = !record.placement.isSamePlace(as: updatedPlace)
            record.name = validName; record.category = storedCategory; record.location = storedLocation
            record.note = storedNote; record.imageData = imageData; record.updatedAt = Date()
            record.habitatID = habitatID; record.roomID = roomID; record.furnitureID = furnitureID
            record.storageSlot = storedSlot
            if moved {
                record.placementStatusRaw = updatedPlace.isEmpty ? "pending" : "stored"
                record.plannedLocationData = nil
            }
            do { try context.save(); complete() }
            catch {
                context.rollback()
                errorMessage = "修改仍留在页面里，请稍后重试。"
            }
        } else {
            let newRecord = InventoryRecord(name: validName, category: storedCategory, location: storedLocation, note: storedNote,
                imageData: imageData, habitatID: habitatID, roomID: roomID, furnitureID: furnitureID, deskDrawerRaw: storedDrawer)
            newRecord.storageSlot = storedSlot
            newRecord.sourceCaptureID = sourceCapture
            newRecord.placementStatusRaw = furnitureID == nil && storedLocation.isEmpty ? "pending" : "stored"
            if let originalPhoto, let sourceCapture {
                let photo = CaptureRecord(imageData: originalPhoto)
                photo.id = sourceCapture
                context.insert(photo)
            }
            context.insert(newRecord)
            do { try context.save(); complete() }
            catch { context.rollback(); errorMessage = "内容仍留在页面里，请稍后重试。" }
        }
    }
}

private struct FurnitureLocationChoice: Identifiable {
    var id: String { "\(habitatID)-\(furnitureID)" }
    let habitatID: UUID
    let roomID: UUID
    let furnitureID: UUID
    let title: String
    let symbol: String
    let entries: [FurnitureSection]
}
