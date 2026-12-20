import SwiftData
import SwiftUI

struct SpaceSwitcher: View {
    let records: [HabitatRecord]
    let current: UUID?
    let choose: (HabitatRecord) -> Void
    let add: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var renaming: HabitatRecord?
    @State private var removing: HabitatRecord?
    @State private var archiving: HabitatRecord?
    @State private var failed = false
    private var active: [HabitatRecord] { records.filter { $0.archivedAt == nil } }
    private var archived: [HabitatRecord] { records.filter { $0.archivedAt != nil } }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(active) { record in tile(record) }
                    if !archived.isEmpty {
                        Label("已归档", systemImage: "archivebox").font(.headline).padding(.top, 10)
                        ForEach(archived) { record in tile(record) }
                    }
                    if records.isEmpty { Text("还没建立空间。").foregroundStyle(NestStyle.muted) }
                }.padding(20).foregroundStyle(NestStyle.ink)
            }.background { NestWarmBackdrop() }
                .navigationTitle("我的空间").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
                .safeAreaInset(edge: .bottom) {
                    Button("新建空间", systemImage: "plus", action: add).buttonStyle(NestPrimaryButton())
                        .accessibilityIdentifier("switcher-add").padding(18).background(NestStyle.wash)
                }
                .sheet(item: $renaming) { record in
                    PlaceNameEditor("空间名称", name: record.name, fieldID: "rename-space-field", limit: 60) { name in
                        record.name = name
                        return save(record, reportFailure: false)
                    }
                }
                .confirmationDialog("归档这个空间？", isPresented: Binding(get: { archiving != nil },
                    set: { if !$0 { archiving = nil } }), titleVisibility: .visible, presenting: archiving) { record in
                    Button("确认归档") { record.archivedAt = Date(); save(record) }
                    Button("取消", role: .cancel) {}
                } message: { _ in Text("保留布局和物品，暂时从首页隐藏。随时可在这里恢复。") }
                .sheet(item: $removing) { record in
                    LocationRemoval(home: record) { removing = nil }
                }
                .alert("没有保存，请重试", isPresented: $failed) { Button("知道了", role: .cancel) {} }
        }.presentationDetents([.large]).presentationDragIndicator(.visible)
    }

    private func tile(_ record: HabitatRecord) -> some View {
        let archived = record.archivedAt != nil
        return HStack(spacing: 8) {
            Button {
                if archived { restore(record) } else { choose(record) }
            } label: {
                HStack(spacing: 12) {
                    ModelIllustration(name: record.kind == .workspace ? "Model-workspace" : record.kind == .dorm ? "Model-dorm" : "Model-living")
                        .frame(width: 82, height: 88)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(record.name).font(.headline)
                        let count = (try? record.decodedLayout())?.rooms.count ?? 0
                        Text("\(record.kind.title) · \(count) 个区域").font(.caption).foregroundStyle(NestStyle.muted)
                        if archived { Label("恢复", systemImage: "arrow.uturn.backward").font(.subheadline).foregroundStyle(NestStyle.moss) }
                        else if current == record.id {
                            Label("正在使用", systemImage: "checkmark").font(.caption).foregroundStyle(NestStyle.moss)
                        }
                    }.multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }.contentShape(Rectangle())
            }.buttonStyle(NestSpringButton()).accessibilityIdentifier((archived ? "restore-space-" : "choose-space-") + record.id.uuidString)
                .accessibilityAddTraits(current == record.id ? .isSelected : [])
            Menu {
                Button("改名", systemImage: "pencil") { renaming = record }
                    .accessibilityIdentifier("rename-space")
                if archived {
                    Button("恢复空间", systemImage: "arrow.uturn.backward") { restore(record) }
                } else {
                    Button("归档空间", systemImage: "archivebox") { archiving = record }
                        .accessibilityIdentifier("archive-space")
                }
                Button("移除空间", systemImage: "trash", role: .destructive) { removing = record }
                    .accessibilityIdentifier("remove-space")
            } label: {
                Image(systemName: "ellipsis").frame(width: 44, height: 44).background(NestStyle.wash, in: Circle())
            }.accessibilityLabel("管理" + record.name).accessibilityIdentifier("manage-space-" + record.id.uuidString)
        }.padding(12).nestPaperSurface()
            .overlay { if current == record.id { RoundedRectangle(cornerRadius: 24).strokeBorder(NestStyle.moss, lineWidth: 1.5) } }
    }

    private func restore(_ record: HabitatRecord) {
        record.archivedAt = nil
        if save(record) { choose(record) }
    }

    @discardableResult private func save(_ record: HabitatRecord, reportFailure: Bool = true) -> Bool {
        record.updatedAt = Date()
        do { try context.save(); return true }
        catch { context.rollback(); failed = reportFailure; return false }
    }
}

