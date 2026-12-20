import SwiftUI
import SwiftData

struct NestAward: Identifiable {
    let title: String
    let art: String
    let hint: String
    let earned: Bool
    var id: String { art }
    var image: String { "Profile" + art }
}

struct ProfileIdentity: View {
    @Binding var name: String
    @Binding var avatar: String
    var demo: Bool
    @State private var editing = false
    var body: some View {
        Button { editing = true } label: {
            VStack(spacing: 8) {
                Image(avatar).resizable().scaledToFit().frame(width: 84, height: 84)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "pencil").font(.caption.bold()).foregroundStyle(NestStyle.honey)
                            .frame(width: 25, height: 25).background(NestStyle.paper, in: Circle())
                    }
                Text(name).font(.title2.bold()).multilineTextAlignment(.center)
                Text(demo ? "演示账号" : "本机使用").font(.subheadline).foregroundStyle(NestStyle.muted)
            }.padding(18).frame(maxWidth: .infinity)
                .background(LinearGradient(colors: [NestStyle.leaf, NestStyle.wash, NestStyle.sand], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 30))
        }.buttonStyle(NestSpringButton()).accessibilityIdentifier("profile-identity")
            .sheet(isPresented: $editing) {
                ProfileEdit(name: name, avatar: avatar) { newName, picture in name = newName; avatar = picture }
            }
    }
}

private struct ProfileEdit: View {
    @State var name: String
    @State var avatar: String
    let save: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss
    private let avatars = ["ProfileAvatar", "ProfileBox", "ProfileTidy", "ProfileDiamond", "ProfileMagic", "ProfileLeaf"]
    private let names = ["小浣熊", "收纳箱", "整洁桌面", "钻石", "魔法", "叶子"]
    private var clean: String { String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30)) }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Image(avatar).resizable().scaledToFit().frame(height: 122)
                    TextField("昵称", text: $name).multilineTextAlignment(.center)
                        .padding(14).nestPaperSurface().accessibilityIdentifier("profile-name")
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 16) {
                        ForEach(avatars.indices, id: \.self) { index in
                            let key = avatars[index]
                            Button { avatar = key } label: {
                                Image(key).resizable().scaledToFit().frame(height: 68).padding(10)
                                    .frame(maxWidth: .infinity)
                                    .background(avatar == key ? NestStyle.leaf : NestStyle.paper, in: .rect(cornerRadius: 22))
                            }.buttonStyle(NestSpringButton()).accessibilityLabel(names[index])
                                .accessibilityAddTraits(avatar == key ? .isSelected : [])
                                .accessibilityIdentifier("profile-icon-" + key)
                        }
                    }
                }.padding(22).foregroundStyle(NestStyle.ink)
            }.background { NestWarmBackdrop() }.navigationTitle("编辑资料").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("保存") { save(clean, avatar); dismiss() }.disabled(clean.isEmpty).accessibilityIdentifier("save-profile")
                    }
                }
        }
    }
}

struct AwardWall: View {
    let awards: [NestAward]
    @State private var filter = 0
    @State private var focus: NestAward?
    @Environment(\.dynamicTypeSize) private var size
    private var shown: [NestAward] { awards.filter { filter == 0 || ($0.earned == (filter == 1)) } }
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Picker("显示勋章", selection: $filter) {
                    Text("全部").tag(0)
                    Text("已获得").tag(1)
                    Text("待解锁").tag(2)
                }.pickerStyle(.segmented)
                if shown.isEmpty { Text(filter == 1 ? "开始整理，收获第一枚勋章。" : "全部勋章已收集。").foregroundStyle(NestStyle.muted) }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: size.isAccessibilitySize ? 1 : 2), spacing: 12) {
                    ForEach(shown) { award in
                        Button { focus = award } label: {
                            VStack(spacing: 10) {
                                Image(award.image).resizable().scaledToFit().frame(height: 95)
                                    .grayscale(award.earned ? 0 : 1).opacity(award.earned ? 1 : 0.50)
                                Text(award.title).font(.headline)
                                Text(award.earned ? "已获得" : "待解锁").foregroundStyle(NestStyle.muted).font(.caption)
                            }.padding(14).frame(maxWidth: .infinity).nestPaperSurface()
                        }.buttonStyle(NestSpringButton()).accessibilityIdentifier("award-" + award.id)
                    }
                }
            }.padding(20).foregroundStyle(NestStyle.ink)
        }.background { NestWarmBackdrop() }
            .navigationTitle("我的勋章").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $focus) { AwardDetail(award: $0) }
    }
}

