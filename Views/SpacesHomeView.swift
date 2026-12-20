import SwiftUI
import SwiftData

struct SpacesHomeView: View {
    var openTab: (NestTab) -> Void = { _ in }
    var activityRoute: OrganizingActivityRoute? = nil
    var isSelected = true
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var systemScheme
    @Query(sort: \HabitatRecord.updatedAt, order: .reverse) private var records: [HabitatRecord]
    @Query(sort: \CaptureRecord.createdAt, order: .reverse) private var captures: [CaptureRecord]
    @Query private var collections: [InspirationRecord]
    @State private var organizingPhoto: CaptureRecord?
    @State private var reuseArrangement: InspirationRecord?
    /// Keep the destination and the tapped room together, including on the first render.
    private struct RoomDestination: Hashable {
        let homeID: UUID
        let roomID: UUID?
        var furnitureID: UUID? = nil
        var directory = false
        var addFurniture = false
    }
    @State private var path: [RoomDestination] = []
    #if DEBUG && targetEnvironment(simulator)
    @Environment(\.startsInRoomDirectory) private var startsInRoomDirectory
    @State private var openedDirectoryPreview = false
    #endif
    @State private var setupRoute: StartRoute?
    @State private var pendingDestination: RoomDestination?
    @State private var exploring = false
    @State private var addItem = false
    @State private var realLayout = false
    @State private var managing = false
    @State private var editConfiguration = false
    @State private var organizing = false
    @State private var selectedSpace: UUID?
    @Environment(\.isDemoAccount) private var isDemo
    @Environment(\.dynamicTypeSize) private var type
    @AppStorage(NestLocal.key("nest.active.space")) private var savedID = ""

    private var active: HabitatRecord? {
        let stored = isDemo ? "" : savedID
        let available = records.filter { $0.archivedAt == nil }
        return available.first { $0.id == selectedSpace } ?? available.first { $0.id.uuidString == stored } ?? available.first
    }
    private func choose(_ record: HabitatRecord) {
        selectedSpace = record.id
        selectedFloorID = nil
        realLayout = false
        if !isDemo { savedID = record.id.uuidString }
    }

    @State private var guide: NestTab = .spaces
    @State private var showingRoomPreview = false
    private struct EditorDestination: Identifiable {
        let record: HabitatRecord
        let floorID: UUID?
        var startAdding = false
        var id: UUID { record.id }
    }
    @State private var editingSpace: EditorDestination?
    @State private var selectedFloorID: UUID?
    @AppStorage(NestStyle.spaceLightingKey) private var lighting = "system"

    private var isDusk: Bool { NestStyle.isSpaceDusk(lighting, systemScheme: systemScheme) }
    private var sceneVisible: Bool {
        isSelected && path.isEmpty && setupRoute == nil && editingSpace == nil && !showingRoomPreview && organizingPhoto == nil && reuseArrangement == nil
    }

    private enum StartRoute: String, Identifiable {
        case environment, desk
        var id: String { rawValue }
    }