/// The room count and both shortcuts refer to the same saved habitat as the model.
struct RoomDirectory: View {
    let record: HabitatRecord
    let currentFloorID: UUID?
    let enter: (_ roomID: UUID, _ adding: Bool) -> Void
    let edit: (_ floorID: UUID?, _ adding: Bool) -> Void
    @Query private var items: [InventoryRecord]
    @State private var recordItem = false
    @State private var organizing = false
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        ScrollView {
            if let layout = try? record.decodedLayout() {
                let floor = layout.floors.first { $0.id == currentFloorID } ?? layout.floors.first
                let floors = layout.floors.filter { $0.id == floor?.id } + layout.floors.filter { $0.id != floor?.id }
                let rooms = layout.rooms.filter { $0.floorID == floor?.id }
                let pieces = layout.furniture ?? []
                let counts = Dictionary(grouping: items.filter {
                    $0.habitatID == record.id && $0.stateRaw != ItemState.archived.rawValue
                }, by: \.roomID).mapValues(\.count)
                let furnitureCounts = Dictionary(grouping: pieces, by: \.roomID).mapValues(\.count)
                VStack(spacing: 20) {
                    if let first = rooms.first, pieces.isEmpty {
                        SpaceFirstSteps(room: first.name, offersRoomChoice: layout.rooms.count > 1, unassigned: true,
                                        addFurniture: { enter(first.id, true) }, addItem: { recordItem = true })
                    }
                    let actions = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
                    actions {
                        Button { edit(floor?.id, false) } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "pencil").foregroundStyle(NestStyle.violet)
                                Text("调整布局")
                            }.font(.subheadline.weight(.semibold)).padding(.vertical, 8)
                                .frame(maxWidth: .infinity, minHeight: 46)
                                .background(NestStyle.paper, in: Capsule())
                        }.buttonStyle(NestSpringButton()).accessibilityIdentifier("home-edit-layout")
                        Button("整理助手", systemImage: "sparkles") { organizing = true }
                            .buttonStyle(NestAssistantButton()).accessibilityIdentifier("area-organizing")
                    }
                    ForEach(floors) { level in
                        let onFloor = layout.rooms.filter { $0.floorID == level.id }
                        VStack(spacing: 3) {
                            HStack(spacing: 8) {
                                NestTab.spaces.icon.resizable().frame(width: 20, height: 20).accessibilityHidden(true)
                                Text(floors.count > 1 ? "我的区域 · \(level.name)" : "我的区域")
                                    .font(.subheadline.weight(.semibold)).accessibilityAddTraits(.isHeader)
                                Spacer(minLength: 4)
                                Button("编辑区域") { edit(level.id, false) }
                                    .font(.caption).foregroundStyle(NestStyle.honey).frame(minHeight: 44)
                                    .accessibilityIdentifier("edit-areas-\(level.id)")
                            }
                            if onFloor.isEmpty {
                                Button("添加房间", systemImage: "plus") { edit(level.id, true) }
                                    .buttonStyle(NestSecondaryButton())
                            } else {
                                VStack(spacing: 0) {
                                    ForEach(onFloor) { room in
                                        if room.id != onFloor.first?.id { RoomSeparator() }
                                        let placed = furnitureCounts[room.id, default: 0]
                                        let count = counts[room.id, default: 0]
                                        RoomActionRow(title: room.name, detail: "\(placed)件家具 · \(count)件物品",
                                                      mark: room.kind == .bedroom ? .bed : .home) {
                                            enter(room.id, false)
                                        }.accessibilityIdentifier("enter-room-\(room.name)")
                                    }
                                }.roomGroup()
                            }
                        }
                    }
                }.padding(.horizontal, 22).padding(.top, 12).padding(.bottom, 24)
                    .frame(maxWidth: 620).frame(maxWidth: .infinity)
            } else {
                ContentUnavailableView("暂时无法读取布局", systemImage: "house", description: Text("原记录已保留。"))
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(NestStyle.roomText)
        .background { NestWarmBackdrop() }
        .navigationTitle("房间与布局").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .sheet(isPresented: $recordItem) { ItemEditorView() }
        .sheet(isPresented: $organizing) {
            OrganizingAreaChooser(homes: [record], current: record.id, preferredFloor: currentFloorID)
        }
    }
}

private extension View {
    func roomGroup() -> some View {
        padding(.horizontal, 16).padding(.vertical, 5).nestPaperSurface(cornerRadius: 25)
    }
}

private struct RoomSeparator: View {
    var body: some View {
        Rectangle().fill(NestStyle.border.opacity(0.7)).frame(height: 1).accessibilityHidden(true)
    }
}

