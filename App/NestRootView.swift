import SwiftUI
import SwiftData
import UniformTypeIdentifiers

enum NestTab: String, CaseIterable, Identifiable {
    case capture, spaces, items, collections, profile
    var id: String { rawValue }
    var title: String {
        switch self { case .capture: "拍照"; case .spaces: "空间"; case .items: "物品"; case .collections: "收藏"; case .profile: "我的" }
    }
    var icon: Image { Image("PawTab-" + rawValue).renderingMode(.original) }
}

struct NestRootView: View {
    var activityRoute: OrganizingActivityRoute? = nil
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isDemoAccount) private var isDemo
    @State private var startOrganizing = false
    @State private var selection: NestTab = ProcessInfo.processInfo.arguments.contains("--sorting-test") ? .capture : ProcessInfo.processInfo.arguments.contains("--open-collections") ? .collections : .spaces

    @Environment(\.layoutDirection) private var contentDirection

    // The system places the prominent tab at the trailing edge. Arrange just
    // the tab strip from the opposite edge, keeping page and gesture direction.
    private var groupsCamera: Bool {
        if #available(iOS 27.0, *) { return true }
        return false
    }

    private var stripDirection: LayoutDirection {
        guard groupsCamera else { return contentDirection }
        return contentDirection == .leftToRight ? .rightToLeft : .leftToRight
    }

    @ViewBuilder
    private func page(_ tab: NestTab) -> some View {
        switch tab {
        case .capture:
            CaptureLibraryView(startOrganizing: $startOrganizing)
        case .spaces:
            SpacesHomeView(openTab: { if $0 == .capture { startOrganizing = true }; selection = $0 },
                           activityRoute: activityRoute, isSelected: selection == .spaces)
        case .items: ItemsView()
        case .collections: CollectionsView()
        case .profile: NativeProfileView { selection = $0 }
        }
    }

    private func role(_ tab: NestTab) -> TabRole? {
        if #available(iOS 27.0, *), tab == .capture { return .prominent }
        return nil
    }

    var body: some View {
        let tabs = groupsCamera ? Array(NestTab.allCases.reversed()) : NestTab.allCases
        TabView(selection: $selection) {
            ForEach(tabs) { tab in
                Tab(value: tab, role: role(tab)) {
                    page(tab).environment(\.layoutDirection, contentDirection)
                } label: {
                    Label {
                        Text(tab.title)
                    } icon: {
                        tab.icon
                    }
                }
            }
        }
        .environment(\.layoutDirection, stripDirection)
        .tint(NestStyle.actionTint)
        .task { openInboxIfNeeded() }
        .environment(\.organizingActivityRoute, activityRoute)
        .onChange(of: activityRoute?.requestedPhoto, initial: true) { _, id in if id != nil { selection = .spaces } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, activityRoute?.requestedPhoto == nil { openInboxIfNeeded() }
        }
    }
    private func openInboxIfNeeded() {
        guard !isDemo, !NestLocal.testing, activityRoute?.requestedPhoto == nil else { return }
        if let directory = try? CollectionInbox.directory(), let values = try? CollectionInbox.read(from: directory), !values.isEmpty { selection = .collections }
    }
}

private struct NativeProfileView: View {
    let select: (NestTab) -> Void
    @Environment(\.openDemo) private var openDemo
    @Environment(\.isDemoAccount) private var isDemo
    @Environment(\.dynamicTypeSize) private var type
    @State private var demoNickname = "栖栖"
    @State private var demoAvatar = "ProfileAvatar"
    @AppStorage(NestLocal.nickname) private var nickname = "我的小家"
    @AppStorage(NestLocal.avatar) private var avatar = "ProfileAvatar"
    @State private var activeTask: InspirationRecord?
    @State private var activePhoto: CaptureRecord?
    @Query(sort: \CaptureRecord.createdAt, order: .reverse) private var captures: [CaptureRecord]
    @Query private var spaces: [HabitatRecord]
    @Query private var items: [InventoryRecord]
    @Query private var collections: [InspirationRecord]

