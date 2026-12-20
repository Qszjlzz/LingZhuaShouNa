import SwiftUI
import SwiftData

/// Rewards are keyed by the originating record, including when it is reopened or moved.
enum GrowthBalance {
    static func balance(_ homes: [HabitatRecord]) -> Int {
        let ids = Set(homes.flatMap { $0.rewardedTaskIDs })
        let earnings = ids.count * 10
        return homes.reduce(earnings) { amount, home in max(0, amount - max(0, home.growthSpent ?? 0)) }
    }
    @discardableResult
    static func reward(_ id: UUID, for session: OrganizingSession, in homes: [HabitatRecord]) -> Bool {
        guard session.isFinished, !homes.contains(where: { $0.rewardedTaskIDs.contains(id) }),
              let home = homes.first(where: { $0.id == session.target?.homeID })
                ?? homes.first(where: { $0.archivedAt == nil }) else { return false }
        var earned = home.rewardedTaskIDs
        earned.insert(id)
        home.rewardedTaskIDs = earned
        return true
    }
    static func upgrade(_ home: HabitatRecord, among homes: [HabitatRecord]) -> Bool {
        let level = home.windowLevel ?? 1
        guard (1...2).contains(level), home.archivedAt == nil, homes.contains(where: { $0.id == home.id }),
              balance(homes) >= WindowUpgrade.cost, var history = try? home.windowUpgrades() else { return false }
        let purchase = WindowUpgrade(habitatID: home.id, spaceName: home.name, level: level + 1, date: Date())
        history.append(purchase)
        guard let data = try? JSONEncoder().encode(history) else { return false }
        home.windowUpgradesData = data
        home.windowLevel = purchase.level
        home.growthSpent = (home.growthSpent ?? 0) + WindowUpgrade.cost
        return true
    }
}

struct GrowthRoom: View {
    @Query(sort: \HabitatRecord.createdAt) private var homes: [HabitatRecord]
    @State private var selected: HabitatRecord?
    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                NavigationLink { GrowthHistory() } label: {
                    HStack {
                        Label("可用积分", systemImage: "sun.max.fill").foregroundStyle(NestStyle.honey)
                        Spacer()
                        Text("\(GrowthBalance.balance(homes))").font(.title.bold()).monospacedDigit()
                        Image(systemName: "chevron.right").font(.caption)
                    }.padding(17).nestPaperSurface()
                }.buttonStyle(NestSpringButton()).accessibilityIdentifier("growth-history")
                if !homes.contains(where: { $0.archivedAt == nil }) {
                    ContentUnavailableView("先创建一个空间", systemImage: "house", description: Text("完成一处整理就能为小屋积攒积分。"))
                }
                ForEach(homes.filter { $0.archivedAt == nil }) { home in
                    VStack(spacing: 12) {
                        Text(home.name).font(.title3.bold())
                        WindowScene(level: home.windowLevel ?? 1)
                        HStack {
                            Text("窗景 · \(home.windowLevel ?? 1) 级").font(.headline)
                            Spacer()
                            Text(WindowScene.title(home.windowLevel ?? 1)).foregroundStyle(NestStyle.muted)
                        }
                        Button((home.windowLevel ?? 1) < 3 ? "预览下一级" : "查看满级窗景") { selected = home }
                            .buttonStyle(NestPrimaryButton()).accessibilityIdentifier("growth-preview-\(home.id)")
                    }.padding(18).nestPaperSurface()
                }
            }.padding(20).foregroundStyle(NestStyle.ink)
        }.background { NestWarmBackdrop() }
            .navigationTitle("成长房间").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $selected) { home in GrowthUpgrade(home: home) }
    }
}

