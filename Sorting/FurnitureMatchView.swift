import SwiftUI
import SwiftData

struct FurnitureMatchView: View {
    let session: OrganizingSession
    let imageData: Data
    let onSave: (OrganizingTarget) -> Bool

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \HabitatRecord.updatedAt, order: .reverse) private var homes: [HabitatRecord]
    @State private var locations: [Location] = []
    @State private var location: Location?
    @State private var kind: FurnitureKind = .desk
    @State private var selection: FurniturePlacement?
    @State private var notice: String?
    @State private var moved = false
    @State private var newName = ""
    @State private var draftName = ""
    @State private var renaming = false
    private var cleanedName: String { newName.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var cleanedDraftName: String { draftName.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var duplicateName: Bool {
        !isExisting && (location?.contents.contains { $0.name.localizedCaseInsensitiveCompare(cleanedName) == .orderedSame } ?? false)
    }

    private struct Location: Identifiable {
        let home: HabitatRecord
        let layout: HabitatLayout
        let room: RoomUnit
        let newHome: Bool
        var id: UUID { room.id }
        var title: String { home.name + " · " + room.name }
        var contents: [FurniturePlacement] { (layout.furniture ?? []).filter { $0.roomID == room.id } }
    }

    private var matching: [FurniturePlacement] {
        location?.contents.filter { $0.kind == kind } ?? []
    }

    private var isExisting: Bool {
        guard let selection else { return false }
        return matching.contains { $0.id == selection.id }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    photoCard
                    if let location {
                        if !isExisting && selection != nil {
                            VStack(alignment: .leading, spacing: 6) {
                                Button {
                                    draftName = newName
                                    renaming = true
                                } label: {
                                    HStack(spacing: 12) {
                                        Text(newName).foregroundStyle(NestStyle.ink)
                                        Spacer(minLength: 0)
                                        Label("改名", systemImage: "pencil")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(NestStyle.moss)
                                    }
                                    .frame(minHeight: 44)
                                    .padding(.horizontal, 14)
                                    .nestPaperSurface()
                                    .contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("修改家具名称")
                                .accessibilityValue(newName)
                                .accessibilityIdentifier("match-name-edit")
                                if duplicateName {
                                    Text("房间里已有同名家具，请换个名字或关联已有家具。")
                                        .font(.footnote).foregroundStyle(NestStyle.berry)
                                }
                            }
                        }
                        roomCard(location)
                        if !matching.isEmpty {
                            Menu {
                                ForEach(matching) { item in
                                    Button(item.name) { choose(item) }
                                }
                                Button("新添一件", systemImage: "plus") { placeNew() }
                            } label: {
                                Label(isExisting ? "关联已有的" + (selection?.name ?? kind.title) : "新添一件" + kind.title,
                                      systemImage: "chevron.up.chevron.down")
                                .frame(minHeight: 44)
                            }.accessibilityIdentifier("match-existing")
                        }
                    }
                    if let notice {
                        Label(notice, systemImage: "info.circle").font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }.padding(20)
            }
            .background(NestStyle.canvas)
            .foregroundStyle(NestStyle.ink)
            .navigationTitle("放进我的空间")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(isExisting ? "保存位置并关联" : "放在这里", systemImage: "checkmark") {
                    save()
                }.buttonStyle(NestTactileButton())
                    .disabled(selection == nil || (!isExisting && (duplicateName || cleanedName.isEmpty)))
                    .accessibilityIdentifier("match-save")
                    .padding(.horizontal, 20).padding(.vertical, 10)
                    .background(NestStyle.canvas)
            }
            .alert("修改家具名称", isPresented: $renaming) {
                TextField("家具名称", text: $draftName)
                    .accessibilityIdentifier("match-name")
                Button("取消", role: .cancel) {}
                Button("确定") { newName = cleanedDraftName }
                    .disabled(cleanedDraftName.isEmpty || cleanedDraftName.count > 32)
            } message: {
                Text("最多 32 个字。")
            }
            .onAppear { if location == nil { prepare() } }
        }
    }

    private var photoCard: some View {
        HStack(spacing: 16) {
            if let image = UIImage(data: imageData) {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: 100, height: 100).clipShape(.rect(cornerRadius: 18))
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(session.kind == .corner && suggestedKind == nil ? "选择家具" : "照片对应的家具")
                    .font(.subheadline).foregroundStyle(.secondary)
                Menu {
                    ForEach(FurnitureKind.allCases) { option in
                        Button(option.title, systemImage: option.symbol) {
                            kind = option
                            selectPreferred()
                        }.accessibilityIdentifier("match-kind-" + option.rawValue)
                    }
                } label: {
                    HStack {
                        Text(kind.title).font(.system(.title2, design: .rounded, weight: .bold))
                        Image(systemName: "chevron.up.chevron.down").font(.footnote)
                    }.frame(minHeight: 44)
                }.accessibilityIdentifier("match-kind")
            }
            Spacer()
        }.padding(14).background(NestStyle.paper, in: .rect(cornerRadius: 24))
    }

    private func roomCard(_ place: Location) -> some View {
        VStack(spacing: 8) {
            HStack {
                Menu {
                    ForEach(locations) { item in
                        Button(item.title) {
                            location = item
                            selectPreferred()
                        }
                    }
                } label: {
                    Label(place.title, systemImage: "chevron.down")
                        .font(.headline).frame(minHeight: 44)
                }.accessibilityIdentifier("match-room")
                Spacer()
                Button("旋转", systemImage: "rotate.right") { rotate() }
                    .buttonStyle(.bordered).disabled(selection == nil)
                    .accessibilityIdentifier("match-rotate")
            }
            MiniatureRoomView(furniture: displayedFurniture(place), room: place.room,
                              selectedID: selection?.id, showsAmbientBackdrop: true,
                              onMove: move)
                .frame(height: 300)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("家具位置")
                .accessibilityValue(selection.map { "\($0.x),\($0.z)" } ?? "")
                .accessibilityIdentifier("match-scene")
            Label(moved ? "已调整位置" : "拖动家具调整位置", systemImage: moved ? "checkmark.circle" : "hand.draw")
                .font(.subheadline.weight(.medium)).foregroundStyle(NestStyle.moss)
                .accessibilityIdentifier("match-position")
        }.padding(16).background(NestStyle.paper, in: .rect(cornerRadius: 26))
    }

    private func displayedFurniture(_ place: Location) -> [FurniturePlacement] {
        guard let selection else { return place.contents }
        return place.contents.filter { $0.id != selection.id } + [selection]
    }

    private var suggestedKind: FurnitureKind? { session.furnitureSuggestion }

    private func prepare() {
        kind = suggestedKind ?? .desk
        locations = homes.flatMap { home -> [Location] in
            guard home.archivedAt == nil, let layout = try? home.decodedLayout(), layout.isValid else { return [] }
            return layout.rooms.map { Location(home: home, layout: layout, room: $0, newHome: false) }
        }
        if locations.isEmpty {
            let category: HabitatKind = kind == .wardrobe ? .dorm : .workspace
            if let template = SpaceTemplate.options(for: category, style: .apartment).first {
                let newHome = HabitatRecord(name: template.title, template: template)
                if let layout = try? newHome.decodedLayout(), let room = layout.rooms.first {
                    locations = [Location(home: newHome, layout: layout, room: room, newHome: true)]
                }
            }
        }
        location = locations.first { $0.room.id == session.target?.roomID }
            ?? locations.first { place in place.contents.contains { $0.kind == kind } }
            ?? locations.first
        if let previous = location?.contents.first(where: { $0.id == session.target?.furnitureID }) {
            kind = previous.kind
            choose(previous)
        } else { selectPreferred() }
    }

    private func selectPreferred() {
        if let existing = matching.first { choose(existing) }
        else { placeNew() }
    }

    private func placeNew() {
        guard let location else { return }
        guard let candidate = FurnitureGeometry.firstAvailable(kind: kind, room: location.room, placements: location.contents) else {
            selection = nil
            notice = "这里放不下，换个房间试试。"
            return
        }
        let center = FurnitureGeometry.moved(candidate, x: Double(location.room.width) / 2,
                                              z: Double(location.room.depth) / 2,
                                              room: location.room, placements: location.contents)
        choose(center ?? candidate)
        newName = candidate.name
        var number = 1
        while duplicateName {
            number += 1
            newName = kind.title + String(number)
        }
    }

    private func choose(_ item: FurniturePlacement) {
        selection = item
        notice = nil
        moved = false
    }

    private func move(_ id: UUID, _ x: Double, _ z: Double) {
        guard let location, let item = selection, item.id == id else { return }
        let clampedX = min(max(item.width / 2, x), Double(location.room.width) - item.width / 2)
        let clampedZ = min(max(item.depth / 2, z), Double(location.room.depth) - item.depth / 2)
        update(FurnitureGeometry.moved(item, x: clampedX, z: clampedZ, room: location.room, placements: location.contents))
    }

    private func rotate() {
        guard let location, let item = selection else { return }
        update(FurnitureGeometry.rotated(item, room: location.room, placements: location.contents))
    }

    private func update(_ item: FurniturePlacement?) {
        guard let item else { notice = "这里放不下，往旁边挪一点。"; return }
        selection = item
        moved = true
        notice = nil
    }

    private func save() {
        guard let location, var selection else { return }
        if !isExisting {
            guard !duplicateName, !cleanedName.isEmpty else { return }
            selection.name = cleanedName
        }
        let home = location.home
        do {
            var layout = try home.decodedLayout()
            guard home.archivedAt == nil, layout == location.layout, location.newHome || homes.contains(where: { $0.id == home.id }) else {
                prepare()
                notice = "房间已变动，请重新选择位置。"
                return
            }
            var contents = layout.furniture ?? []
            if let index = contents.firstIndex(where: { $0.id == selection.id }) {
                contents[index] = selection
            } else { contents.append(selection) }
            layout.furniture = contents
            guard layout.isValid else { notice = "这里放不下，请换个位置。"; return }
            if location.newHome { context.insert(home) }
            try home.updateLayout(layout)
            guard let target = OrganizingTarget.choices(in: [home]).first(where: { $0.furnitureID == selection.id }) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            // The parent saves the session and furniture in the same context. A repeated
            // association can be a session no-op while the furniture itself has moved.
            guard onSave(target) else { throw CocoaError(.fileWriteUnknown) }
            if context.hasChanges { try context.save() }
            dismiss()
        } catch {
            context.rollback()
            prepare()
            notice = "没有保存成功，请再试一次。"
        }
    }
}
