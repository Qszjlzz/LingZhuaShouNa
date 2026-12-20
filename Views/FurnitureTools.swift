import SwiftData
import SwiftUI

struct FurnitureTray: View {
    let room: RoomUnit
    let pieces: [FurniturePlacement]
    let onSave: (FurniturePlacement) -> Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    private let kinds: [FurnitureKind] = [.desk, .wardrobe, .bedside, .cabinet, .shelf, .bed, .table, .shoes]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: type.isAccessibilitySize ? 225 : 138), spacing: 14)], spacing: 14) {
                    ForEach(kinds) { kind in
                        NavigationLink {
                            FurnitureConfiguration(kind: kind, room: room, pieces: pieces, onSave: onSave)
                        } label: {
                            VStack(spacing: 8) {
                                ModelIllustration(name: kind.illustration)
                                    .frame(maxWidth: .infinity).frame(height: 105)
                                    .background((kind == .desk || kind == .bed || kind == .table ? NestStyle.moss : NestStyle.honey)
                                        .opacity(0.11), in: RoundedRectangle(cornerRadius: 19))
                                Text(kind.title).font(.headline).padding(.bottom, 4)
                            }.padding(8).nestPaperSurface()
                        }.buttonStyle(NestSpringButton()).accessibilityIdentifier("add-furniture-\(kind.rawValue)")
                    }
                }.padding(20).foregroundStyle(NestStyle.ink)
            }.background { NestWarmBackdrop() }
                .navigationTitle("添加家具").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
        }.presentationDragIndicator(.visible)
    }
}

private struct FurnitureConfiguration: View {
    let kind: FurnitureKind
    let room: RoomUnit
    let pieces: [FurniturePlacement]
    let onSave: (FurniturePlacement) -> Bool
    @State private var draft: FurniturePlacement?
    @State private var showingPlacement = false
    @State private var name: String
    @State private var notice: String?
    @State private var saving = false
    @Environment(\.colorScheme) private var scheme