private struct WindowScene: View {
    let level: Int
    static func title(_ level: Int) -> String { ["晨光", "暖阳", "星光花园"][min(2, max(0, level-1))] }
    var body: some View {
        ZStack {
            LinearGradient(colors: level == 3 ? [Color(red: 0.26, green: 0.34, blue: 0.51), Color(red: 0.9, green: 0.66, blue: 0.55)] :
                [level == 1 ? NestStyle.sky : NestStyle.wood, NestStyle.leaf], startPoint: .top, endPoint: .bottom)
            if level == 3 {
                HStack(alignment: .top) {
                    Image(systemName: "moon.stars.fill").font(.system(size: 32)).padding(.top, 14)
                    Spacer()
                    Image(systemName: "sparkles").padding(.trailing, 30)
                }.foregroundStyle(.yellow).padding(25).frame(maxHeight: .infinity, alignment: .top)
            } else {
                Image(systemName: level == 1 ? "cloud.sun.fill" : "sun.max.fill")
                    .font(.system(size: 38)).symbolRenderingMode(.multicolor)
                    .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            ModelIllustration(name: "Model-living").padding(.vertical, 12)
            if level > 1 {
                Image(systemName: level == 2 ? "leaf.fill" : "leaf.circle.fill")
                    .font(.largeTitle).foregroundStyle(NestStyle.moss).padding(20)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
        }.frame(height: 230).clipShape(.rect(cornerRadius: 24))
            .accessibilityElement(children: .ignore).accessibilityLabel(Self.title(level))
    }
}

private struct GrowthUpgrade: View {
    let home: HabitatRecord
    @Query private var homes: [HabitatRecord]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var confirm = false
    @State private var failed = false
    @State private var saving = false
    private var level: Int { home.windowLevel ?? 1 }
    private var balance: Int { GrowthBalance.balance(homes) }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    WindowScene(level: min(3, level + 1))
                    Text(WindowScene.title(min(3, level + 1))).font(.title.bold())
                    Text(level == 3 ? "窗景已经满级" : "窗景 \(level) 级 → \(level + 1) 级").font(.headline)
                    LabeledContent("可用积分", value: "\(balance)").padding(16).nestPaperSurface()
                    if level < 3 {
                        Button(balance < 10 ? "还差 \(10 - balance) 积分" : "用 10 积分升级") { confirm = true }
                            .buttonStyle(NestPrimaryButton()).disabled(balance < 10 || saving)
                            .accessibilityIdentifier("upgrade-window")
                    }
                }.padding(20).foregroundStyle(NestStyle.ink)
            }.background { NestWarmBackdrop() }.navigationTitle("窗景预览").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
                .confirmationDialog("用 10 积分升级「\(home.name)」的窗景？", isPresented: $confirm, titleVisibility: .visible) {
                    Button("确认升级") {
                        guard !saving else { return }
                        saving = true
                        guard GrowthBalance.upgrade(home, among: homes) else { saving = false; failed = true; return }
                        do { try context.save(); dismiss() }
                        catch { context.rollback(); saving = false; failed = true }
                    }
                    Button("取消", role: .cancel) {}
                }
                .alert("未完成升级，积分没有扣除", isPresented: $failed) { Button("知道了", role: .cancel) {} }
        }
    }
}