    private var sessions: [(photo: CaptureRecord, session: OrganizingSession)] {
        captures.compactMap { photo in
            OrganizingSession.read(photo.sortingData).map { (photo, $0) }
        }.sorted { $0.session.updatedAt > $1.session.updatedAt }
    }
    private var awards: [NestAward] {
        let completed = sessions.filter { $0.session.isFinished }.map(\.session)
        let earlier = collections.contains { !$0.organizingSteps.isEmpty && $0.organizingComplete }
        let clear = completed.contains { $0.kind == .desk && $0.reference?.preference == .clear }
        let drawer = items.contains { $0.storageSlot?.deskDrawer != nil } ||
            completed.contains { $0.kind == .drawer || $0.stages.contains { $0.position == .drawer } }
        return [
            NestAward(title: "第一次安顿", art: "Box", hint: "创建自己的第一个空间。", earned: !spaces.isEmpty),
            NestAward(title: "桌面留白", art: "Tidy", hint: "参考留白的摆法完成一次书桌整理。", earned: earlier || clear),
            NestAward(title: "抽屉有序", art: "Diamond", hint: "把物品收进抽屉，或完成一次抽屉整理。", earned: drawer),
            NestAward(title: "灵感落地", art: "Magic", hint: "参考收藏完成一次整理。", earned: earlier || completed.contains { $0.reference != nil }),
            NestAward(title: "空间变亮", art: "Leaf", hint: "用积分升级一次窗景。", earned: spaces.contains { ($0.windowLevel ?? 1) > 1 })
        ]
    }
    var body: some View {
        let badges = awards
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    ProfileIdentity(name: isDemo ? $demoNickname : $nickname, avatar: isDemo ? $demoAvatar : $avatar, demo: isDemo)
                    stats(badges)
                    if let current = sessions.first(where: { $0.session.isActive }) {
                        Button { activePhoto = current.photo } label: { OrganizingRecordRow(photo: current.photo) }
                            .buttonStyle(.plain).accessibilityIdentifier("profile-continue-organizing")
                    } else if let task = collections.first(where: { !$0.organizingSteps.isEmpty && !$0.organizingComplete }) {
                        Button { activeTask = task } label: { profileRow(task.title, "clock", NestStyle.teal, "继续整理") }
                            .accessibilityIdentifier("profile-continue-steps")
                            .buttonStyle(NestSpringButton()).padding(.horizontal, 16).nestPaperSurface()
                    }
                    VStack(spacing: 0) {
                        NavigationLink { AwardWall(awards: badges) } label: { profileRow("我的勋章", "rosette", NestStyle.violet) }
                            .accessibilityIdentifier("award-wall")
                        Divider()
                        NavigationLink { DraftCenter() } label: { profileRow("未完成", "clock", NestStyle.teal) }
                            .accessibilityIdentifier("unfinished-center")
                        Divider()
                        Button { select(.collections) } label: { profileRow("我的收藏", "bookmark", NestStyle.berry, "\(collections.count)") }
                        Divider()
                        NavigationLink { GrowthHistory() } label: { profileRow("我的积分", "sun.max", NestStyle.gold, "\(GrowthBalance.balance(spaces))") }
                            .accessibilityIdentifier("profile-points")
                        Divider()
                        NavigationLink { GrowthRoom() } label: { profileRow("成长房间", "window.vertical.open", NestStyle.moss) }
                            .accessibilityIdentifier("profile-growth")
                    }.buttonStyle(NestSpringButton()).padding(.horizontal, 16).nestPaperSurface()
                    VStack(spacing: 0) {
                        NavigationLink { PhotoArchive() } label: { profileRow("照片库", "photo.stack", NestStyle.teal, "\(captures.count)") }
                        if !isDemo {
                            Divider()
                            NavigationLink { NestSettings() } label: { profileRow("外观与数据", "gearshape", NestStyle.honey) }
                            Divider()
                            Button(action: openDemo) { profileRow("查看演示账号", "person.crop.circle.badge.checkmark", NestStyle.moss) }
                                .accessibilityIdentifier("open-demo")
                        }
                    }.buttonStyle(NestSpringButton()).padding(.horizontal, 16).nestPaperSurface()
                }.foregroundStyle(NestStyle.ink).padding(.horizontal, 20).padding(.vertical, 12)
                    .frame(maxWidth: 600).frame(maxWidth: .infinity)
            }.background { NestWarmBackdrop() }.navigationTitle("我的").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if !isDemo {
                        ToolbarItem(placement: .topBarTrailing) {
                            NavigationLink { NestSettings() } label: { Image(systemName: "gearshape") }
                                .accessibilityLabel("设置").accessibilityIdentifier("profile-settings")
                        }
                    }
                }
                .sheet(item: $activeTask) { OrganizingTaskView(record: $0) }
                .sheet(item: $activePhoto) { OrganizingEntryView(photo: $0) }
        }
    }
    private func stats(_ awards: [NestAward]) -> some View {
        let style = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 0))
        return style {
            Button { select(.items) } label: { metric(items.filter { $0.stateRaw != ItemState.archived.rawValue }.count, "物品") }
            Button { select(.spaces) } label: { metric(spaces.filter { $0.archivedAt == nil }.count, "空间") }
            NavigationLink { AwardWall(awards: awards) } label: { metric(awards.filter(\.earned).count, "勋章") }
        }.padding(.vertical, 12).buttonStyle(NestSpringButton()).nestPaperSurface()
    }
    private func metric(_ count: Int, _ title: String) -> some View {
        VStack(spacing: 5) {
            Text("\(count)").font(.title2.bold()).monospacedDigit()
            Text(title).font(.caption).foregroundStyle(NestStyle.muted)
        }.frame(maxWidth: .infinity).contentShape(Rectangle())
    }
    private func profileRow(_ title: String, _ symbol: String, _ color: Color, _ value: String = "") -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.headline).foregroundStyle(color)
                .frame(width: 34, height: 34).background(color.opacity(0.11), in: .rect(cornerRadius: 12))
            Text(title).font(.body.weight(.medium)).multilineTextAlignment(.leading)
            Spacer()
            if !value.isEmpty { Text(value).font(.subheadline).foregroundStyle(NestStyle.muted) }
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(NestStyle.muted)
        }.frame(minHeight: 44).padding(.vertical, 6).contentShape(Rectangle())
    }
}

