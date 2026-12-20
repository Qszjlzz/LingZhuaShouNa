import SwiftUI
import SwiftData

struct SpaceEditorHost: View {
    let record: HabitatRecord
    var initialFloorID: UUID? = nil
    var startAdding = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let layout = try? record.decodedLayout(), layout.isValid {
            SpaceEditorView(record: record, initialLayout: layout, initialFloorID: initialFloorID, startAdding: startAdding)
        } else {
            ContentUnavailableView {
                Label("小屋暂时打不开", systemImage: "house")
            } description: {
                Text("原来的布置还保留着，请稍后再试。")
            } actions: {
                Button("返回") { dismiss() }.buttonStyle(NestSecondaryButton())
            }.background { NestWarmBackdrop() }
        }
    }
}

private struct SpaceEditorView: View {
    let record: HabitatRecord
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var items: [InventoryRecord]
    @State private var layout: HabitatLayout
    @State private var floorID: UUID
    @State private var selectedID: UUID?
    @State private var undoHistory: [HabitatLayout] = []
    @State private var fitToken = 0
    @State private var showingAdd = false
    @State private var renaming: RoomUnit?
    @State private var showingSceneMap = false
    @State private var saveError = false
    @State private var notice: String?
    @State private var simulatedSaveFailureConsumed = false

