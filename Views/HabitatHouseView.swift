import SwiftUI
import SwiftData

/// The usable room sits between the lightweight introduction and the item library.
struct HabitatHouseView: View {
    let record: HabitatRecord
    let initialFurnitureID: UUID?
    let initialStorageSlot: StorageSlot?

    init(record: HabitatRecord, initialRoomID: UUID? = nil, initialFurnitureID: UUID? = nil,
         initialStorageSlot: StorageSlot? = nil, startAddingFurniture: Bool = false) {
        self.record = record
        self.initialFurnitureID = initialFurnitureID
        self.initialStorageSlot = initialStorageSlot
        _roomID = State(initialValue: initialRoomID)
        _showingAdd = State(initialValue: startAddingFurniture)
    }

    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.colorScheme) private var systemScheme
    @AppStorage(NestStyle.spaceLightingKey) private var lighting = "system"
    @Query private var items: [InventoryRecord]
    @Query(sort: \CaptureRecord.createdAt, order: .reverse) private var captures: [CaptureRecord]
    @State private var roomID: UUID?
    @State private var selectedID: UUID?
    @State private var showingAdd = false
    @State private var showingLayout = false
    @State private var storageList: StorageListEntry?
    @State private var undoLayout: HabitatLayout?
    @State private var notice: String?
    @State private var saveError = false
    @State private var showingFirstItem = false
    @State private var renaming: FurniturePlacement?
    @State private var showingDeleteFurniture = false
    @State private var consumedInitialFurniture = false
    @State private var focusedWardrobeID: UUID?
    @State private var openWardrobeZones: Set<BedroomWardrobeZone> = []
    @State private var highlightedWardrobeSlot: BedroomWardrobeSlot?
    @State private var focusedDeskID: UUID?
    @State private var openDeskDrawer: DeskDrawer?
    @State private var deskEntry: DeskEntry?
    @State private var openedItem: InventoryRecord?
    @State private var wardrobeEntry: WardrobeEntry?
    @State private var organizingTarget: OrganizingTarget?
    @State private var organizingPhoto: CaptureRecord?

    private var layout: HabitatLayout? { try? record.decodedLayout() }
    private var rooms: [RoomUnit] { layout?.rooms ?? [] }
    private var room: RoomUnit? { rooms.first { $0.id == roomID } ?? rooms.first }
    private var furniture: [FurniturePlacement] { (layout?.furniture ?? []).filter { $0.roomID == room?.id } }
    private var selected: FurniturePlacement? { furniture.first { $0.id == selectedID } }
    private var focusedWardrobe: FurniturePlacement? { furniture.first { $0.id == focusedWardrobeID } }
    private var focusedDesk: FurniturePlacement? { furniture.first { $0.id == focusedDeskID } }
    private var isFamilyBedroom: Bool { record.kind == .home && room?.kind == .bedroom }
    private var isDusk: Bool { NestStyle.isSpaceDusk(lighting, systemScheme: systemScheme) }
    private var itemsWithoutFurniture: [InventoryRecord] {
        items.filter { $0.habitatID == record.id && $0.roomID == room?.id && $0.furnitureID == nil }
    }

    var body: some View {
        GeometryReader { geometry in
          ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if focusedWardrobeID == nil && focusedDeskID == nil && !rooms.isEmpty { roomPicker }
                if let room {
                    roomScene(room, deskHeight: max(340, geometry.size.height - 24))
                    if let focusedWardrobe {
                        wardrobeControls(focusedWardrobe)
                    } else if focusedDeskID == nil {
                        if let selected { selectionCard(selected).transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom))) }
                        if furniture.isEmpty { welcomeCard }
                        roomOrganizing(room)
                        if !furniture.isEmpty { furnitureList }
                        if !itemsWithoutFurniture.isEmpty { looseItemList }
                    }
                } else {
                    ContentUnavailableView("留一点空白也很好", systemImage: "house", description: Text("在右上角的户型里添加一个房间，就能开始布置。"))
                }
            }
            .padding(.horizontal, focusedDeskID == nil ? 22 : 13)
            .padding(.top, 10).padding(.bottom, focusedDeskID == nil ? 30 : 10)
          }
          .scrollDisabled(focusedDeskID != nil)
        }
        .background { NestWarmBackdrop() }
        .navigationTitle(room?.name ?? record.name).navigationBarTitleDisplayMode(.inline)
        .toolbar(focusedDeskID == nil ? .automatic : .hidden, for: .navigationBar)
        .toolbar(focusedDeskID == nil ? .automatic : .hidden, for: .tabBar)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button(isDusk ? "切到白天" : "切到夜晚", systemImage: isDusk ? "sun.max" : "moon.stars") {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) { lighting = isDusk ? "day" : "dusk" }
                }.labelStyle(.iconOnly).accessibilityIdentifier("room-lighting")
                if undoLayout != nil && focusedWardrobeID == nil && focusedDeskID == nil {
                    Button("撤销家具布置", systemImage: "arrow.uturn.backward", action: undo)
                        .labelStyle(.iconOnly).accessibilityIdentifier("undo-furniture")
                } else if furniture.isEmpty {
                    Button("添加真实家具", systemImage: "plus") { showingAdd = true }
                        .disabled(room == nil).accessibilityIdentifier("add-furniture")
                }
                Button("调整户型", systemImage: "square.grid.2x2") { showingLayout = true }
                    .accessibilityIdentifier("edit-house-layout")
            }
        }
        .sheet(isPresented: $showingAdd) {
            if let room {
                FurnitureTray(room: room, pieces: layout?.furniture ?? [], onSave: add)
            }
        }
        .sheet(item: $storageList, onDismiss: { undoLayout = nil }) { entry in
            FurnitureStorageView(habitat: record, furniture: entry.furniture, selection: entry.slot) { slot in
                focusStorageSlot(slot, in: entry.furniture.id)
            } onDone: {
                storageList = nil
            }
        }
        .sheet(isPresented: $showingFirstItem) {
            ItemEditorView(habitatID: record.id, roomID: room?.id,
                location: "\(record.name) · \(room?.name ?? "")")
        }
        .sheet(item: $openedItem) { item in
            NavigationStack { ItemDetailView(record: item)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("放回原处") { openedItem = nil } } }
            }
        }
        .sheet(item: $deskEntry) { entry in
            ItemEditorView(habitatID: record.id, roomID: entry.desk.roomID, furnitureID: entry.desk.id,
                drawer: entry.drawer, location: "\(record.name) · \(room?.name ?? "房间") · \(entry.desk.name)")
        }
        .sheet(item: $wardrobeEntry) { entry in
            ItemEditorView(habitatID: record.id, roomID: entry.furniture.roomID, furnitureID: entry.furniture.id,
                storageSlot: StorageSlot(wardrobe: entry.slot), location: entry.furniture.name)
        }
        .sheet(item: $organizingTarget) { OrganizingStartView(target: $0) }
        .sheet(item: $organizingPhoto) { OrganizingEntryView(photo: $0) }
        .fullScreenCover(isPresented: $showingLayout) {
            NavigationStack { SpaceEditorHost(record: record, initialFloorID: room?.floorID) }
        }
        .onChange(of: roomID) { _, _ in
            // A layout snapshot belongs to the room where the change was made.
            undoLayout = nil
            if !furniture.contains(where: { $0.id == selectedID }) { selectedID = nil }
            if focusedWardrobeID != nil && focusedWardrobe == nil { closeWardrobe() }
            if focusedDeskID != nil && focusedDesk == nil { closeDesk() }
            notice = nil
        }
        .onChange(of: showingLayout) { _, showing in
            if !showing {
                undoLayout = nil; selectedID = nil
                closeWardrobe()
                closeDesk()
                if !rooms.contains(where: { $0.id == roomID }) { roomID = rooms.first?.id }
            }
        }
        .alert("暂时没有保存", isPresented: $saveError) {
            Button("知道了", role: .cancel) {}
        } message: { Text("原来的布置还在，请再试一下。") }
        .sheet(item: $renaming) { placement in
            PlaceNameEditor("家具名称", name: placement.name, fieldID: "rename-furniture-name",
                            otherNames: furniture.filter { $0.id != placement.id }.map(\.name)) { name in
                guard var updated = layout,
                      let index = updated.furniture?.firstIndex(where: { $0.id == placement.id }) else { return false }
                if updated.furniture?[index].name == name { return true }
                updated.furniture?[index].name = name
                guard persist(updated, reportFailure: false) else { return false }
                notice = "名字记好了。"
                return true
            }
        }
        .sheet(isPresented: $showingDeleteFurniture) {
            if let selected {
                LocationRemoval(home: record, furniture: selected) {
                    showingDeleteFurniture = false
                    selectedID = nil
                    undoLayout = nil
                    notice = "已移除家具，物品记录已保留。"
                }
            }
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.32, bounce: 0.12), value: selectedID)
        .sensoryFeedback(.selection, trigger: selectedID)
        .task {
            guard !consumedInitialFurniture else { return }
            consumedInitialFurniture = true
            guard let initialFurnitureID,
                  let placement = layout?.furniture?.first(where: { $0.id == initialFurnitureID }) else { return }
            roomID = placement.roomID; selectedID = placement.id
            if let initialStorageSlot, initialStorageSlot.isCustom || initialStorageSlot == .deskTop {
                storageList = StorageListEntry(furniture: placement, slot: initialStorageSlot)
                return
            }
            openStorage(placement)
            focusStorageSlot(initialStorageSlot, in: placement.id)
        }
    }

    private var roomPicker: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(rooms) { value in
                        Button { roomID = value.id } label: {
                            Label(value.name, systemImage: value.kind.symbol)
                        }.buttonStyle(NestFilterPill(selected: value.id == room?.id))
                            .accessibilityIdentifier("house-room-\(value.id)")
                            .id(value.id)
                    }
                }
            }
            .onChange(of: room?.id, initial: true) { _, selected in
                if let selected { proxy.scrollTo(selected, anchor: .center) }
            }
        }
    }

    private func roomScene(_ room: RoomUnit, deskHeight: CGFloat) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                MiniatureRoomView(furniture: furniture, room: room, selectedID: selectedID,
                    focusedWardrobeID: focusedWardrobeID, openWardrobeZones: openWardrobeZones,
                    highlightedWardrobeSlot: highlightedWardrobeSlot,
                    focusedDeskID: focusedDeskID, openDeskDrawer: openDeskDrawer, deskContents: deskContents, wardrobeContents: wardrobeContents,
                    windowLevel: record.windowLevel ?? 1, usesBedroomStyle: isFamilyBedroom,
                    sceneDusk: isDusk, showsAmbientBackdrop: true,
                    onSelect: selectInScene, onMove: move,
                    onWardrobeZone: toggleWardrobeZone, onWardrobeSlot: selectWardrobeSlot,
                    onItem: { id in openedItem = items.first { $0.id == id } }, onDeskDrawer: toggleDeskDrawer)
                    .frame(height: focusedDeskID != nil ? deskHeight : focusedWardrobeID != nil ? min(345, max(245, deskHeight - 318)) : min(347, max(260, deskHeight * 0.47)))
                    .background { SpaceModelLight(isDusk: isDusk) }
                    .accessibilityIdentifier("native-room-scene")
                if let focusedDesk {
                    deskTools(focusedDesk)
                }
                if focusedWardrobeID != nil {
                    Button(action: closeWardrobe) {
                        Label("返回房间", systemImage: "chevron.left")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(NestStyle.ink)
                            .padding(.horizontal, 10).frame(minHeight: 44)
                            .background(NestStyle.paper.opacity(0.92), in: Capsule())
                    }.buttonStyle(NestSpringButton())
                        .accessibilityIdentifier("wardrobe-back-to-room")
                        .padding(12)
                }
            }
            if focusedWardrobeID == nil && focusedDeskID == nil && (notice != nil || selected != nil) {
                Text(notice ?? "拖动家具换位置，物品会一起移动。")
                    .font(.subheadline).foregroundStyle(NestStyle.muted)
                    .multilineTextAlignment(.center).padding(.horizontal, 12).padding(.vertical, 4)
                    .accessibilityIdentifier("furniture-notice")
            }
        }
        .background(focusedDeskID != nil || focusedWardrobeID != nil ? NestStyle.paper.opacity(0.64) : .clear,
                    in: RoundedRectangle(cornerRadius: isFamilyBedroom ? 25 : 32))
        .overlay {
            if focusedDeskID != nil {
                RoundedRectangle(cornerRadius: isFamilyBedroom ? 25 : 32)
                    .strokeBorder(NestStyle.ink.opacity(0.14), lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
    }

    private var wardrobeContents: [BedroomWardrobeSlot: [DeskObjectVisual]] {
        guard let f = focusedWardrobe else { return [:] }
        return Dictionary(uniqueKeysWithValues: BedroomWardrobeSlot.allCases.map { slot in
            (slot, items.filter { $0.furnitureID == f.id && $0.storageSlot == StorageSlot(wardrobe: slot) }
                .map { DeskObjectVisual(id: $0.id, category: $0.category, imageData: $0.imageData, name: $0.name) })
        })
    }

    private var deskContents: [DeskDrawer: [DeskObjectVisual]] {
        guard let desk = focusedDesk else { return [:] }
        let linked = items.filter { $0.habitatID == record.id && $0.roomID == desk.roomID && $0.furnitureID == desk.id }
            .sorted { lhs, rhs in
                lhs.createdAt == rhs.createdAt ? lhs.id.uuidString < rhs.id.uuidString : lhs.createdAt < rhs.createdAt
            }
        var contents: [DeskDrawer: [DeskObjectVisual]] = [:]
        for item in linked {
            guard let drawer = item.deskDrawer else { continue }
            contents[drawer, default: []].append(.init(id: item.id, category: item.category, imageData: item.imageData, name: item.name))
        }
        return contents
    }

    private func deskTools(_ desk: FurniturePlacement) -> some View {
        HStack {
            deskIcon("chevron.left", label: "返回房间", id: "desk-back-to-room", action: closeDesk)
            Spacer()
            deskIcon("shippingbox", label: "格位与物品", id: "desk-legacy-items") {
                let slot: StorageSlot? = openDeskDrawer.map { $0 == .upper ? .deskUpper : .deskLower }
                storageList = StorageListEntry(furniture: desk, slot: slot)
            }
            if let drawer = openDeskDrawer {
                deskIcon("plus", label: "在\(desk.drawerTitle(drawer))添加物品", id: "desk-add-item") {
                    deskEntry = DeskEntry(desk: desk, drawer: drawer)
                }
            }
        }
        .padding(14)
        .sensoryFeedback(.impact(weight: .light), trigger: openDeskDrawer)
    }

    private func deskIcon(_ symbol: String, label: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold))
                .foregroundStyle(NestStyle.ink)
                .frame(width: 46, height: 46)
                .background(NestStyle.paper.opacity(0.94), in: Circle())
        }
        .buttonStyle(NestSpringButton())
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    private func closeDesk() {
        focusedDeskID = nil
        openDeskDrawer = nil
    }

    private func toggleDeskDrawer(_ drawer: DeskDrawer) {
        guard focusedDeskID != nil else { return }
        openDeskDrawer = openDeskDrawer == drawer ? nil : drawer
    }

    private func selectInScene(_ id: UUID) {
        if let desk = furniture.first(where: { $0.id == id && $0.kind == .desk }) {
            selectedID = desk.id
            openStorage(desk)
        } else if isFamilyBedroom, selectedID == id, let selected, selected.kind == .wardrobe {
            openStorage(selected)
        } else {
            selectedID = id
            notice = nil
        }
    }

    private func openStorage(_ placement: FurniturePlacement) {
        if placement.kind == .desk {
            openDeskDrawer = nil
            focusedDeskID = placement.id
        } else if placement.kind == .wardrobe {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.42)) { focusedWardrobeID = placement.id }
            openWardrobeZones = []
            highlightedWardrobeSlot = nil
        } else {
            storageList = StorageListEntry(furniture: placement, slot: nil)
        }
    }

    // A list opened directly from a room must leave the camera in the room.
    private func focusStorageSlot(_ slot: StorageSlot?, in furnitureID: UUID) {
        if focusedDeskID == furnitureID {
            openDeskDrawer = slot?.deskDrawer
        } else if focusedWardrobeID == furnitureID {
            let target = BedroomWardrobeSlot.allCases.first { StorageSlot(wardrobe: $0) == slot }
            if let target { openWardrobeZones.insert(target.zone) }
            highlightedWardrobeSlot = target
        }
    }

    private func closeWardrobe() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.42)) { focusedWardrobeID = nil }
        openWardrobeZones = []
        highlightedWardrobeSlot = nil
    }

    private func toggleWardrobeZone(_ zone: BedroomWardrobeZone) {
        if openWardrobeZones.remove(zone) != nil {
            if highlightedWardrobeSlot?.zone == zone { highlightedWardrobeSlot = nil }
        } else {
            openWardrobeZones.insert(zone)
        }
    }

    private func selectWardrobeSlot(_ slot: BedroomWardrobeSlot) {
        guard openWardrobeZones.contains(slot.zone) else { return }
        highlightedWardrobeSlot = slot
    }

    private func wardrobeControls(_ placement: FurniturePlacement) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            let heading = dynamicType.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(spacing: 8))
            heading {
                Text(placement.name).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                if !dynamicType.isAccessibilitySize { Spacer(minLength: 0) }
                Button {
                    storageList = StorageListEntry(furniture: placement,
                                                   slot: highlightedWardrobeSlot.map(StorageSlot.init(wardrobe:)))
                } label: {
                    Label("格位与物品", systemImage: "shippingbox")
                        .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                }
                .buttonStyle(NestSpringButton()).accessibilityIdentifier("wardrobe-furniture-items")
            }.foregroundStyle(NestStyle.ink)
            HStack(spacing: 8) {
                wardrobeDoor("左侧双门", zone: .double)
                wardrobeDoor("右侧单门", zone: .shelves)
            }
            // Keep the slot picker by the doors even when a slot has many items.
            if !openWardrobeZones.isEmpty {
                let slots = BedroomWardrobeSlot.allCases.filter { openWardrobeZones.contains($0.zone) }
                NestSlotLayout {
                    ForEach(slots) { slot in
                        Button(placement.title(for: StorageSlot(wardrobe: slot))) { selectWardrobeSlot(slot) }
                            .buttonStyle(NestFilterPill(selected: highlightedWardrobeSlot == slot,
                                                        inset: slots.count > 3 ? 9 : 14))
                            .accessibilityIdentifier("wardrobe-3d-slot-\(slot.rawValue)")
                    }
                }
            }
            if let slot = highlightedWardrobeSlot {
                wardrobeContentsList(placement, slot: slot)
            }
        }
        .sensoryFeedback(.selection, trigger: highlightedWardrobeSlot)
    }

    private func wardrobeContentsList(_ placement: FurniturePlacement, slot: BedroomWardrobeSlot) -> some View {
        let position = StorageSlot(wardrobe: slot)
        let title = placement.title(for: position)
        let stored = items.filter { $0.furnitureID == placement.id && $0.storageSlot == position }
        let actions = dynamicType.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return VStack(alignment: .leading, spacing: 10) {
            actions {
                Label(slot.zone == .shelves ? "右侧层架 · \(title)" : title, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(NestStyle.roomText).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("wardrobe-3d-selected-slot")
                if !dynamicType.isAccessibilitySize { Spacer(minLength: 0) }
                Button { wardrobeEntry = WardrobeEntry(furniture: placement, slot: slot) } label: {
                    Label("放入一件物品", systemImage: "plus")
                        .padding(.horizontal, 15).frame(minHeight: 44)
                        .foregroundStyle(NestStyle.cinnamon)
                        .background(NestStyle.apricot, in: Capsule())
                }
                .buttonStyle(NestSpringButton()).accessibilityIdentifier("wardrobe-add-item")
            }
            .font(.subheadline.weight(.semibold))

            if !stored.isEmpty {
                VStack(spacing: 0) {
                    ForEach(stored) { item in
                        if item.id != stored.first?.id { Divider() }
                        NavigationLink { ItemDetailView(record: item) } label: {
                            HStack(spacing: 12) {
                                LibraryThumbnail(data: item.imageData, symbol: "shippingbox", size: 40)
                                Text(item.name).font(.subheadline.weight(.semibold)).foregroundStyle(NestStyle.roomText)
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(NestStyle.muted)
                                    .accessibilityHidden(true)
                            }.padding(.vertical, 10).contentShape(Rectangle())
                        }.buttonStyle(NestSpringButton()).accessibilityIdentifier("wardrobe-item-\(item.id)")
                    }
                }.padding(.horizontal, 14).nestPaperSurface()
            }
        }
    }

    private func wardrobeDoor(_ name: String, zone: BedroomWardrobeZone) -> some View {
        let isOpen = openWardrobeZones.contains(zone)
        return Button { toggleWardrobeZone(zone) } label: {
            Label(name, systemImage: isOpen ? "door.left.hand.open" : "door.left.hand.closed")
                .font(.subheadline.weight(.semibold)).foregroundStyle(NestStyle.ink)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(isOpen ? NestStyle.accent.opacity(0.19) : NestStyle.paper, in: RoundedRectangle(cornerRadius: 14))
        }.buttonStyle(NestSpringButton())
            .accessibilityValue(isOpen ? "已打开" : "已关闭")
            .accessibilityIdentifier("wardrobe-3d-door-\(zone.rawValue)")
    }

    private var welcomeCard: some View {
        SpaceFirstSteps(room: room?.name ?? "这个房间", offersRoomChoice: false,
                        addFurniture: { showingAdd = true }, addItem: { showingFirstItem = true })
    }

    private func selectionCard(_ placement: FurniturePlacement) -> some View {
        let heading = dynamicType.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return VStack(alignment: .leading, spacing: 12) {
            heading {
                HStack(spacing: 8) {
                    Image(systemName: placement.kind.symbol).font(.title2).foregroundStyle(NestStyle.moss)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(placement.name).font(.system(.headline, design: .rounded)).foregroundStyle(NestStyle.ink)
                        Text("\(items.filter { $0.furnitureID == placement.id && $0.habitatID == record.id }.count) 件物品")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if !dynamicType.isAccessibilitySize { Spacer(minLength: 0) }
                HStack(spacing: 6) {
                    Button("移除", systemImage: "trash", role: .destructive) { showingDeleteFurniture = true }
                        .labelStyle(.iconOnly).frame(width: 44, height: 44).accessibilityIdentifier("remove-furniture")
                    Button("命名", systemImage: "pencil") { renaming = placement }
                        .labelStyle(.iconOnly).frame(width: 44, height: 44).buttonStyle(.bordered)
                        .accessibilityIdentifier("rename-furniture")
                    Button("转向", systemImage: "rotate.right") { rotate(placement) }
                        .labelStyle(.iconOnly).frame(width: 44, height: 44).buttonStyle(.bordered)
                        .accessibilityIdentifier("rotate-furniture")
                }
            }
            Button { openStorage(placement) } label: {
                HStack { Text("打开收纳空间"); Spacer(); Image(systemName: "arrow.right") }
                    .font(.system(.subheadline, design: .rounded, weight: .semibold)).padding(14)
                    .foregroundStyle(NestStyle.onAccent).background(NestStyle.moss, in: RoundedRectangle(cornerRadius: 18))
            }.buttonStyle(NestSpringButton()).accessibilityIdentifier("open-furniture-storage")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { furnitureActions(placement) }
                    .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 10) { furnitureActions(placement) }
            }
        }.padding(14).background(NestStyle.paper, in: RoundedRectangle(cornerRadius: 26))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("selected-furniture")
            .accessibilityValue("\(placement.id)|\(placement.x)|\(placement.z)|\(placement.rotation)")
    }

    @ViewBuilder
    private func furnitureActions(_ placement: FurniturePlacement) -> some View {
        if placement.kind == .desk || placement.kind == .wardrobe {
            Button("格位与物品", systemImage: "square.grid.2x2") { storageList = StorageListEntry(furniture: placement, slot: nil) }
                .buttonStyle(NestSecondaryButton()).accessibilityIdentifier("open-section-list")
        }
        if let target = OrganizingTarget.choices(in: [record]).first(where: { $0.furnitureID == placement.id }) {
            Button("整理这件家具", systemImage: "sparkles") { organizingTarget = target }
                .buttonStyle(NestSecondaryButton())
                .accessibilityLabel("整理\(placement.name)")
                .accessibilityIdentifier("organize-furniture")
        }
    }

    private func roomOrganizing(_ room: RoomUnit) -> some View {
        let roomDrafts = captures.compactMap { capture -> (CaptureRecord, OrganizingSession)? in
            guard let session = OrganizingSession.read(capture.sortingData),
                  session.target?.homeID == record.id, session.target?.roomID == room.id else { return nil }
            return (capture, session)
        }
        let sorted = roomDrafts.sorted { $0.1.updatedAt > $1.1.updatedAt }
        let mostRelevant = sorted.first(where: { $0.1.isActive }) ?? sorted.first
        return VStack(alignment: .leading, spacing: 8) {
            if let (photo, _) = mostRelevant {
                Button { organizingPhoto = photo } label: { OrganizingRecordRow(photo: photo) }
                    .buttonStyle(.plain).accessibilityIdentifier("room-continue-organizing")
            }
            let row = dynamicType.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
            row {
                if !furniture.isEmpty {
                    Button { showingAdd = true } label: {
                        Label("添加家具", systemImage: "plus").frame(maxWidth: .infinity, minHeight: 48)
                    }.buttonStyle(NestSecondaryButton()).accessibilityIdentifier("add-furniture")
                }
                if let target = OrganizingTarget.choices(in: [record]).first(where: { $0.roomID == room.id && $0.furnitureID == nil }) {
                    Button { organizingTarget = target } label: {
                        Label("整理这一处", systemImage: "sparkles").frame(maxWidth: .infinity)
                    }.buttonStyle(NestAssistantButton()).accessibilityIdentifier("organize-room")
                }
            }
        }
    }

    private var furnitureList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("家具", systemImage: "sofa").font(.headline).foregroundStyle(NestStyle.ink)
            VStack(spacing: 0) {
                ForEach(furniture) { placement in
                    let chosen = selectedID == placement.id
                    let count = items.filter { $0.furnitureID == placement.id && $0.habitatID == record.id }.count
                    if placement.id != furniture.first?.id { Divider().padding(.leading, 69) }
                    Button {
                        selectedID = placement.id
                        notice = nil
                    } label: {
                        HStack(spacing: 12) {
                            ModelIllustration(name: placement.kind.illustration).frame(width: 50, height: 50)
                                .background(NestStyle.sand.opacity(0.55), in: .rect(cornerRadius: 15))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(placement.name).font(.headline).foregroundStyle(NestStyle.ink)
                                Text("\(count) 件物品").font(.caption).foregroundStyle(NestStyle.muted)
                            }
                            Spacer(minLength: 8)
                            Image(systemName: chosen ? "checkmark.circle.fill" : "chevron.right")
                                .font(.subheadline.bold()).foregroundStyle(NestStyle.moss)
                        }.padding(.horizontal, 14).padding(.vertical, 10).contentShape(Rectangle())
                    }.buttonStyle(NestSpringButton()).accessibilityIdentifier("furniture-\(placement.id)")
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }.nestPaperSurface()
        }
    }

    private var looseItemList: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("先记在这一处").font(.system(.headline, design: .rounded)).foregroundStyle(NestStyle.ink)
            Text("还没关联家具，随时可以在物品详情里补充。")
                .font(.system(.caption, design: .rounded)).foregroundStyle(.secondary)
            ForEach(itemsWithoutFurniture) { item in
                NavigationLink { ItemDetailView(record: item) } label: {
                    HStack(spacing: 12) {
                        LibraryThumbnail(data: item.imageData, symbol: "shippingbox")
                        Text(item.name).font(.system(.subheadline, design: .rounded)).foregroundStyle(NestStyle.ink)
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(NestStyle.moss)
                    }.padding(.vertical, 5)
                }.accessibilityIdentifier("room-item-\(item.id)")
            }
        }.padding(20).background(NestStyle.paper, in: RoundedRectangle(cornerRadius: 26))
    }

    private func add(_ placement: FurniturePlacement) -> Bool {
        guard let room, var updated = layout, placement.roomID == room.id,
              FurnitureGeometry.validate(placement, room: room, placements: updated.furniture ?? []),
              !furniture.contains(where: { InventoryRecord.normalized($0.name) == InventoryRecord.normalized(placement.name) }) else { return false }
        updated.furniture = (updated.furniture ?? []) + [placement]
        guard persist(updated) else { return false }
        showingAdd = false
        selectedID = placement.id
        notice = isFamilyBedroom ? nil : "拖一拖，放在你习惯的位置。"
        return true
    }

    private func move(_ id: UUID, _ x: Double, _ z: Double) {
        guard let room, var updated = layout, var placements = updated.furniture,
              let index = placements.firstIndex(where: { $0.id == id && $0.roomID == room.id }) else { return }
        guard let moved = FurnitureGeometry.moved(placements[index], x: x, z: z, room: room, placements: placements) else {
            notice = "这个位置放不下，换个空一点的位置吧。"; return
        }
        placements[index] = moved; updated.furniture = placements
        if persist(updated) { selectedID = id; notice = "位置已记好。" }
    }

    private func rotate(_ placement: FurniturePlacement) {
        guard let room, var updated = layout, var placements = updated.furniture,
              let index = placements.firstIndex(where: { $0.id == placement.id }) else { return }
        guard let rotated = FurnitureGeometry.rotated(placement, room: room, placements: placements) else {
            notice = "转身需要一点空位，先把家具往中间挪一挪。"; return
        }
        placements[index] = rotated; updated.furniture = placements
        if persist(updated) { notice = nil }
    }

    @discardableResult private func persist(_ updated: HabitatLayout, rememberUndo: Bool = true, reportFailure: Bool = true) -> Bool {
        guard updated.isValid else { return false }
        let oldData = record.layoutData; let oldDate = record.updatedAt; let previous = layout
        do {
            try record.updateLayout(updated); try context.save()
            if rememberUndo { undoLayout = previous }; return true
        } catch {
            record.layoutData = oldData; record.updatedAt = oldDate; saveError = reportFailure; return false
        }
    }

    private func undo() {
        guard let previous = undoLayout else { return }
        // Undo only placement changes; never erase a furniture already holding items.
        let removedIDs = Set((layout?.furniture ?? []).map(\.id)).subtracting((previous.furniture ?? []).map(\.id))
        if items.contains(where: { ($0.habitatID == record.id && $0.furnitureID.map(removedIDs.contains) == true)
            || ($0.plannedLocation?.habitat == record.id && $0.plannedLocation?.furniture.map(removedIDs.contains) == true) }) {
            notice = "这件家具已经收纳了物品，保留它后再调整位置吧。"; return
        }
        if persist(previous, rememberUndo: false) { undoLayout = nil; selectedID = nil; notice = "已撤销这次布置。" }
    }
}

// Present the furniture and the highlighted slot together so the very first
// sheet render uses the same drawer or shelf as the 3D view.
private struct StorageListEntry: Identifiable {
    let id = UUID()
    let furniture: FurniturePlacement
    let slot: StorageSlot?
}

private struct DeskEntry: Identifiable {
    let id = UUID()
    let desk: FurniturePlacement
    let drawer: DeskDrawer
}

private struct WardrobeEntry: Identifiable {
    let id = UUID()
    let furniture: FurniturePlacement
    let slot: BedroomWardrobeSlot
}