struct NestSettings: View {
    @AppStorage(NestLocal.theme) private var theme = "system"
    @AppStorage(NestStyle.spaceLightingKey) private var lighting = "system"
    @Environment(\.modelContext) private var context
    @State private var exporting = false
    @State private var importing = false
    @State private var showingRecovery = false
    @State private var pending: BackupPreview?
    @State private var backup = BackupDocument()
    @State private var message: String?
    @State private var busy = false

    var body: some View {
        List {
            Section("外观") {
                Picker("主题", selection: $theme) {
                    Text("跟随系统").tag("system")
                    Text("浅色").tag("light")
                    Text("深色").tag("dark")
                }.pickerStyle(.segmented).accessibilityIdentifier("appearance")
                Picker("房间光线", selection: $lighting) {
                    Text("跟随主题").tag("system")
                    Text("白天").tag("day")
                    Text("夜晚").tag("dusk")
                }
            }.listRowBackground(NestStyle.paper)
            Section {
                NavigationLink { AccountExperience() } label: {
                    Label("账号与同步演示", systemImage: "person.crop.circle")
                }.accessibilityIdentifier("account-experience")
            } footer: { Text("灵爪收纳可以直接在本机使用。演示不会上传你的记录。") }
                .listRowBackground(NestStyle.paper)
            Section {
                Button("创建本机备份", systemImage: "externaldrive.badge.plus", action: snapshot)
                    .accessibilityIdentifier("create-snapshot")
                Button("导出完整备份", systemImage: "square.and.arrow.up", action: export)
                    .accessibilityIdentifier("export-backup")
                Button("从备份恢复", systemImage: "square.and.arrow.down") { importing = true }
                    .accessibilityIdentifier("import-backup")
                Button("查看本机备份", systemImage: "clock.arrow.circlepath") { showingRecovery = true }
                    .accessibilityIdentifier("backup-list")
                if busy { ProgressView("正在核对备份") }
            } header: { Text("本机数据") } footer: {
                Text("备份包含已保存的空间、照片、物品、整理和收藏。草稿仅存本机。恢复前会自动保留当前数据，导出的文件请妥善保管。")
            }.listRowBackground(NestStyle.paper).disabled(busy)
        }.nestFormBackdrop().navigationTitle("外观与数据").navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showingRecovery) { RecoverySnapshotsView() }
            .sheet(item: $pending) { value in BackupSummary(value: value) }
            .fileExporter(isPresented: $exporting, document: backup, contentType: .json, defaultFilename: "灵爪收纳完整备份") { result in
                if case .failure(let error) = result { message = error.localizedDescription }
                backup = BackupDocument()
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                guard case .success(let url) = result else { return }
                busy = true
                Task {
                    defer { busy = false }
                    do { pending = try await BackupPreview.read(url) }
                    catch { message = "无法读取这份备份，当前记录没有改变。" }
                }
            }
            .alert("本机数据", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("知道了", role: .cancel) {}
            } message: { Text(message ?? "") }
    }
    private func snapshot() {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let data = try NestBackup.export(from: context)
            let value = try JSONDecoder().decode(NestBackup.self, from: data)
            try value.validate()
            try NestBackup.writeSnapshot(data, prefix: "manual")
            message = "本机备份已保存，可以从「查看本机备份」核对和恢复。"
        } catch { message = "备份未保存，请检查本机储存空间后重试。" }
    }
    private func export() {
        do { backup = BackupDocument(data: try NestBackup.export(from: context)); exporting = true }
        catch { message = "备份没有导出，请重试。" }
    }
}