private struct RoomActionRow: View {
    enum Mark { case add, layers, bed, home }
    let title: String
    let detail: String
    let mark: Mark
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    @ViewBuilder private var icon: some View {
        switch mark {
        case .add: Image(systemName: "plus").foregroundStyle(NestStyle.moss)
        case .layers: Image(systemName: "square.3.layers.3d").foregroundStyle(NestStyle.violet)
        case .bed: Image(systemName: "bed.double").foregroundStyle(NestStyle.violet)
        case .home: NestTab.spaces.icon.resizable().frame(width: 21, height: 21)
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                if !type.isAccessibilitySize {
                    icon.font(.system(size: 17, weight: .medium)).frame(width: 38, height: 38)
                        .background(mark == .home ? NestStyle.sage : mark == .add ? NestStyle.wash : NestStyle.lilac,
                                    in: RoundedRectangle(cornerRadius: 12)).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.subheadline.weight(.semibold))
                    Text(detail).font(.footnote)
                }.fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(NestStyle.muted.opacity(0.55))
                    .accessibilityHidden(true)
            }.multilineTextAlignment(.leading).foregroundStyle(NestStyle.roomText)
                .padding(.vertical, 10).frame(minHeight: 70).contentShape(Rectangle())
        }.buttonStyle(NestSpringButton())
    }
}

struct SpaceFirstSteps: View {
    let room: String
    let offersRoomChoice: Bool
    var unassigned = false
    let addFurniture: () -> Void
    let addItem: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            RoomActionRow(title: "添加第一件家具", detail: offersRoomChoice ? "先放在\(room)，也可以先选下方其他区域" : "放在\(room)",
                          mark: .add, action: addFurniture)
                .accessibilityIdentifier("empty-room-add-furniture")
            RoomSeparator()
            RoomActionRow(title: "先记一件物品", detail: unassigned ? "暂时不指定位置" : "先记在\(room)，稍后再选家具",
                          mark: .layers, action: addItem)
                .accessibilityIdentifier("empty-room-add-item")
        }.roomGroup()
    }
}


struct SceneAdjustment: View {
    let record: HabitatRecord
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var recipe: QuickHomeRecipe
    @State private var error = false
    init(record: HabitatRecord, scene: SceneConfiguration) {
        self.record = record
        _recipe = State(initialValue: QuickHomeRecipe(kind: scene.kind, dormCapacity: scene.dormCapacity,
            bedStyle: scene.bedStyle, selectedSpot: scene.selectedSpot, workspaceStyle: scene.workspaceStyle,
            desktopShape: scene.desktopShape ?? .straight, desktopScreen: scene.desktopScreen ?? .open))
    }
    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                ScrollView {
                    PersonalScenePicker(recipe: $recipe, height: geo.size.height)
                        .padding(22).foregroundStyle(NestStyle.ink)
                }
            }.background { NestWarmBackdrop() }
                .navigationTitle(recipe.kind == .dorm ? "选择床位" : "选择桌型").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("保存", action: save) }
                }.alert("设置未保存，原有布置仍在", isPresented: $error) { Button("知道了", role: .cancel) {} }
        }
    }
    private func save() {
        let old = (record.layoutData, record.updatedAt)
        do {
            var layout = try record.decodedLayout()
            layout.scene = recipe.sceneConfiguration
            guard layout.isValid else { error = true; return }
            try record.updateLayout(layout)
            try context.save()
            dismiss()
        } catch { (record.layoutData, record.updatedAt) = old; self.error = true }
    }
}