    var body: some View {
        let sessions = captures.compactMap { capture -> (photo: CaptureRecord, session: OrganizingSession)? in
            OrganizingSession.read(capture.sortingData).map { (capture, $0) }
        }.sorted { $0.session.updatedAt > $1.session.updatedAt }
        let latestDraft = sessions.first { $0.session.isActive }?.photo
        let latestFinished = sessions.first { $0.session.isFinished }
        NavigationStack(path: $path) {
            GeometryReader { geo in
                ScrollView {
                    VStack(spacing: 14) {
                        if let home = active {
                            overview(home, height: geo.size.height)
                        } else {
                            startPage(height: geo.size.height)
                        }
                        if let latestDraft { organizeInvitation(latestDraft) }
                        if let finished = latestFinished { recentOrganizing(finished.photo, session: finished.session) }
                    }.padding(.horizontal, 22).padding(.bottom, 28)
                        .frame(maxWidth: 620).frame(maxWidth: .infinity)
                }.scrollBounceBehavior(.basedOnSize)
            }
            .background { NestWarmBackdrop() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $exploring) {
                NavigationStack {
                    ScrollView { moduleGuide.padding(18) }
                        .navigationTitle("功能导览").navigationBarTitleDisplayMode(.inline)
                        .background { NestWarmBackdrop() }
                }.presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $addItem) { ItemEditorView() }
            .sheet(isPresented: $managing) {
                SpaceSwitcher(records: records, current: active?.id,
                              choose: { choose($0); managing = false },
                              add: { managing = false; setupRoute = .environment })
            }
            .sheet(isPresented: $editConfiguration) {
                if let home = active, let layout = try? home.decodedLayout(), let scene = layout.scene {
                    SceneAdjustment(record: home, scene: scene)
                }
            }
            .sheet(isPresented: $organizing) {
                OrganizingAreaChooser(homes: records.filter { $0.archivedAt == nil }, current: active?.id)
            }
            .sheet(isPresented: $showingRoomPreview) {
                RoomPreviewView().presentationDragIndicator(.visible)
            }
            .sheet(item: $organizingPhoto) { OrganizingEntryView(photo: $0) }
            .sheet(item: $reuseArrangement) { OrganizingStartView(reference: $0) }
            .task(id: isSelected ? activityRoute?.requestedPhoto : nil) {
                guard isSelected, let id = activityRoute?.requestedPhoto else { return }
                if let record = captures.first(where: { $0.id == id }),
                   OrganizingSession.read(record.sortingData)?.isActive == true {
                    if organizingPhoto?.id != record.id { organizingPhoto = record }
                } else {
                    OrganizingLiveActivity.hide(id)
                }
                activityRoute?.requestedPhoto = nil
            }
            .fullScreenCover(item: $editingSpace) { target in
                NavigationStack {
                    SpaceEditorHost(record: target.record, initialFloorID: target.floorID, startAdding: target.startAdding)
                }
            }
            .fullScreenCover(item: $setupRoute, onDismiss: openCreatedSpace) { route in
                switch route {
                case .environment:
                    EnvironmentSetupView { name, template in create(name: name, template: template, openFurniture: false) }
                        .tint(NestStyle.accent)
                case .desk:
                    FirstDeskSetupView { name, template in create(name: name, template: template, openFurniture: true) }
                        .tint(NestStyle.accent)
                }
            }
            #if DEBUG && targetEnvironment(simulator)
            .task(id: startsInRoomDirectory ? active?.id : nil) {
                guard startsInRoomDirectory, !openedDirectoryPreview, let home = active else { return }
                openedDirectoryPreview = true
                path = [RoomDestination(homeID: home.id, roomID: nil, directory: true)]
            }
            #endif
            .navigationDestination(for: RoomDestination.self) { target in
                if let record = records.first(where: { $0.id == target.homeID }) {
                    if target.directory {
                        RoomDirectory(record: record, currentFloorID: selectedFloorID,
                            enter: { id, add in
                                path = [RoomDestination(homeID: record.id, roomID: id, addFurniture: add)]
                            },
                            edit: { floorID, adding in
                                path.removeAll()
                                editingSpace = EditorDestination(record: record, floorID: floorID, startAdding: adding)
                            })
                    } else {
                        HabitatHouseView(record: record, initialRoomID: target.roomID, initialFurnitureID: target.furnitureID,
                                         startAddingFurniture: target.addFurniture)
                    }
                } else { ContentUnavailableView("找不到这个小屋", systemImage: "house") }
            }
        }
    }