struct BackupPreview: Identifiable {
    var id = UUID()
    let data: Data
    let archive: NestBackup

    static func read(_ url: URL) async throws -> Self {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let archive = try JSONDecoder().decode(NestBackup.self, from: data)
        try archive.validate()
        return BackupPreview(data: data, archive: archive)
    }
}

struct BackupSummary: View {
    let value: BackupPreview
    var restored: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var confirm = false
    @State private var failure = false
    @State private var busy = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Image(systemName: "externaldrive.badge.checkmark").font(.system(size: 48)).foregroundStyle(NestStyle.moss)
                    Text(value.archive.createdAt, format: .dateTime.year().month().day().hour().minute()).font(.headline)
                    VStack(spacing: 14) {
                        LabeledContent("空间", value: "\(value.archive.habitats.count)")
                        LabeledContent("物品", value: "\(value.archive.items.count)")
                        LabeledContent("照片", value: "\(value.archive.captures.count)")
                        LabeledContent("收藏", value: "\(value.archive.inspirations.count)")
                    }.padding(20).nestPaperSurface()
                    Text("恢复会替换当前记录。灵爪收纳会先在本机保存一份恢复前的备份。")
                        .font(.subheadline).foregroundStyle(NestStyle.muted)
                    Button("恢复这份备份") { confirm = true }.buttonStyle(NestPrimaryButton()).disabled(busy)
                        .accessibilityIdentifier("preview-restore")
                }.padding(22).foregroundStyle(NestStyle.ink)
            }.background { NestWarmBackdrop() }.navigationTitle("核对备份").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
                .confirmationDialog("确认替换当前记录？", isPresented: $confirm, titleVisibility: .visible) {
                    Button("备份当前数据并恢复", role: .destructive) {
                        guard !busy else { return }
                        busy = true
                        do { try NestBackup.restore(value.data, in: context); dismiss(); restored() }
                        catch { failure = true; busy = false }
                    }
                }
                .alert("未能恢复，原记录仍保留", isPresented: $failure) { Button("知道了", role: .cancel) {} }
        }
    }
}

private struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data = Data()
    init(data: Data = Data()) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

private struct RecoverySnapshotsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var snapshots: [URL] = []
    @State private var selected: BackupPreview?
    @State private var error: String?
    var body: some View {
        NavigationStack {
            List {
                if snapshots.isEmpty { Text("还没有备份。你可以手动创建，恢复数据前也会自动留一份。").foregroundStyle(.secondary) }
                ForEach(snapshots, id: \.self) { url in
                    Button {
                        Task {
                            do { selected = try await BackupPreview.read(url) }
                            catch { self.error = "这份备份暂时无法读取。" }
                        }
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(url.lastPathComponent.hasPrefix("manual-") ? "手动备份" : "恢复前自动备份").font(.headline)
                                Text((try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date(), format: .dateTime.year().month().day().hour().minute().second()).font(.subheadline)
                            }
                        } icon: { Image(systemName: "externaldrive") }
                    }.accessibilityIdentifier("snapshot-" + url.lastPathComponent)
                }.listRowBackground(NestStyle.paper)
            }.nestFormBackdrop().navigationTitle("本机备份").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
                .task {
                    let folder = NestLocal.recovery
                    snapshots = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey])) ?? []).filter { $0.pathExtension == "json" }.sorted { ((try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast) > ((try? $1.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast) }
                }
                .sheet(item: $selected) { value in BackupSummary(value: value) { dismiss() } }
                .alert("无法恢复", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("知道了", role: .cancel) {} } message: { Text(error ?? "") }
        }
    }
}