private struct AwardDetail: View {
    let award: NestAward
    @State private var angle = 0.0
    @GestureState private var change: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    private var rotation: Double { angle + Double(change) }
    private var back: Bool { cos(rotation * .pi / 180) < 0 }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    ZStack {
                        Circle().fill(NestStyle.leaf)
                        if back {
                            Image(systemName: award.earned ? "checkmark.seal.fill" : "lock.fill").font(.system(size: 75)).foregroundStyle(NestStyle.moss)
                                .rotation3DEffect(.degrees(reduceMotion ? 0 : 180), axis: (0, 1, 0))
                        } else {
                            Image(award.image).resizable().scaledToFit().padding(18).grayscale(award.earned ? 0 : 1)
                        }
                    }.frame(width: 222, height: 222)
                        .rotation3DEffect(.degrees(reduceMotion ? 0 : rotation), axis: (0, 1, 0))
                        .gesture(DragGesture(minimumDistance: 8).updating($change) { value, delta, _ in delta = value.translation.width }
                            .onEnded { value in angle += Double(value.translation.width) })
                        .accessibilityElement(children: .ignore).accessibilityLabel(award.title)
                        .accessibilityValue(back ? "背面" : "正面")
                        .accessibilityAdjustableAction { direction in angle += direction == .increment ? 90 : -90 }
                    Text(award.title).font(.title2.bold())
                    Text(award.hint).multilineTextAlignment(.center).foregroundStyle(NestStyle.muted)
                    Button(back ? "翻回正面" : "翻到背面", systemImage: "arrow.left.arrow.right") {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.45)) { angle = (angle / 180).rounded() * 180 + 180 }
                    }.buttonStyle(NestSecondaryButton()).accessibilityIdentifier("turn-award")
                        .keyboardShortcut(.rightArrow, modifiers: [])
                }.frame(maxWidth: .infinity).padding(25).foregroundStyle(NestStyle.ink)
            }.frame(maxWidth: .infinity).background { NestWarmBackdrop() }.navigationTitle(award.earned ? "已获得" : "待解锁").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}