    init(kind: FurnitureKind, room: RoomUnit, pieces: [FurniturePlacement], onSave: @escaping (FurniturePlacement) -> Bool) {
        self.kind = kind
        self.room = room
        self.pieces = pieces
        self.onSave = onSave
        let candidate = FurnitureGeometry.firstAvailable(kind: kind, room: room, placements: pieces)
        _draft = State(initialValue: candidate)
        _name = State(initialValue: candidate?.name ?? kind.title)
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var duplicate: Bool { pieces.contains { $0.roomID == room.id && InventoryRecord.normalized($0.name) == InventoryRecord.normalized(trimmed) } }
    private var direction: String { ["正向", "右转", "背向", "左转"][draft?.rotation ?? 0] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let draft {
                    if showingPlacement {
                        placementEditor(draft)
                    } else {
                        ModelIllustration(name: kind.illustration)
                            .padding(18).frame(maxWidth: .infinity).frame(height: 192)
                            .background(RadialGradient(colors: [NestStyle.paper, NestStyle.sand],
                                                       center: .center, startRadius: 10, endRadius: 250),
                                        in: .rect(cornerRadius: 25))
                    }
                    Button(showingPlacement ? "返回家具预览" : "在房间里摆放",
                           systemImage: showingPlacement ? "chevron.backward" : "move.3d") {
                        showingPlacement.toggle()
                        notice = nil
                    }.buttonStyle(NestSecondaryButton()).frame(maxWidth: .infinity)
                        .accessibilityIdentifier("placement-mode")
                    if let notice {
                        Text(notice).font(.subheadline).foregroundStyle(NestStyle.honey)
                            .frame(maxWidth: .infinity).multilineTextAlignment(.center)
                    }
                    HStack {
                        Image(systemName: "pencil").foregroundStyle(NestStyle.violet)
                            .frame(width: 40, height: 40).background(NestStyle.violet.opacity(0.11), in: .rect(cornerRadius: 14))
                        VStack(alignment: .leading, spacing: 6) {
                            Text("家具名称").font(.caption).foregroundStyle(NestStyle.muted)
                            TextField(kind.title, text: $name).font(.headline).submitLabel(.done)
                                .accessibilityIdentifier("furniture-name")
                        }
                    }.padding(14).nestPaperSurface()
                    if duplicate || trimmed.count > 40 {
                        Text(duplicate ? "这里已有同名家具，换个名字吧。" : "名称最多 40 个字。").foregroundStyle(NestStyle.berry)
                    }
                    VStack(spacing: 8) {
                        LabeledContent { Text(room.name) } label: { Label("摆放区域", systemImage: "mappin.and.ellipse") }
                            .frame(minHeight: 44)
                        Divider()
                        Button(action: rotate) {
                            HStack {
                                Label("家具朝向", systemImage: "rotate.right")
                                Spacer()
                                Text(direction).foregroundStyle(NestStyle.muted)
                                Image(systemName: "chevron.right").font(.caption)
                            }.frame(minHeight: 46).contentShape(Rectangle())
                        }.buttonStyle(NestSpringButton()).accessibilityIdentifier("placement-turn").accessibilityValue(direction)
                    }.padding(.horizontal, 16).padding(.vertical, 9).nestPaperSurface()
                } else {
                    ModelIllustration(name: kind.illustration).frame(height: 190).frame(maxWidth: .infinity)
                    Text("这里有点挤").font(.title2.bold())
                    Text("请先挪动房间里的家具，或返回挑一件小一点的。").foregroundStyle(NestStyle.muted)
                }
            }.foregroundStyle(NestStyle.ink).padding(20)
        }.scrollDismissesKeyboard(.interactively)
            .background { NestWarmBackdrop() }
            .navigationTitle("确认家具").navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                Button("保存家具", systemImage: "checkmark") {
                    guard var value = draft, !saving else { return }
                    saving = true
                    value.name = trimmed
                    if !onSave(value) { notice = "房间或位置有变化，请重新选择。"; saving = false }
                }.buttonStyle(NestPrimaryButton())
                    .disabled(draft == nil || trimmed.isEmpty || trimmed.count > 40 || duplicate || saving)
                    .accessibilityIdentifier("save-furniture").padding(18).background(NestStyle.wash)
            }
    }

    private func placementEditor(_ item: FurniturePlacement) -> some View {
        VStack(spacing: 8) {
            MiniatureRoomView(furniture: pieces.filter { $0.roomID == room.id } + [item],
                              room: room, selectedID: item.id, usesBedroomStyle: room.kind == .bedroom,
                              showsPlacementGrid: true, sceneDusk: scheme == .dark, showsAmbientBackdrop: true, onMove: move)
                .frame(height: 264).accessibilityIdentifier("placement-preview")
            Text("拖动家具，或用箭头微调位置。").font(.footnote).foregroundStyle(NestStyle.muted)
            HStack(spacing: 9) {
                adjustment(item, label: "向左", symbol: "arrow.up.left", dx: -0.5, dz: 0)
                adjustment(item, label: "向后", symbol: "arrow.up.right", dx: 0, dz: -0.5)
                adjustment(item, label: "向前", symbol: "arrow.down.left", dx: 0, dz: 0.5)
                adjustment(item, label: "向右", symbol: "arrow.down.right", dx: 0.5, dz: 0)
            }
        }
    }

    private func adjustment(_ item: FurniturePlacement, label: String, symbol: String, dx: Double, dz: Double) -> some View {
        Button { move(item.id, item.x + dx, item.z + dz) } label: {
            Image(systemName: symbol).frame(width: 48, height: 44)
                .background(NestStyle.paper, in: .capsule)
        }.buttonStyle(NestSpringButton()).accessibilityLabel(label)
            .accessibilityIdentifier("adjust-" + symbol)
            .disabled(FurnitureGeometry.moved(item, x: item.x + dx, z: item.z + dz,
                                               room: room, placements: pieces) == nil)
    }

    private func rotate() {
        guard let previous = draft else { return }
        // In a narrow room the next valid direction can be a half turn.
        for step in 1...3 {
            let turn = (previous.rotation + step) % 4
            var value = previous
            value.rotation = turn
            if !FurnitureGeometry.validate(value, room: room, placements: pieces) {
                guard let free = FurnitureGeometry.firstAvailable(kind: kind, room: room, placements: pieces, facing: turn) else { continue }
                value.x = free.x
                value.z = free.z
            }
            draft = value
            notice = nil
            return
        }
    }

    private func move(_ id: UUID, _ x: Double, _ z: Double) {
        guard let placement = draft, placement.id == id else { return }
        guard let result = FurnitureGeometry.moved(placement, x: x, z: z, room: room, placements: pieces) else {
            notice = "这里放不下，换个位置试试。"
            return
        }
        draft = result
        notice = nil
    }
}