    private func recentOrganizing(_ photo: CaptureRecord, session: OrganizingSession) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("最近整理好").font(.headline)
            Button { organizingPhoto = photo } label: { OrganizingRecordRow(photo: photo) }
                .buttonStyle(.plain).accessibilityIdentifier("home-recent-organizing")
            if let saved = collections.first(where: { $0.id == session.savedCollectionID }) {
                Button("把这个摆法用到另一处", systemImage: "bookmark") { reuseArrangement = saved }
                    .buttonStyle(.bordered).accessibilityIdentifier("home-reuse-organizing")
            }
        }
    }

    private func startPage(height: CGFloat) -> some View {
        VStack(spacing: 16) {
            HStack {
                Spacer()
                if !records.isEmpty {
                    Button("我的空间", systemImage: "archivebox") { managing = true }
                        .buttonStyle(NestSecondaryButton()).accessibilityIdentifier("restore-spaces")
                }
                Button { exploring = true } label: {
                    Image(systemName: "info.circle").font(.title3).frame(width: 44, height: 44)
                }.accessibilityIdentifier("explore-first").accessibilityLabel("先看看能做什么")
            }
            ModelIllustration(name: "Model-living")
                .frame(height: max(196, min(380, height - 323))).frame(maxWidth: .infinity)
                .scaleEffect(1.05).shadow(color: NestStyle.honey.opacity(0.10), radius: 8, y: 8)
            Text("从这里开始").font(.title2.bold()).padding(.bottom, 12)
                .accessibilityAddTraits(.isHeader).accessibilityIdentifier("home-heading")
            let columns = type.isAccessibilitySize ? 1 : 3
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: columns), spacing: 14) {
                shortcut("整理空间", "sparkles", NestStyle.violet, "home-start-organizing") { openTab(.capture) }
                shortcut("记录物品", "shippingbox", NestStyle.gold, "home-add-item") { addItem = true }
                shortcut("创建空间", "house", NestStyle.moss, "create-first-space") { setupRoute = .environment }
            }
            Button { setupRoute = .desk } label: {
                HStack(spacing: 8) {
                    Image(systemName: "desktopcomputer").foregroundStyle(NestStyle.teal)
                    Text("仅建书桌")
                    Image(systemName: "chevron.right").font(.caption)
                }.font(.subheadline.weight(.medium)).frame(minHeight: 44)
            }.buttonStyle(NestSpringButton()).padding(.top, 8).accessibilityIdentifier("start-one-desk")
        }.foregroundStyle(NestStyle.ink)
    }

    private func shortcut(_ title: String, _ icon: String, _ color: Color, _ id: String,
                          _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 26, weight: .medium))
                    .frame(width: 62, height: 62).foregroundStyle(color)
                    .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 21))
                Text(title).font(.subheadline.weight(.semibold))
            }.frame(maxWidth: .infinity).contentShape(Rectangle())
        }.buttonStyle(NestSpringButton()).accessibilityIdentifier(id)
    }

    private func overview(_ home: HabitatRecord, height: CGFloat) -> some View {
        let layout = try? home.decodedLayout()
        let floor = layout?.floors.first { $0.id == selectedFloorID } ?? layout?.floors.first
        let rooms = layout?.rooms.filter { $0.floorID == floor?.id } ?? []
        return VStack(spacing: 14) {
            HStack {
                Button { managing = true } label: {
                    HStack(spacing: 8) {
                        Text(home.name).font(.title2.bold()).lineLimit(2).multilineTextAlignment(.leading)
                        Image(systemName: "chevron.down").font(.subheadline.weight(.medium))
                    }.frame(minHeight: 44)
                }.buttonStyle(NestSpringButton()).accessibilityIdentifier("switch-space")
                    .accessibilityLabel("切换空间，当前\(home.name)")
                Spacer()
                Menu {
                    Button("管理空间", systemImage: "house") { managing = true }
                    Button("新建空间", systemImage: "plus") { setupRoute = .environment }.accessibilityIdentifier("new-space")
                    Button("调整布局", systemImage: "square.grid.2x2") {
                        editingSpace = EditorDestination(record: home, floorID: floor?.id)
                    }.accessibilityIdentifier("home-edit-layout")
                    Button("功能导览", systemImage: "info.circle") { exploring = true }
                    Button("三维样板", systemImage: "cube.transparent") { showingRoomPreview = true }.accessibilityIdentifier("open-room-preview")
                    Button(isDusk ? "切到白天" : "切到夜晚", systemImage: isDusk ? "sun.max" : "moon.stars") {
                        lighting = isDusk ? "day" : "dusk"
                    }.accessibilityIdentifier("home-lighting")
                } label: {
                    Image(systemName: "ellipsis").font(.headline).frame(width: 44, height: 44)
                        .background(NestStyle.paper, in: Circle())
                }.accessibilityLabel("更多操作").accessibilityIdentifier("home-options")
            }.padding(.top, 12)
            if let layout, !rooms.isEmpty || layout.floors.count > 1 {
                HStack {
                    if layout.floors.count > 1 {
                        Menu {
                            ForEach(layout.floors) { level in
                                Button(level.name, systemImage: level.id == floor?.id ? "checkmark" : "square.stack") { selectedFloorID = level.id }
                            }
                        } label: { Label(floor?.name ?? "楼层", systemImage: "square.stack").font(.subheadline.bold()) }
                            .accessibilityIdentifier("home-floor")
                    }
                    Spacer()
                    if !rooms.isEmpty {
                        Button(realLayout ? "空间示意" : "实物布局", systemImage: realLayout ? "house" : "square.3.layers.3d") {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { realLayout.toggle() }
                        }.buttonStyle(NestSecondaryButton()).accessibilityIdentifier("switch-model")
                    }
                }
            }
            Group {
                if rooms.isEmpty {
                    ContentUnavailableView {
                        Label(layout == nil ? "这个空间暂时打不开" : "这一层还是空的", systemImage: home.kind.symbol)
                    } actions: {
                        if layout != nil {
                            Button("添加房间", systemImage: "plus") {
                                editingSpace = EditorDestination(record: home, floorID: floor?.id, startAdding: true)
                            }.buttonStyle(NestSecondaryButton()).accessibilityIdentifier("empty-floor-add-room")
                        }
                    }
                } else if realLayout {
                    if sceneVisible {
                        let actual = layout?.placements(in: rooms) ?? []
                        MiniatureRoomView(furniture: actual, selectedID: nil, overviewRooms: rooms,
                                          sceneDusk: isDusk, onSelect: { enter(home, roomID: $0) })
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("实物布局")
                            .accessibilityValue("\(rooms.count) 个房间，\(actual.count) 件家具")
                            .accessibilityHint("从下方选择要打开的房间。")
                            .accessibilityIdentifier("floor-actual-layout")
                    } else { Color.clear }
                } else if let scene = layout?.scene {
                    ConfiguredModel(scene: scene)
                        .colorMultiply(isDusk ? Color(red: 0.93, green: 0.88, blue: 0.97) : .white)
                } else {
                    HomeIllustration(rooms: rooms, isDusk: isDusk, choose: { enter(home, roomID: $0.id) })
                }
            }.frame(height: max(215, min(436, height - (layout?.scene == nil ? 289 : 409) - (realLayout && layout?.scene == nil ? 62 : 0))))
                .frame(maxWidth: .infinity)
                .background { if !rooms.isEmpty { SpaceModelLight(isDusk: isDusk) } }
            if let scene = layout?.scene {
                Button { editConfiguration = true } label: {
                    Label(scene.kind == .dorm ? "\(scene.dormCapacity)人间 · \(scene.bedPosition) · \(scene.bedStyle.title)" : scene.deskSummary,
                          systemImage: "pencil").font(.subheadline.weight(.medium)).frame(minHeight: 44)
                }.buttonStyle(NestSpringButton()).accessibilityIdentifier("modify-scene")
            }
            if home.kind != .home || realLayout || rooms.count > 6 || rooms.contains(where: { $0.name.count > 4 }) {
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(rooms) { room in
                            Button(room.name) { enter(home, roomID: room.id) }.buttonStyle(NestSecondaryButton())
                                .accessibilityIdentifier("open-area-\(room.id)")
                        }
                    }
                }.scrollIndicators(.hidden)
            }
            Button("整理助手", systemImage: "sparkles") { organizing = true }
                .buttonStyle(NestAssistantButton()).accessibilityIdentifier("home-start-organizing")
            HStack(spacing: 18) {
                Button { path.append(RoomDestination(homeID: home.id, roomID: nil, directory: true)) } label: {
                    HStack { Text("房间与布局"); Image(systemName: "chevron.right").font(.caption) }
                        .frame(minHeight: 44)
                }.accessibilityIdentifier("rooms-and-layout")
                Button(rooms.isEmpty ? "调整布局" : "进入房间", systemImage: rooms.isEmpty ? "square.grid.2x2" : "door.left.hand.open") {
                    if let first = rooms.first { enter(home, roomID: first.id) }
                    else { editingSpace = EditorDestination(record: home, floorID: floor?.id) }
                }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("space-\(home.id)").accessibilityLabel("\(home.name)，继续布置")
            }.font(.subheadline.weight(.medium)).foregroundStyle(NestStyle.honey).buttonStyle(NestSpringButton())
        }.foregroundStyle(NestStyle.ink)
    }

    @ViewBuilder private func organizeInvitation(_ photo: CaptureRecord?) -> some View {
        if let photo, let session = OrganizingSession.read(photo.sortingData) {
            Button { organizingPhoto = photo } label: {
                HStack(spacing: 12) {
                    LibraryThumbnail(data: photo.imageData, symbol: "camera.fill").accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(session.spaceName) · 已摆好 \(session.completed) / \(session.stages.count) 组")
                            .font(.caption).foregroundStyle(NestStyle.muted)
                        Text("接着整理")
                            .font(.system(.headline, design: .rounded)).foregroundStyle(NestStyle.ink)
                    }
                    Spacer(minLength: 2)
                    Image(systemName: "chevron.right").font(.subheadline.weight(.bold))
                        .foregroundStyle(NestStyle.onAccent).frame(width: 36, height: 36)
                        .background(NestStyle.accent, in: Circle()).accessibilityHidden(true)
                }
                .padding(13).frame(minHeight: 78).nestPaperSurface(cornerRadius: 26)
            }
            .buttonStyle(NestSpringButton())
            .accessibilityIdentifier("home-continue-organizing")
        } else {
            Button { openTab(.capture) } label: {
                HStack(spacing: 10) {
                    Image(systemName: "camera.fill").accessibilityHidden(true)
                    Text("开始整理").fixedSize(horizontal: false, vertical: true)
                }
            }
            .buttonStyle(NestTactileButton())
            .accessibilityHint("打开相机和相册入口")
            .accessibilityIdentifier("home-start-organizing")
        }
    }

    private func enter(_ home: HabitatRecord, roomID: UUID) {
        path.append(RoomDestination(homeID: home.id, roomID: roomID))
    }

    private var moduleGuide: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("先认识一下灵爪收纳").font(.system(.title3, design: .rounded, weight: .semibold)).foregroundStyle(NestStyle.ink)
                Spacer()
                Button("收起", systemImage: "chevron.up") { withAnimation(reduceMotion ? nil : .snappy) { exploring = false } }
                    .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: type.isAccessibilitySize ? 2 : 5), spacing: 8) {
                ForEach(NestTab.allCases) { tab in
                    Button {
                        guide = tab
                    } label: {
                        VStack(spacing: 6) {
                            tab.icon.resizable().scaledToFit().frame(width: 24, height: 24)
                                .accessibilityHidden(true)
                            Text(tab.title).font(.system(.caption, design: .rounded,
                                                        weight: guide == tab ? .bold : .medium))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, minHeight: 60)
                        .padding(.vertical, 4)
                        .foregroundStyle(NestStyle.roomText)
                        .background(guide == tab ? NestStyle.sand : NestStyle.canvas, in: RoundedRectangle(cornerRadius: 18))
                        .overlay {
                            if guide == tab {
                                RoundedRectangle(cornerRadius: 18).strokeBorder(NestStyle.honey.opacity(0.65), lineWidth: 1.5)
                            }
                        }
                    }.buttonStyle(NestSpringButton()).accessibilityIdentifier("guide-\(tab.rawValue)")
                        .accessibilityAddTraits(guide == tab ? .isSelected : [])
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                Text(guideTitle).font(.system(.headline, design: .rounded)).foregroundStyle(NestStyle.ink)
                Text(guideDetail).font(.system(.subheadline, design: .rounded)).foregroundStyle(NestStyle.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Text(guidePath).font(.system(.caption, design: .rounded, weight: .medium)).foregroundStyle(NestStyle.actionTint)
                    .fixedSize(horizontal: false, vertical: true)
            }.accessibilityElement(children: .combine).accessibilityIdentifier("guide-explanation")
            Button {
                exploring = false
                if guide == .spaces && active == nil { setupRoute = .environment }
                else { openTab(guide) }
            } label: {
                Label(guide == .spaces ? (active == nil ? "建立我的空间" : "回到我的空间") : "去\(guide.title)看看", systemImage: "arrow.right")
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }.buttonStyle(NestPrimaryButton()).accessibilityIdentifier("guide-open-module")
            Text("查看导览不会添加空间或物品。")
                .font(.system(.caption, design: .rounded)).foregroundStyle(NestStyle.muted)
        }.padding(20).background(NestStyle.paper, in: RoundedRectangle(cornerRadius: 28))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("first-module-guide")
    }

    private var guideTitle: String {
        switch guide { case .spaces: "让位置变得直观"; case .items: "想找的时候，搜一下"; case .capture: "从一张照片开始整理"; case .collections: "留住喜欢的整理做法"; case .profile: "回看自己的记录" }
    }
    private var guideDetail: String {
        switch guide {
        case .spaces: "先建自己的环境，再添加真实桌柜。打开家具，就能查看放在里面的物品。"
        case .items: "手动记名称、分类和位置，也能从家具内录入。所有入口查看的都是同一件物品。"
        case .capture: "拍下桌面，查看本机识别的物品和整理建议，确认后再归位。"
        case .collections: "保存喜欢的图文或自己的摆法，再用一张新照片试着把它用到另一处。"
        case .profile: "查看本机已有的空间、物品和收藏。"
        }
    }
    private var guidePath: String {
        switch guide { case .spaces: "环境 → 家具 → 物品"; case .items: "记录 → 分类／搜索 → 找到位置"; case .capture: "选照片 → 看建议 → 分组整理"; case .collections: "收藏摆法 → 选新照片 → 调整后复用"; case .profile: "我的 → 查看记录" }
    }

    private func create(name: String, template: SpaceTemplate, openFurniture: Bool) -> Bool {
        let record = HabitatRecord(name: name, template: template)
        context.insert(record)
        do {
            try context.save()
            choose(record)
            if openFurniture {
                let furniture = (try? record.decodedLayout())?.furniture?.first
                pendingDestination = RoomDestination(homeID: record.id, roomID: furniture?.roomID, furnitureID: furniture?.id)
            } else {
                pendingDestination = nil
            }
            setupRoute = nil
            return true
        } catch { context.delete(record); return false }
    }

    private func openCreatedSpace() {
        guard let target = pendingDestination else { return }
        pendingDestination = nil
        path.append(target)
    }
}

