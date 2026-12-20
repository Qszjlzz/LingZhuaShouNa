import SwiftData
import SwiftUI

struct LocationRemoval: View {
    let home: HabitatRecord
    var furniture: FurniturePlacement? = nil
    let done: () -> Void
    @Query private var homes: [HabitatRecord]
    @Query private var inventory: [InventoryRecord]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var choosing = false
    @State private var target: InventoryPlacement?
    @State private var confirming = false
    @State private var busy = false
    @State private var failure: String?
    private var title: String { furniture?.name ?? home.name }
    private var noun: String { furniture == nil ? "空间" : "家具" }
    private var linked: [InventoryRecord] {
        inventory.filter { $0.habitatID == home.id && (furniture == nil || $0.furnitureID == furniture?.id) }
    }
    private var affectedPlans: Int {
        inventory.filter { item in
            guard let plan = item.plannedLocation else { return false }
            return plan.habitat == home.id && (furniture == nil || plan.furniture == furniture?.id)
        }.count
    }
    private var consequence: String {
        if let target { return "将 \(linked.count) 件物品的位置改为「\(target.location)」。" }
        return linked.isEmpty ? "这里没有关联的物品。" : "\(linked.count) 件物品将保留在物品库，标为待归位。"
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Label("即将移除「\(title)」", systemImage: "exclamationmark.circle")
                        .font(.headline).foregroundStyle(NestStyle.honey)
                    Text(furniture == nil ? "移除会同时清除这个空间的布局、家具和窗景。物品、照片和收藏会保留。如果以后还想使用这个空间，可以改用归档。" :
                        "物品和照片会保留，可以一起迁到别处，或在物品库中稍后归位。").font(.subheadline)
                    if furniture == nil && homes.count == 1 && !home.rewardedTaskIDs.isEmpty {
                        Text("这是最后一个空间，移除后本地积分记录也会清除。").font(.subheadline).foregroundStyle(NestStyle.berry)
                    }
                    if affectedPlans > 0 {
                        Text("指向此处的 \(affectedPlans) 个移位计划会取消。").font(.subheadline).foregroundStyle(NestStyle.muted)
                    }
                    if !linked.isEmpty {
                        Label("\(linked.count) 件物品需要处理", systemImage: "shippingbox").font(.headline)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 12)], spacing: 12) {
                            ForEach(linked) { item in
                                VStack(spacing: 8) {
                                    LibraryThumbnail(data: item.imageData, symbol: "shippingbox")
                                    Text(item.name).font(.headline)
                                    Text(LibraryItemLocation.displayName(for: item, in: homes)).font(.caption).foregroundStyle(NestStyle.muted)
                                }.multilineTextAlignment(.center).padding(12).frame(maxWidth: .infinity).nestPaperSurface()
                            }
                        }
                        if let target { Label(target.location, systemImage: "mappin.and.ellipse").font(.subheadline) }
                        Button(target == nil ? "全部迁到另一处" : "更换位置", systemImage: "arrow.right") { choosing = true }
                            .buttonStyle(NestSecondaryButton()).accessibilityIdentifier("transfer-all")
                        if target != nil {
                            Button("改为待归位") { target = nil }.frame(minHeight: 44)
                        }
                    }
                }.foregroundStyle(NestStyle.ink).padding(20)
            }.background { NestWarmBackdrop() }
                .navigationTitle("移除前确认").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
                .safeAreaInset(edge: .bottom) {
                    Button(linked.isEmpty ? "移除\(noun)" : (target == nil ? "移除\(noun)，物品转为待归位" : "迁移物品并移除\(noun)"),
                           role: .destructive) { confirming = true }
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                        .background(NestStyle.berry.opacity(0.10), in: Capsule())
                        .disabled(busy).accessibilityIdentifier("review-removal")
                        .padding(18).background(NestStyle.wash)
                }
                .sheet(isPresented: $choosing) {
                    PlacementPicker(original: target ?? InventoryPlacement(), excludingHabitat: furniture == nil ? home.id : nil,
                                    excludingFurniture: furniture?.id, allowEmpty: false, title: "物品的新位置") { target = $0 }
                }
                .confirmationDialog("确认移除「\(title)」？", isPresented: $confirming, titleVisibility: .visible) {
                    Button("确认移除", role: .destructive, action: remove).accessibilityIdentifier("confirm-removal")
                    Button("取消", role: .cancel) {}
                } message: { Text(consequence) }
                .alert("没有移除，原来的记录还在", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
                    Button("知道了", role: .cancel) {}
                } message: { Text(failure ?? "") }
        }
    }
    private func remove() {
        guard !busy else { return }
        busy = true
        do {
            try LocationChanges.remove(home: home, furniture: furniture, transfer: target, context: context)
            done()
        } catch { busy = false; failure = error.localizedDescription }
    }
}