struct OrganizingAreaChooser: View {
    let homes: [HabitatRecord]
    let current: UUID?
    var preferredFloor: UUID? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var selection: UUID?
    @State private var start = false
    @State private var dailyReset = false
    @Query private var previous: [CaptureRecord]
    @State private var skip = false
    private var choices: [OrganizingTarget] {
        let options = OrganizingTarget.choices(in: homes.filter { $0.id == current } + homes.filter { $0.id != current })
        guard let preferredFloor, let rooms = try? homes.first(where: { $0.id == current })?.decodedLayout().rooms else { return options }
        let ids = Set(rooms.filter { $0.floorID == preferredFloor }.map(\.id))
        return options.filter { ids.contains($0.roomID) } + options.filter { !ids.contains($0.roomID) }
    }
    private var target: OrganizingTarget? { skip ? nil : choices.first { $0.id == selection } ?? choices.first }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    let home = homes.first { $0.id == target?.homeID }
                    let layout = try? home?.decodedLayout()
                    let room = layout?.rooms.first { $0.id == target?.roomID }
                    let furniture = layout?.furniture?.first { $0.id == target?.furnitureID }
                    ModelIllustration(name: furniture?.kind.illustration ?? room?.kind.illustration ?? "Model-living")
                        .frame(maxWidth: .infinity).frame(height: 292)
                    Text("想整理哪里？").font(NestStyle.title)
                    Menu {
                        ForEach(choices) { choice in
                            Button(choice.title, systemImage: choice.id == target?.id ? "checkmark" : "house") {
                                selection = choice.id; skip = false
                            }
                        }
                        Button("暂不指定位置") { skip = true }
                    } label: {
                        HStack {
                            Image(systemName: "mappin.and.ellipse").foregroundStyle(NestStyle.berry)
                            Text(target?.title ?? "暂不指定位置").multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: "chevron.up.chevron.down").font(.caption)
                        }.padding(17).nestPaperSurface()
                    }.accessibilityIdentifier("organizing-area")
                    Button("继续") { start = true }.buttonStyle(NestPrimaryButton()).accessibilityIdentifier("area-continue")
                    if previous.contains(where: { OrganizingSession.read($0.sortingData)?.isFinished == true }) {
                        Button("日常恢复", systemImage: "clock.arrow.circlepath") { dailyReset = true }
                            .buttonStyle(NestSecondaryButton()).accessibilityIdentifier("area-daily-reset")
                    }
                }.foregroundStyle(NestStyle.ink).padding(22)
            }.background { NestWarmBackdrop() }
                .sheet(isPresented: $dailyReset) { DailyReset(currentHome: current) }
                .navigationTitle("整理助手").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
                .sheet(isPresented: $start) { OrganizingStartView(target: target) }
        }
    }
}

extension FurnitureKind {
    var illustration: String {
        switch self {
        case .table: "Wood-dining"
        case .shoes: "Wood-bedside"
        case .sofa: "Model-living"
        default: "Wood-" + rawValue
        }
    }
}

/// Keep the draft local to the presented editor. The caller supplies the
/// actual record or layout ID and writes once when the user confirms.
struct PlaceNameEditor: View {
    let title: String
    let fieldID: String
    let limit: Int
    let otherNames: [String]
    let commit: (String) -> Bool
    @State private var draft: String
    @State private var failed = false
    @FocusState private var editing: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type

    init(_ title: String, name: String, fieldID: String, limit: Int = 40, otherNames: [String] = [],
         commit: @escaping (String) -> Bool) {
        self.title = title
        self.fieldID = fieldID
        self.limit = limit
        self.otherNames = otherNames
        self.commit = commit
        _draft = State(initialValue: name)
    }

    private var name: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var warning: String? {
        if name.isEmpty { return "请输入名称" }
        if name.count > limit { return "名称最多 \(limit) 个字" }
        if otherNames.contains(where: { InventoryRecord.normalized($0) == InventoryRecord.normalized(name) }) {
            return "这个名字已被使用，换一个试试。"
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        TextField(title, text: $draft)
                            .focused($editing).submitLabel(.done).onSubmit(save)
                            .accessibilityIdentifier(fieldID)
                        if !draft.isEmpty {
                            Button("清空名称", systemImage: "xmark.circle.fill") {
                                draft = ""
                                editing = true
                            }
                            .labelStyle(.iconOnly).foregroundStyle(NestStyle.muted)
                            .frame(width: 44, height: 44)
                            .accessibilityIdentifier("clear-place-name")
                        }
                    }.padding(.leading, 16).padding(.trailing, 6).frame(minHeight: 56)
                        .nestPaperSurface(cornerRadius: 18)
                    HStack(alignment: .firstTextBaseline) {
                        if let warning {
                            Text(warning).foregroundStyle(NestStyle.berry)
                        } else if failed {
                            Text("暂时没有保存，请重试。").foregroundStyle(NestStyle.berry)
                        }
                        Spacer()
                        Text("\(name.count) / \(limit)").monospacedDigit().foregroundStyle(NestStyle.muted)
                    }.font(.footnote).padding(.horizontal, 4)
                }.padding(20).foregroundStyle(NestStyle.ink)
            }
            .background { NestWarmBackdrop() }
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }.accessibilityIdentifier("cancel-place-name")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", action: save).disabled(warning != nil)
                        .accessibilityIdentifier("save-place-name")
                }
            }
            .onChange(of: draft) { _, _ in failed = false }
            .onAppear { editing = true }
        }
        .presentationDetents(type.isAccessibilitySize ? [.large] : [.height(235), .large])
        .presentationDragIndicator(.visible)
    }

    private func save() {
        guard warning == nil else { return }
        if commit(name) { dismiss() } else { failed = true }
    }
}