private struct FirstDeskSetupView: View {
    let onCreate: (String, SpaceTemplate) -> Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var kind: HabitatKind = .workspace
    @State private var name = "我的书桌"
    @State private var confirmed = false
    @State private var saveError = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("新建书桌")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold)).foregroundStyle(NestStyle.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("只建立这一处，其他房间以后再说。")
                        .font(.system(.subheadline, design: .rounded)).foregroundStyle(.secondary)
                    ModelIllustration(name: "Model-workspace")
                        .frame(height: 185).allowsHitTesting(false).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("这张桌子在哪里").font(.system(.headline, design: .rounded)).foregroundStyle(NestStyle.ink)
                        HStack(spacing: 8) {
                            ForEach(HabitatKind.allCases) { option in
                                Button { kind = option } label: {
                                    Text(option == .home ? "家里" : option.title)
                                        .font(.system(.subheadline, design: .rounded, weight: .medium))
                                        .frame(maxWidth: .infinity, minHeight: 45)
                                        .foregroundStyle(kind == option ? NestStyle.onAccent : NestStyle.ink)
                                        .background(kind == option ? NestStyle.moss : NestStyle.paper, in: Capsule())
                                }.buttonStyle(NestSpringButton()).accessibilityIdentifier("desk-environment-\(option.rawValue)")
                                    .accessibilityAddTraits(kind == option ? .isSelected : [])
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 9) {
                        Text("给它一个好认的名字").font(.system(.headline, design: .rounded)).foregroundStyle(NestStyle.ink)
                        TextField("例如：靠窗的书桌", text: $name)
                            .textFieldStyle(.roundedBorder).submitLabel(.done).accessibilityIdentifier("first-desk-name")
                    }
                    Button { confirmed.toggle() } label: {
                        HStack(spacing: 12) {
                            Image(systemName: confirmed ? "checkmark.circle.fill" : "circle")
                                .font(.title2).foregroundStyle(NestStyle.moss)
                            Text("这是我实际使用的一张桌子")
                                .font(.system(.subheadline, design: .rounded)).foregroundStyle(NestStyle.ink)
                            Spacer(minLength: 0)
                        }.padding(.vertical, 12).contentShape(Rectangle())
                    }.buttonStyle(NestSpringButton()).accessibilityIdentifier("confirm-real-desk")
                        .accessibilityAddTraits(confirmed ? .isSelected : [])
                        .accessibilityValue(confirmed ? "已确认" : "未确认")
                    Text("只添加你确认的这张桌子，不添加图里的其他家具或物品。")
                        .font(.system(.caption, design: .rounded)).foregroundStyle(.secondary)
                }.padding(24)
            }
            .background(NestStyle.canvas.ignoresSafeArea())
            .navigationTitle("从一张桌子开始").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                Button("确认桌子，去记第一件") { createDesk() }
                    .buttonStyle(NestPrimaryButton()).disabled(!confirmed || cleanName.isEmpty)
                    .accessibilityIdentifier("create-first-desk")
                    .padding(.horizontal, 24).padding(.vertical, 14).background(NestStyle.canvas)
            }
            .animation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.15), value: kind)
            .alert("这张桌子还没记好", isPresented: $saveError) { Button("再试一下", role: .cancel) {} }
                message: { Text("刚才填的内容还在，请重试。") }
        }
    }

    private var cleanName: String { String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40)) }

    private func createDesk() {
        guard confirmed, !cleanName.isEmpty else { return }
        let floor = FloorUnit(name: "个人区域")
        let room = RoomUnit(name: "书桌一角", kind: .workspace, floorID: floor.id, x: 6, y: 6, width: 6, depth: 4)
        guard var desk = FurnitureGeometry.firstAvailable(kind: .desk, room: room, placements: []) else { saveError = true; return }
        desk.name = cleanName
        let template = SpaceTemplate(id: "first-desk.\(kind.rawValue)", title: "一张自己的桌子", subtitle: "从这一处慢慢开始",
            kind: kind, homeStyle: kind == .home ? .apartment : nil,
            layout: HabitatLayout(rooms: [room], floors: [floor], furniture: [desk]))
        let habitatName = kind == .dorm ? "我的宿舍" : kind == .workspace ? "我的工位" : "我的家"
        if !onCreate(habitatName, template) { saveError = true }
    }
}