struct DraftCenter: View {
    @Environment(\.isDemoAccount) private var demo
    @Environment(\.modelContext) private var context
    @Query(sort: \CaptureRecord.createdAt, order: .reverse) private var photos: [CaptureRecord]
    @Query private var collections: [InspirationRecord]
    @Query private var records: [InventoryRecord]
    @State private var items: [ItemDraft] = []
    @State private var notes: [SavedInspirationDraft] = []
    @State private var item: ItemDraft?
    @State private var note: SavedInspirationDraft?
    @State private var task: CaptureRecord?
    @State private var legacy: InspirationRecord?
    @State private var remove: Removal?
    @State private var failed = false
    private struct Removal: Identifiable {
        let id: UUID
        let kind: String
    }
    private var active: [CaptureRecord] {
        photos.filter { OrganizingSession.read($0.sortingData)?.isActive == true }
    }
    private var earlier: [InspirationRecord] {
        collections.filter { !$0.organizingSteps.isEmpty && !$0.organizingComplete }
    }
    var body: some View {
        List {
            if !active.isEmpty || !earlier.isEmpty {
                Section("继续整理") {
                    ForEach(active) { photo in
                        Button { task = photo } label: { OrganizingRecordRow(photo: photo) }
                            .buttonStyle(.plain).accessibilityIdentifier("draft-task-\(photo.id)")
                            .swipeActions { delete(photo.id, "tasks") }
                    }
                    ForEach(earlier) { record in Button(record.title) { legacy = record } }
                }.listRowBackground(NestStyle.paper)
            }
            if !items.isEmpty {
                Section("物品草稿") {
                    ForEach(items) { entry in
                        Button { item = entry } label: {
                            row(entry.name.isEmpty ? "未命名物品" : entry.name, image: entry.image, date: entry.created)
                        }.buttonStyle(.plain).accessibilityIdentifier("resume-item-\(entry.id)")
                            .swipeActions { delete(entry.id, "items") }
                    }
                }.listRowBackground(NestStyle.paper)
            }
            if !notes.isEmpty {
                Section("收藏草稿") {
                    ForEach(notes) { entry in
                        Button { note = entry } label: {
                            row(entry.draft.title.isEmpty ? "未命名收藏" : entry.draft.title, image: entry.draft.photos.first?.data, date: entry.date)
                        }.buttonStyle(.plain).accessibilityIdentifier("resume-collection-\(entry.id)")
                            .swipeActions { delete(entry.id, "collections") }
                    }
                }.listRowBackground(NestStyle.paper)
            }
            if active.isEmpty && earlier.isEmpty && items.isEmpty && notes.isEmpty {
                Text("没有未完成的记录。").foregroundStyle(NestStyle.muted).listRowBackground(NestStyle.paper)
            }
            Section {
                NavigationLink { PhotoArchive() } label: { Label("查看照片库", systemImage: "photo.stack") }
            }.listRowBackground(NestStyle.paper)
        }.nestFormBackdrop().navigationTitle("未完成").navigationBarTitleDisplayMode(.inline)
            .task { load() }
            .sheet(item: $task) { OrganizingEntryView(photo: $0) }
            .sheet(item: $legacy) { OrganizingTaskView(record: $0) }
            .sheet(item: $item, onDismiss: load) { draft in
                ItemEditorView(record: records.first { $0.id == draft.edited }, draft: draft)
            }
            .sheet(item: $note, onDismiss: load) { draft in
                InspirationEditorView(record: collections.first { $0.id == draft.edited }, draft: draft)
            }
            .confirmationDialog("丢弃这份草稿？", isPresented: Binding(get: { remove != nil }, set: { if !$0 { remove = nil } }), titleVisibility: .visible, presenting: remove) { row in
                Button("丢弃草稿", role: .destructive) { discard(row) }
            } message: { entry in
                Text(entry.kind == "tasks" ? "照片仍会保留在照片库里，整理进度会被清除。" : "已保存的正式记录不会被修改。")
            }
            .alert("草稿还未删除，请重试", isPresented: $failed) { Button("知道了", role: .cancel) {} }
    }
    private func row(_ title: String, image: Data?, date: Date) -> some View {
        HStack {
            LibraryThumbnail(data: image, symbol: "doc")
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.headline)
                Text(date, format: .dateTime.month().day().hour().minute()).font(.caption).foregroundStyle(NestStyle.muted)
            }
        }
    }
    private func delete(_ id: UUID, _ kind: String) -> some View {
        Button("丢弃", role: .destructive) { remove = Removal(id: id, kind: kind) }
    }
    private func discard(_ entry: Removal) {
        do {
            if entry.kind == "tasks" {
                guard let record = active.first(where: { $0.id == entry.id }) else { return }
                record.sortingData = nil
                try context.save()
                OrganizingLiveActivity.hide(entry.id)
            } else {
                try NestDrafts.remove(entry.id, kind: entry.kind)
            }
            load()
        } catch { context.rollback(); failed = true }
    }
    private func load() {
        guard !demo else { return }
        items = NestDrafts.read(ItemDraft.self, kind: "items").sorted { $0.created > $1.created }
        notes = NestDrafts.read(SavedInspirationDraft.self, kind: "collections").sorted { $0.date > $1.date }
    }
}
