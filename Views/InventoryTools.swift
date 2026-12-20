import SwiftUI
import SwiftData

struct PlacementPicker: View {
    var original: InventoryPlacement
    var excludingHabitat: UUID? = nil
    var excludingFurniture: UUID? = nil
    var allowEmpty = true
    var title = "选择位置"
    var confirm: (InventoryPlacement) -> Void
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \HabitatRecord.updatedAt, order: .reverse) private var homes: [HabitatRecord]
    @State private var draft = InventoryPlacement()
    @State private var manual = false
    @State private var ready = false

    private var available: [HabitatRecord] {
        homes.filter { $0.archivedAt == nil && $0.id != excludingHabitat }
    }
    private var home: HabitatRecord? { available.first { $0.id == draft.habitat } }
    private var layout: HabitatLayout? { try? home?.decodedLayout() }
    private var furniture: [FurniturePlacement] {
        (layout?.furniture ?? []).filter { $0.roomID == draft.room && $0.id != excludingFurniture }
    }
    private var selected: InventoryPlacement? {
        if manual {
            let value = String(draft.location.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
            return value.isEmpty ? nil : InventoryPlacement(location: value)
        }
        guard draft.habitat != nil || allowEmpty else { return nil }
        return draft.resolved(in: available)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(spacing: 0) {
                        if allowEmpty {
                            option("暂不指定", "clock", !manual && draft.habitat == nil, "position-none") {
                                draft = InventoryPlacement()
                                manual = false
                            }
                        }
                        option("手动记位置", "pencil", manual, "position-manual") {
                            if !manual { draft = InventoryPlacement(); manual = true }
                        }
                        if manual {
                            TextField("例如，书桌左侧抽屉", text: $draft.location)
                                .textFieldStyle(.roundedBorder).padding(.bottom, 12)
                                .accessibilityIdentifier("position-text")
                        }
                    }.padding(.horizontal, 14).nestPaperSurface()
                    if !available.isEmpty {
                        Text("空间").font(.headline)
                        VStack(spacing: 0) {
                            ForEach(available) { home in
                                option(home.name, home.kind.symbol, home.id == draft.habitat, "position-home-\(home.id)") {
                                    manual = false
                                    draft = InventoryPlacement(habitat: home.id)
                                }
                            }
                        }.padding(.horizontal, 14).nestPaperSurface()
                    }
                    if let layout {
                        Text("区域").font(.headline)
                        if layout.rooms.isEmpty {
                            Text("这个空间还没有区域，可以先手动记位置。").foregroundStyle(NestStyle.muted)
                        }
                        VStack(spacing: 0) {
                            ForEach(layout.rooms) { room in
                                let floor = layout.floors.first { $0.id == room.floorID }
                                let name = layout.floors.count > 1 ? (floor?.name ?? "") + " · " + room.name : room.name
                                option(name, "door.left.hand.open", room.id == draft.room, "position-room-\(room.id)") {
                                    draft = InventoryPlacement(habitat: draft.habitat, room: room.id)
                                }
                            }
                        }.padding(.horizontal, 14).nestPaperSurface()
                    }
                    if !furniture.isEmpty {
                        Text("家具与格位（选填）").font(.headline)
                        VStack(spacing: 0) {
                            ForEach(furniture) { unit in
                                option(unit.name, unit.kind.symbol, unit.id == draft.furniture, "position-unit-\(unit.id)") {
                                    draft.furniture = draft.furniture == unit.id ? nil : unit.id
                                    draft.slot = nil
                                }
                                if unit.id == draft.furniture {
                                    ForEach(unit.sections) { section in
                                        let slot = section.id
                                        option(section.name, "square.grid.2x2", slot == draft.slot, "position-slot-" + slot.rawValue) {
                                            draft.slot = draft.slot == slot ? nil : slot
                                        }.padding(.leading, 26)
                                    }
                                }
                            }
                        }.padding(.horizontal, 14).nestPaperSurface()
                    }
                }.padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    if let selected, !selected.isEmpty {
                        Text(selected.location).font(.subheadline).multilineTextAlignment(.center)
                    }
                    Button("确认位置") {
                        guard let selected else { return }
                        confirm(selected)
                        dismiss()
                    }.buttonStyle(NestPrimaryButton()).disabled(selected == nil)
                        .accessibilityIdentifier("position-confirm")
                }.padding(18).background(NestStyle.wash)
            }
            .foregroundStyle(NestStyle.ink)
            .background { NestWarmBackdrop() }
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
            .onAppear {
                guard !ready else { return }
                ready = true
                if original.resolved(in: available) != nil, excludingFurniture == nil || excludingFurniture != original.furniture {
                    draft = original
                    manual = original.habitat == nil && !original.location.isEmpty
                } else if !allowEmpty {
                    manual = true
                }
            }
        }
    }

    private func option(_ title: String, _ symbol: String, _ selected: Bool, _ id: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Label(title, systemImage: symbol).multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? NestStyle.moss : NestStyle.border)
            }.frame(minHeight: 50).contentShape(Rectangle())
        }.buttonStyle(NestSpringButton()).accessibilityIdentifier(id)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct MoveReview: View {
    let item: InventoryRecord
    let target: InventoryPlacement
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var homes: [HabitatRecord]
    @State private var failed = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    LibraryThumbnail(data: item.imageData, symbol: "shippingbox")
                    Text(item.name).font(.title2.bold())
                    VStack(spacing: 14) {
                        LabeledContent("现在", value: item.isPendingPlacement ? "待归位" : LibraryItemLocation.displayName(for: item, in: homes))
                        Divider()
                        LabeledContent("移到", value: target.isEmpty ? "待归位" : target.location)
                    }.padding(18).nestPaperSurface()
                    VStack(spacing: 12) {
                        Button(target.isEmpty ? "标记为待归位" : "已放好，确认归位") { save(plan: false) }
                            .buttonStyle(NestPrimaryButton()).accessibilityIdentifier("move-actual")
                        if !target.isEmpty {
                            Button("仅记计划，保留现在的位置") { save(plan: true) }
                                .buttonStyle(NestSecondaryButton()).accessibilityIdentifier("move-plan")
                        }
                    }
                }.padding(20).foregroundStyle(NestStyle.ink)
            }.background { NestWarmBackdrop() }
                .navigationTitle("确认移位").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
                .alert("位置已变更或未能保存，请重新选择", isPresented: $failed) { Button("知道了", role: .cancel) {} }
        }.presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
    }

    private func save(plan: Bool) {
        guard let validated = target.resolved(in: homes.filter { $0.archivedAt == nil }) else { failed = true; return }
        do { try validated.commit(to: item, planOnly: plan); try context.save(); dismiss() }
        catch { context.rollback(); failed = true }
    }
}