struct GrowthHistory: View {
    @Query private var homes: [HabitatRecord]
    @Query private var captures: [CaptureRecord]
    @Query private var collections: [InspirationRecord]
    @State private var selected: Entry?
    private struct Entry: Identifiable {
        let id: UUID
        let title: String
        let space: String
        let amount: Int
        var date: Date?
        var destination: UUID?
    }
    private var entries: [Entry] {
        var rows: [Entry] = []
        var seen = Set<UUID>()
        for home in homes {
            for id in home.rewardedTaskIDs where seen.insert(id).inserted {
                let capture = captures.first { $0.id == id }
                let session = OrganizingSession.read(capture?.sortingData)
                let inspiration = collections.first { $0.id == id }
                rows.append(Entry(id: id, title: session?.spaceName ?? inspiration?.title ?? "已完成的整理",
                                  space: home.name, amount: 10, date: session?.updatedAt ?? inspiration?.organizingAwardedAt))
            }
            let upgrades = (try? home.windowUpgrades()) ?? []
            for entry in upgrades {
                rows.append(Entry(id: entry.id, title: "窗景升级 · \(WindowScene.title(entry.level))",
                                  space: entry.spaceName, amount: -WindowUpgrade.cost,
                                  date: entry.date, destination: entry.habitatID))
            }
            let legacy = (home.growthSpent ?? 0) - upgrades.count * WindowUpgrade.cost
            if legacy > 0 {
                rows.append(Entry(id: home.id, title: "早期升级 · 合计", space: home.name, amount: -legacy))
            }
        }
        return rows.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }
    var body: some View {
        ScrollView {
            VStack(spacing: 15) {
                VStack(spacing: 6) {
                    Text("可用积分").font(.subheadline)
                    Text("\(GrowthBalance.balance(homes))").font(.system(size: 50, weight: .bold, design: .rounded))
                }.frame(maxWidth: .infinity).padding(22).background(NestStyle.leaf, in: .rect(cornerRadius: 26))
                if entries.isEmpty { Text("完成一次空间整理，可获得 10 积分。").foregroundStyle(NestStyle.muted) }
                ForEach(entries) { row in
                    Button { selected = row } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(row.title).font(.headline)
                                Text(row.space).font(.caption).foregroundStyle(NestStyle.muted)
                            }
                            Spacer()
                            Text(row.amount > 0 ? "+\(row.amount)" : String(row.amount)).font(.headline)
                            Image(systemName: "chevron.right").font(.caption)
                        }.padding(15).nestPaperSurface()
                    }.buttonStyle(NestSpringButton()).accessibilityIdentifier("growth-entry-\(row.id)")
                }
            }.padding(20).foregroundStyle(NestStyle.ink)
        }.background { NestWarmBackdrop() }.navigationTitle("积分明细").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $selected) { row in
                NavigationStack {
                    VStack(spacing: 18) {
                        Text(row.amount > 0 ? "+\(row.amount)" : String(row.amount)).font(.largeTitle.bold())
                        Text(row.title).font(.headline)
                        Text(row.space).foregroundStyle(NestStyle.muted)
                        if let date = row.date { Text(date, format: .dateTime.year().month().day().hour().minute()) }
                        if row.amount < 0, let destination = row.destination {
                            if let home = homes.first(where: { $0.id == destination && $0.archivedAt == nil }) {
                                NavigationLink("查看当前窗景") {
                                    VStack(spacing: 18) {
                                        WindowScene(level: home.windowLevel ?? 1)
                                        Text(WindowScene.title(home.windowLevel ?? 1)).font(.headline)
                                    }.padding(20).navigationTitle(home.name).navigationBarTitleDisplayMode(.inline)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity).background { NestWarmBackdrop() }
                                }.buttonStyle(NestSecondaryButton())
                            } else {
                                Text("原空间已归档或移除").font(.footnote).foregroundStyle(NestStyle.muted)
                            }
                        } else if let photo = captures.first(where: { $0.id == row.id }) {
                            NavigationLink("查看整理结果") { OrganizingEntryView(photo: photo) }.buttonStyle(NestSecondaryButton())
                        } else if let task = collections.first(where: { $0.id == row.id }) {
                            NavigationLink("查看整理记录") { OrganizingTaskView(record: task) }.buttonStyle(NestSecondaryButton())
                        } else if row.amount < 0 {
                            NavigationLink("查看窗景") { GrowthRoom() }.buttonStyle(NestSecondaryButton())
                        }
                    }.padding(22).frame(maxWidth: .infinity, maxHeight: .infinity).background { NestWarmBackdrop() }
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { selected = nil } } }
                }.presentationDetents([.medium, .large])
            }
    }
}