    init(record: HabitatRecord, initialLayout: HabitatLayout, initialFloorID: UUID?, startAdding: Bool) {
        self.record = record
        _layout = State(initialValue: initialLayout)
        let initialFloor = initialLayout.floors.first { $0.id == initialFloorID } ?? initialLayout.floors[0]
        _floorID = State(initialValue: initialFloor.id)
        _showingAdd = State(initialValue: startAdding)
    }
    private var floorRooms: [RoomUnit] { layout.rooms.filter { $0.floorID == floorID } }
    private var selectedRoom: RoomUnit? { floorRooms.first { $0.id == selectedID } }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let scene = layout.scene {
                Button { showingSceneMap = true } label: {
                    HStack(spacing: 8) {
                        Image(systemName: record.kind.symbol)
                        Text(scene.summary).lineLimit(2).accessibilityIdentifier("scene-summary")
                        Image(systemName: "map").foregroundStyle(NestStyle.accent)
                    }.font(.system(.caption, design: .rounded)).padding(.horizontal, 14).padding(.vertical, 10)
                        .nestFloatingSurface()
                }.buttonStyle(.plain).padding(.horizontal, 20).padding(.top, 8)
                    .accessibilityIdentifier("view-scene-map")
            }
            ZStack {
                IsometricCanvas(rooms: floorRooms, selectedID: selectedID, fitToken: fitToken,
                    onSelect: { selectedID = $0 }, onMove: moveRoom, onResize: resizeRoom)
                    .padding(.trailing, layout.floors.count > 1 ? 64 : 0)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("room-canvas")
                if floorRooms.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "sparkles").font(.system(size: 35, weight: .light)).foregroundStyle(NestStyle.accent)
                        Text("留一点空白也很好").font(.system(.headline, design: .rounded))
                        Text("点 +，放进第一个房间").font(.system(.subheadline, design: .rounded)).foregroundStyle(NestStyle.muted)
                    }.allowsHitTesting(false).accessibilityIdentifier("editor-empty-floor")
                }
            }
            .overlay(alignment: .trailing) { if layout.floors.count > 1 { floorSwitcher.padding(.trailing, 14) } }
            .overlay(alignment: .topLeading) {
                if let notice {
                    Text(notice).font(.system(.caption, design: .rounded)).foregroundStyle(NestStyle.muted)
                        .padding(12).nestFloatingSurface().padding(16).accessibilityIdentifier("editor-notice")
                }
            }
        }
        .foregroundStyle(NestStyle.ink)
        .background { NestWarmBackdrop() }
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomControls }
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .navigationBarBackButtonHidden()
        .sheet(isPresented: $showingAdd) { addTray }
        .sheet(isPresented: $showingSceneMap) {
            if let scene = layout.scene {
                NavigationStack {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            Text(scene.summary).font(.system(.headline, design: .rounded))
                            SceneMapView(configuration: scene, interactive: false, onSelect: { _ in })
                            Text("画布里是你选中位置的个人区域，可以继续拖动和添加。")
                                .font(.subheadline).foregroundStyle(NestStyle.muted)
                        }.padding(22)
                    }.background { NestWarmBackdrop() }
                        .navigationTitle(record.kind == .dorm ? "我的床位" : "我的工位")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { showingSceneMap = false } } }
                }.presentationDetents([.large])
            }
        }
        .sheet(item: $renaming) { room in
            PlaceNameEditor("房间名称", name: room.name, fieldID: "rename-room-field") { name in
                guard let index = layout.rooms.firstIndex(where: { $0.id == room.id }) else { return false }
                var next = layout
                next.rooms[index].name = name
                return commit(next, requireSavedName: true)
            }
        }
        .onChange(of: floorID) { _, floor in
            if !layout.rooms.contains(where: { $0.id == selectedID && $0.floorID == floor }) { selectedID = nil }
            fitToken += 1
        }
        .onChange(of: scenePhase) { _, phase in if phase != .active { persist() } }
        .sensoryFeedback(.selection, trigger: selectedID)
        .task(id: notice) {
            guard notice != nil else { return }
            do { try await Task.sleep(for: .seconds(3)); notice = nil } catch { }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            NestRoundButton(symbol: "chevron.left", label: "返回，修改自动保存", size: 44) { finish() }
                .accessibilityIdentifier("editor-back")
                .accessibilityHint("返回不会撤销当前布置，可用右侧按钮逐步撤销")
            Spacer()
            VStack(spacing: 3) {
                Text(record.kind == .home ? "调整房间" : "调整区域").font(.system(.title3, design: .rounded, weight: .bold))
                Text(layout.scene?.focusTitle ?? "拖动房间移位，双指缩放画布")
                    .font(.system(.caption, design: .rounded)).foregroundStyle(NestStyle.muted).lineLimit(2)
            }
            Spacer()
            NestRoundButton(symbol: "arrow.uturn.backward", label: "撤销", size: 44) { undo() }
                .disabled(undoHistory.isEmpty).opacity(undoHistory.isEmpty ? 0.35 : 1)
                .accessibilityIdentifier("undo-edit")
        }.padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 6)
    }

    private var floorSwitcher: some View {
        VStack(spacing: 8) {
            ForEach(layout.floors) { floor in
                let number = (layout.floors.firstIndex(where: { $0.id == floor.id }) ?? 0) + 1
                Button {
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.3)) { floorID = floor.id }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: number == 1 ? "house.fill" : "moon.stars.fill").font(.system(size: 14))
                        Text("\(number)F").font(.system(.caption, design: .rounded, weight: .bold))
                    }.frame(width: 49, height: 53)
                        .foregroundStyle(floorID == floor.id ? NestStyle.onAccent : NestStyle.actionTint)
                        .background(floorID == floor.id ? NestStyle.accent : .clear, in: RoundedRectangle(cornerRadius: 18))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("切换到\(floor.name)")
                    .accessibilityAddTraits(floorID == floor.id ? .isSelected : [])
                    .accessibilityIdentifier("floor-\(number)")
            }
        }.padding(6).nestFloatingSurface()
    }

    private var bottomControls: some View {
        HStack(alignment: .bottom, spacing: 18) {
            VStack(alignment: .leading, spacing: 12) {
                if saveError {
                    Button("还没存好，点我重试") { persist() }
                        .font(.system(.footnote, design: .rounded)).foregroundStyle(NestStyle.berry)
                        .accessibilityIdentifier("save-failure")
                }
                if let room = selectedRoom {
                    HStack(spacing: 10) {
                        Button {
                            renaming = room
                        } label: {
                            Label(room.name, systemImage: room.kind.symbol)
                                .font(.system(.subheadline, design: .rounded, weight: .semibold)).lineLimit(2)
                                .frame(minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel("重命名\(room.name)")
                            .accessibilityIdentifier("rename-room")
                        Button { removeSelectedRoom() } label: { Image(systemName: "trash").font(.subheadline) }
                            .buttonStyle(.plain).foregroundStyle(NestStyle.berry).frame(minWidth: 44, minHeight: 44)
                            .accessibilityLabel("移除\(room.name)").accessibilityIdentifier("delete-room")
                    }.padding(.leading, 16).padding(.trailing, 4).nestPaperSurface()
                    Text("拖动圆点调整大小，点房间名改名")
                        .font(.system(.caption, design: .rounded)).foregroundStyle(NestStyle.muted)
                } else {
                    Text("点选房间后，拖动圆点调整大小")
                        .font(.system(.footnote, design: .rounded)).foregroundStyle(NestStyle.muted)
                }
                Button { fitToken += 1 } label: {
                    Label("看全景", systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(.system(.caption, design: .rounded))
                }.buttonStyle(.plain).foregroundStyle(NestStyle.accent).frame(minHeight: 44)
                    .accessibilityIdentifier("fit-rooms")
            }.frame(maxWidth: .infinity, alignment: .leading)
            NestGlassGroup {
                VStack(spacing: 14) {
                    NestRoundButton(symbol: "plus", label: "添加区域", size: 54) { showingAdd = true }
                        .accessibilityIdentifier("add-room")
                    NestRoundButton(symbol: "checkmark", label: "确认小屋", prominent: true, size: 70) { finish() }
                        .accessibilityIdentifier("confirm-home")
                }
            }
        }.padding(.horizontal, 22).padding(.top, 8).padding(.bottom, 12)
    }

    private var addTray: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 20) {
            Text("添一个区域").font(.system(.title3, design: .rounded, weight: .bold))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 14)], spacing: 18) {
                ForEach(RoomKind.allCases) { kind in
                    Button { addRoom(kind); showingAdd = false } label: {
                        VStack(spacing: 8) {
                            ModelIllustration(name: kind.illustration)
                                .frame(width: 58, height: 54)
                                .background(NestStyle.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 21))
                            Text(kind == .custom ? "小角落" : kind.title).font(.system(.caption, design: .rounded))
                        }.foregroundStyle(NestStyle.accent).frame(maxWidth: .infinity)
                    }.buttonStyle(.plain).accessibilityIdentifier("add-\(kind.rawValue)")
                }
            }
        }.padding(24)
        }.background { NestWarmBackdrop() }
            .presentationDetents([.height(340), .large]).presentationDragIndicator(.visible)
    }

    private func addRoom(_ kind: RoomKind) {
        guard let room = RoomGeometry.firstAvailable(kind: kind, floorID: floorID, rooms: layout.rooms) else {
            notice = "这里有点挤，先挪一挪旁边的房间吧"; return
        }
        var next = layout; next.rooms.append(room); commit(next)
        selectedID = room.id; fitToken += 1
    }

    private func removeSelectedRoom() {
        guard let selectedID else { return }
        guard !(layout.furniture ?? []).contains(where: { $0.roomID == selectedID }) else {
            notice = "这个房间已经放了家具，先保留它继续布置吧。"; return
        }
        guard !items.contains(where: { $0.habitatID == record.id && $0.roomID == selectedID }) else {
            notice = "这个区域还记着物品，先保留它，避免丢失物品的位置。"; return
        }
        guard !LocationChanges.hasPlan(for: selectedID, in: record.id, items: items) else {
            notice = "还有物品计划移到这里，请先在物品详情修改或取消计划。"; return
        }
        var next = layout
        next.rooms.removeAll { $0.id == selectedID }
        commit(next)
        self.selectedID = nil; fitToken += 1
    }

    private func moveRoom(_ id: UUID, _ x: Int, _ y: Int) -> Bool {
        guard let index = layout.rooms.firstIndex(where: { $0.id == id }) else { return false }
        var next = layout; next.rooms[index].x = x; next.rooms[index].y = y
        guard RoomGeometry.validate(next.rooms[index], rooms: layout.rooms) else { notice = "这里有点挤，换个位置试试"; return false }
        commit(next); return true
    }

    private func resizeRoom(_ id: UUID, _ width: Int, _ depth: Int) -> Bool {
        guard let index = layout.rooms.firstIndex(where: { $0.id == id }) else { return false }
        var next = layout; next.rooms[index].width = width; next.rooms[index].depth = depth
        guard RoomGeometry.validate(next.rooms[index], rooms: layout.rooms) else { notice = "碰到旁边的房间啦，先挪开一点"; return false }
        guard next.isValid else { notice = "里面的家具需要多一点空间，先挪一挪家具吧。"; return false }
        commit(next); return true
    }

    @discardableResult
    private func commit(_ next: HabitatLayout, requireSavedName: Bool = false) -> Bool {
        guard next != layout else { return !saveError || persist() }
        // A failed rename stays in its sheet until retry or cancel. Dragging
        // and resizing instead keep a visible, retryable canvas draft.
        let alreadyFailed = saveError
        let saved = persist(next)
        if requireSavedName && !saved {
            saveError = alreadyFailed
            return false
        }
        undoHistory.append(layout)
        if undoHistory.count > 40 { undoHistory.removeFirst() }
        layout = next
        notice = nil
        return saved
    }

    private func undo() {
        guard let previous = undoHistory.popLast() else { return }
        layout = previous
        if let room = layout.rooms.first(where: { $0.id == selectedID }) { floorID = room.floorID }
        else { selectedID = nil }
        fitToken += 1; persist()
    }

    @discardableResult private func persist(_ candidate: HabitatLayout? = nil) -> Bool {
        let value = candidate ?? layout
        guard value.isValid else { saveError = true; return false }
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if !simulatedSaveFailureConsumed, arguments.contains("--ui-testing"),
           arguments.contains("--ui-testing-fail-first-layout-save") {
            simulatedSaveFailureConsumed = true
            saveError = true
            return false
        }
        #endif
        let oldData = record.layoutData; let oldDate = record.updatedAt
        do { try record.updateLayout(value); try context.save(); saveError = false; return true }
        catch { record.layoutData = oldData; record.updatedAt = oldDate; saveError = true; return false }
    }
    private func finish() { if persist() { dismiss() } }
}