struct SimilarItemReview: View {
    let input: ItemDraft
    let matches: [InventoryRecord]
    let edit: (InventoryRecord) -> Void
    let add: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Query private var homes: [HabitatRecord]
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("是同一件吗？").font(.title2.bold())
                    Text("正在录入").font(.subheadline)
                    summary(input.name, input.image, input.placement.location)
                    Text("已有记录").font(.subheadline)
                    ForEach(matches) { record in
                        VStack(alignment: .trailing, spacing: 10) {
                            summary(record.name, record.imageData, LibraryItemLocation.displayName(for: record, in: homes))
                            Button("编辑这条记录") { edit(record) }.buttonStyle(NestSecondaryButton())
                                .accessibilityIdentifier("duplicate-edit-\(record.id)")
                        }
                    }
                    Button("仍然新增一件", action: add).buttonStyle(NestPrimaryButton()).accessibilityIdentifier("duplicate-add")
                }.padding(20).foregroundStyle(NestStyle.ink)
            }.background { NestWarmBackdrop() }
                .navigationTitle("核对物品").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("返回修改") { dismiss() } } }
        }
    }
    private func summary(_ title: String, _ image: Data?, _ detail: String) -> some View {
        HStack(spacing: 14) {
            LibraryThumbnail(data: image, symbol: "shippingbox")
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                Text(detail.isEmpty ? "待归位" : detail).font(.subheadline).foregroundStyle(NestStyle.muted)
            }
            Spacer()
        }.padding(12).nestPaperSurface()
    }
}

struct CategoryManager: View {
    @Query private var items: [InventoryRecord]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isDemoAccount) private var isDemo
    @AppStorage(NestLocal.categories) private var saved = ""
    @State private var session = ""
    @State private var input = ""
    @State private var editing: String?
    @State private var removing: String?
    @State private var failed = false
    private var values: [String] {
        Set(items.map(\.category) + (isDemo ? session : saved).components(separatedBy: "\n"))
            .subtracting(["", "未分类"]).sorted()
    }
    var body: some View {
        NavigationStack {
            List {
                Section(editing.map { "修改「\($0)」" } ?? "新增分类") {
                    HStack {
                        TextField("分类名称", text: $input).accessibilityIdentifier("category-name")
                        Button(editing == nil ? "添加" : "保存") { update(editing, to: input) }
                            .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityIdentifier("category-save")
                    }
                }.listRowBackground(NestStyle.paper)
                Section("分类") {
                    ForEach(values, id: \.self) { name in
                        HStack {
                            Text(name)
                            Spacer()
                            Text("\(items.filter { $0.category == name }.count)").foregroundStyle(NestStyle.muted)
                            Menu("分类操作", systemImage: "ellipsis.circle") {
                                Button("改名") { editing = name; input = name }
                                Button("移除分类", role: .destructive) { removing = name }
                            }.labelStyle(.iconOnly)
                        }
                    }
                }.listRowBackground(NestStyle.paper)
            }.nestFormBackdrop().navigationTitle("分类管理").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
                .confirmationDialog("移除分类后，物品会保留在「未分类」中。", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { name in
                    Button("移除分类", role: .destructive) { update(name, to: "未分类") }
                }
                .alert("分类没有保存，请重试", isPresented: $failed) { Button("知道了", role: .cancel) {} }
        }
    }
    private func update(_ old: String?, to input: String) {
        let value = String(input.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        guard !value.isEmpty else { return }
        var names = Set(values)
        if let old {
            names.remove(old)
            for item in items where item.category == old { item.category = value }
        }
        if value != "未分类" { names.insert(value) }
        do {
            try context.save()
            let result = names.sorted().joined(separator: "\n")
            if isDemo { session = result } else { saved = result }
            self.input = ""
            editing = nil
        } catch { context.rollback(); failed = true }
    }
}
