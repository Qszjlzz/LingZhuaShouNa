import SwiftData
import SwiftUI

struct DailyReset: View {
    var preferredID: UUID?
    var currentHome: UUID?
    @Query(sort: \CaptureRecord.createdAt, order: .reverse) private var captures: [CaptureRecord]
    @Query private var homes: [HabitatRecord]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var selection: UUID?
    @State private var picker = false
    @State private var current: Data?
    @State private var created: CaptureRecord?
    @State private var failed = false
    @State private var saving = false

    private struct Baseline: Identifiable {
        var id: UUID
        var session: OrganizingSession
        var title: String { session.spaceName + " · " + session.updatedAt.formatted(.dateTime.month().day().hour().minute()) }
    }
    private var options: [Baseline] {
        captures.compactMap { record in
            guard let session = OrganizingSession.read(record.sortingData), session.isFinished else { return nil }
            if let target = session.target, let owner = homes.first(where: { $0.id == target.homeID }), owner.archivedAt != nil { return nil }
            return Baseline(id: record.id, session: session)
        }.sorted { $0.session.updatedAt > $1.session.updatedAt }
    }
    private var selected: Baseline? {
        options.first(where: { $0.id == (selection ?? preferredID) })
            ?? options.first(where: { $0.session.target?.homeID == currentHome }) ?? options.first
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    if let selected {
                        Button { picker = true } label: {
                            HStack {
                                Text("恢复基准").font(.caption).foregroundStyle(NestStyle.muted)
                                Text(selected.title).multilineTextAlignment(.leading)
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption)
                            }.padding(16).nestPaperSurface()
                        }.buttonStyle(NestSpringButton()).accessibilityIdentifier("select-baseline")
                        if let image = selected.session.after {
                            OrganizingMarkedPhoto(data: image, label: "上次的完成照", maxHeight: 170)
                        }
                        VStack(spacing: 0) {
                            ForEach(selected.session.stages) { stage in
                                HStack {
                                    Image(systemName: stage.group.symbol).foregroundStyle(NestStyle.berry)
                                        .frame(width: 32, height: 36)
                                    Text(stage.title)
                                    Spacer()
                                    Text(stage.position.shortName).foregroundStyle(NestStyle.muted)
                                }.font(.subheadline).frame(minHeight: 50)
                                if stage.id != selected.session.stages.last?.id { Divider() }
                            }
                        }.padding(.horizontal, 14).padding(.vertical, 8).nestPaperSurface()
                        Label("请拍下现在的样子，再核对上次的位置。原有物品记录不会自动改动。", systemImage: "info.circle")
                            .font(.footnote).foregroundStyle(NestStyle.muted)
                        if let current { OrganizingMarkedPhoto(data: current, label: "现在的样子", maxHeight: 185) }
                        OrganizingPhotoControls(subject: "现在的样子", captureTitle: current == nil ? "拍现状" : "重拍") { current = $0 }
                    } else {
                        ModelIllustration(name: "Model-workspace").frame(height: 242).frame(maxWidth: .infinity)
                        Text("还没有可恢复的摆法").font(.title2.bold())
                        Text("先完成一次整理，就能在这里按上次的位置恢复。").foregroundStyle(NestStyle.muted)
                    }
                }.padding(20).foregroundStyle(NestStyle.ink)
            }.background { NestWarmBackdrop() }
                .navigationTitle("恢复摆法").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("返回") { dismiss() } } }
                .safeAreaInset(edge: .bottom) {
                    if selected != nil {
                        Button("开始恢复", action: start).buttonStyle(NestPrimaryButton())
                            .disabled(current == nil || saving).accessibilityIdentifier("start-reset")
                            .padding(18).background(NestStyle.wash)
                    }
                }
                .sheet(isPresented: $picker) { baselines }
                .sheet(item: $created, onDismiss: { dismiss() }) { photo in OrganizingEntryView(photo: photo) }
                .alert("没有创建新任务，请重试", isPresented: $failed) { Button("知道了", role: .cancel) {} }
        }
    }
    private var baselines: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(options) { option in
                        Button {
                            if selected?.id != option.id { current = nil }
                            selection = option.id
                            picker = false
                        } label: {
                            HStack {
                                Label(option.title, systemImage: "clock.arrow.circlepath")
                                Spacer()
                                if selected?.id == option.id { Image(systemName: "checkmark") }
                            }.foregroundStyle(NestStyle.ink).padding(18).nestPaperSurface()
                        }.buttonStyle(NestSpringButton()).accessibilityIdentifier("baseline-" + option.id.uuidString)
                    }
                }.padding(18)
            }.background { NestWarmBackdrop() }.navigationTitle("恢复基准选择").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { picker = false } } }
        }.presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
    }
    private func start() {
        guard !saving, let selected, let current, UIImage(data: current) != nil else { return }
        let target = OrganizingTarget.choices(in: homes).first {
            $0.id == selected.session.target?.id && $0.homeID == selected.session.target?.homeID
        }
        guard let next = selected.session.dailyReset(sourceID: selected.id, target: target) else { failed = true; return }
        saving = true
        do {
            let photo = CaptureRecord(imageData: current)
            photo.sortingData = try JSONEncoder().encode(next)
            context.insert(photo)
            try context.save()
            created = photo
        } catch { context.rollback(); failed = true; saving = false }
    }
}