struct FurnitureStorageView: View {
    let habitat: HabitatRecord
    let original: FurniturePlacement
    let onSelectionChange: (StorageSlot?) -> Void
    let onDone: () -> Void
    @Query(sort: \InventoryRecord.updatedAt, order: .reverse) private var allItems: [InventoryRecord]
    @State private var adding = false
    @State private var editing = false
    @State private var filter: StorageSlot?
    @Environment(\.dynamicTypeSize) private var type
    private var furniture: FurniturePlacement {
        (try? habitat.decodedLayout())?.furniture?.first { $0.id == original.id } ?? original
    }
    private var items: [InventoryRecord] {
        allItems.filter { $0.habitatID == habitat.id && $0.furnitureID == original.id }
    }
    private var visible: [InventoryRecord] { items.filter { filter == nil || $0.storageSlot == filter } }
    private var label: String? { furniture.sections.first { $0.id == filter }?.name }

    init(habitat: HabitatRecord, furniture: FurniturePlacement, selection: StorageSlot?,
         onSelectionChange: @escaping (StorageSlot?) -> Void, onDone: @escaping () -> Void) {
        self.habitat = habitat
        original = furniture
        self.onSelectionChange = onSelectionChange
        self.onDone = onDone
        _filter = State(initialValue: selection)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if furniture.kind == .wardrobe {
                        WardrobeFrontView(furniture: furniture, selection: $filter)
                    } else {
                        ModelIllustration(name: furniture.kind.illustration).frame(maxWidth: .infinity).frame(height: 160)
                    }
                    if !furniture.sections.isEmpty {
                        NestSlotLayout(spacing: furniture.sections.count > 4 ? 4 : 8) {
                            sectionButton("全部", nil)
                            ForEach(furniture.sections) { section in sectionButton(section.name, section.id) }
                        }
                    }
                    HStack {
                        Text("共 \(visible.count) 件").font(.subheadline).foregroundStyle(NestStyle.muted)
                        Spacer()
                        Button("编辑格位", systemImage: "square.and.pencil") { editing = true }
                            .frame(minHeight: 44).accessibilityIdentifier("edit-sections")
                    }
                    if visible.isEmpty {
                        Text(label.map { "「" + $0 + "」里还没记过物品。" } ?? "这里还没记过物品。")
                            .foregroundStyle(NestStyle.muted).frame(maxWidth: .infinity).padding(.vertical, 22)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: type.isAccessibilitySize ? 214 : 128), spacing: 12)], spacing: 14) {
                            ForEach(visible) { item in
                                NavigationLink { ItemDetailView(record: item) } label: {
                                    VStack(spacing: 8) {
                                        LibraryThumbnail(data: item.imageData, symbol: "shippingbox.fill")
                                        Text(item.name).font(.headline)
                                        Text(furniture.sections.first { $0.id == item.storageSlot }?.name ?? item.category)
                                            .font(.caption).foregroundStyle(NestStyle.muted)
                                    }.frame(maxWidth: .infinity, minHeight: 126).padding(12).nestPaperSurface()
                                }.buttonStyle(NestSpringButton()).accessibilityIdentifier("stored-item-\(item.id)")
                            }
                        }
                    }
                }.padding(20).foregroundStyle(NestStyle.ink)
            }.background { NestWarmBackdrop() }
                .navigationTitle(furniture.name).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("完成", action: onDone).accessibilityIdentifier("storage-done")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("添加物品", systemImage: "plus") { adding = true }.accessibilityIdentifier("storage-add-item")
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    Button(label.map { "记在" + $0 } ?? (items.isEmpty ? "添加第一件物品" : "添加物品"), systemImage: "plus") { adding = true }
                        .buttonStyle(NestPrimaryButton()).accessibilityIdentifier(visible.isEmpty ? "storage-add-first-item" : "storage-add-next")
                        .padding(18).background(NestStyle.wash)
                }
                .sheet(isPresented: $adding) {
                    ItemEditorView(habitatID: habitat.id, roomID: furniture.roomID, furnitureID: furniture.id,
                                   storageSlot: filter, location: furniture.name)
                }
                .sheet(isPresented: $editing, onDismiss: {
                    if !furniture.sections.contains(where: { $0.id == filter }) { filter = nil }
                }) { StructureEditor(home: habitat, source: furniture) }
        }
        .onChange(of: filter) { _, newSlot in onSelectionChange(newSlot) }
    }

    private func sectionButton(_ title: String, _ slot: StorageSlot?) -> some View {
        Button(title) { filter = slot }
            .buttonStyle(NestFilterPill(selected: filter == slot, inset: furniture.sections.count > 4 ? 6 : 14))
            .accessibilityIdentifier("storage-slot-" + (slot?.rawValue ?? "all"))
            .accessibilityAddTraits(filter == slot ? .isSelected : [])
    }
}

private struct StructureEditor: View {
    let home: HabitatRecord
    let source: FurniturePlacement
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var items: [InventoryRecord]
    @State private var fields: [FurnitureSection]
    @FocusState private var newSectionFocused: Bool
    @State private var name = ""
    @State private var message: String?
    @State private var photo: Data?
    @State private var expanded = false
    @State private var pendingDelete: FurnitureSection?
    @State private var saving = false
    private var used: Set<StorageSlot> {
        LocationChanges.usedSlots(habitat: home.id, furniture: source.id, items: items)
    }
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var dirty: Bool { fields != source.sections || !trimmed.isEmpty }
    init(home: HabitatRecord, source: FurniturePlacement) {
        self.home = home
        self.source = source
        _fields = State(initialValue: source.sections)
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    if let photo, let image = UIImage(data: photo) {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 225)
                            .clipShape(RoundedRectangle(cornerRadius: 22)).accessibilityLabel("这次用于核对的照片")
                    }
                    if !fields.isEmpty {
                        VStack(spacing: 6) {
                            ForEach($fields) { $section in
                                let inUse = used.contains(section.id)
                                HStack {
                                    Image(systemName: inUse ? "shippingbox" : "square.grid.2x2").foregroundStyle(NestStyle.honey)
                                    TextField("格位名称", text: $section.name)
                                        .accessibilityIdentifier("edit-section-" + section.id.rawValue)
                                    if section.id.isCustom {
                                        Button("删除空格位", systemImage: "trash", role: .destructive) { pendingDelete = section }
                                            .labelStyle(.iconOnly).frame(width: 44, height: 44).disabled(inUse)
                                            .accessibilityIdentifier("remove-section-" + section.id.rawValue)
                                    }
                                }.frame(minHeight: 48)
                                if section.id != fields.last?.id { Divider() }
                            }
                        }.padding(.horizontal, 15).padding(.vertical, 9).nestPaperSurface()
                        Text("内置格位可以改名。存有物品或已有移位计划的格位会保留。").font(.caption).foregroundStyle(NestStyle.muted)
                    }
                    Text("新格位").font(.headline)
                    TextField("例如，右下抽屉", text: $name).padding(16).nestPaperSurface()
                        .accessibilityIdentifier("new-section-name")
                        .focused($newSectionFocused).submitLabel(.done)
                        .onSubmit { if !trimmed.isEmpty { append() } }
                    Button("添加格位", systemImage: "plus", action: append)
                        .buttonStyle(NestSecondaryButton()).disabled(trimmed.isEmpty)
                        .accessibilityIdentifier("append-section")
                    DisclosureGroup("拍照核对", isExpanded: $expanded) {
                        Text("只供本次对照，退出编辑后不会保存照片。").font(.caption).foregroundStyle(NestStyle.muted)
                        OrganizingPhotoControls(subject: "家具内部") { photo = $0 }
                    }.padding(16).nestPaperSurface()
                }.padding(20).foregroundStyle(NestStyle.ink)
            }.scrollDismissesKeyboard(.interactively).background { NestWarmBackdrop() }
                .safeAreaInset(edge: .bottom) {
                    Button("保存并查看", systemImage: "checkmark", action: save)
                        .buttonStyle(NestPrimaryButton()).disabled(saving)
                        .accessibilityIdentifier("save-structure").padding(18).background(NestStyle.wash)
                }
                .navigationTitle("内部结构").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
                .confirmationDialog("移除这个空格位？", isPresented: Binding(get: { pendingDelete != nil },
                     set: { if !$0 { pendingDelete = nil } }), titleVisibility: .visible, presenting: pendingDelete) { value in
                    Button("移除「\(value.name)」", role: .destructive) {
                        if !used.contains(value.id) { fields.removeAll { $0.id == value.id } }
                    }
                    Button("取消", role: .cancel) {}
                }
                .alert("格位还没有保存", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                    Button("知道了", role: .cancel) {}
                } message: { Text(message ?? "") }
        }.interactiveDismissDisabled(dirty)
    }

    private func append() {
        guard !trimmed.isEmpty, trimmed.count <= 40, !fields.contains(where: {
            InventoryRecord.normalized($0.name) == InventoryRecord.normalized(trimmed)
        }) else { message = LocationChanges.Failure.invalidSections.localizedDescription; return }
        newSectionFocused = false
        fields.append(.init(id: .custom(), name: trimmed))
        name = ""
    }

    private func save() {
        guard !saving else { return }
        if !trimmed.isEmpty { append() }
        guard message == nil else { return }
        saving = true
        do {
            try LocationChanges.edit(source, sections: fields, in: home, context: context)
            dismiss()
        } catch { saving = false; message = error.localizedDescription }
    }
}
