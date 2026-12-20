import SwiftUI

struct PhotoOverview: View {
    let session: OrganizingSession
    let original: Data
    let target: OrganizingTarget?
    let edit: (MarkRequest) -> Void
    let furniture: () -> Void
    let editGroup: (UUID) -> Void
    let follow: (UUID) -> Void
    let render: (OrganizingPhoto) -> Void
    @Environment(\.dynamicTypeSize) private var type
    @State private var raw = false
    @State private var zoom = false
    @State private var extra = false
    @State private var layout = false

    private var originals: [PhotoMark] { session.marks(in: .original) }
    private var extras: [PhotoMark] { session.marks(in: .supplement) }
    private var isExtra: Bool { !extras.isEmpty && (extra || originals.isEmpty) }
    private var current: OrganizingPhoto { isExtra ? .supplement : .original }
    private var marks: [PhotoMark] { isExtra ? extras : originals }
    private var image: Data { isExtra ? session.supplement ?? original : original }
    private var mode: PhotoGuideCanvas.Mode { raw ? .original : layout ? .layout : .overview }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !extras.isEmpty && !originals.isEmpty {
                Picker("查看照片", selection: $extra) {
                    Text("原照 · \(originals.count)").tag(false)
                    Text("补拍 · \(extras.count)").tag(true)
                }.pickerStyle(.segmented)
            }
            PhotoGuideCanvas(data: image, marks: marks, mode: mode,
                             clearArea: isExtra ? nil : session.clearArea, maximumHeight: type.isAccessibilitySize ? 290 : 380,
                             onPick: openStep)
                .accessibilityElement(children: .contain).accessibilityIdentifier("guide-photo")
            photoTools

            if !raw && layout {
                Text(marks.contains { $0.destination != nil }
                     ? "绿圈指向落点，橙圈标出原位。"
                     : "这里还没有确定的落点。点圈可以选位置。")
                    .font(.footnote).foregroundStyle(NestStyle.muted)
            } else if !raw, let summary = session.summaryOfPhoto(current) {
                Text(summary).font(.footnote).foregroundStyle(NestStyle.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("guide-summary")
            }
            steps
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    furnitureLink.fixedSize()
                    Spacer(minLength: 0)
                    effectLink.fixedSize()
                }
                VStack(alignment: .leading, spacing: 0) {
                    furnitureLink
                    effectLink
                }
            }.font(.subheadline.weight(.semibold))
        }
        .sheet(isPresented: $zoom) {
            PhotoZoomView(data: image, marks: marks, mode: mode == .original ? .overview : mode,
                          clearArea: isExtra ? nil : session.clearArea, initiallyHidden: raw)
        }
    }

    private var photoTools: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) {
                photoSwitches.fixedSize()
                Spacer(minLength: 0)
                markTools.fixedSize()
            }
            VStack(alignment: .leading, spacing: 0) {
                photoSwitches
                markTools
            }
        }.font(.subheadline.weight(.medium))
    }

    private var photoSwitches: some View {
        HStack(spacing: 4) {
            Button {
                raw = false
                layout = false
            } label: {
                Text(layout ? "返回标记" : "标记 \(marks.count)").padding(.horizontal, 11).frame(minHeight: 36)
                    .background(mode != .original ? NestStyle.apricot : Color.clear, in: Capsule())
            }.buttonStyle(.plain)
                .frame(minHeight: 44)
                .accessibilityAddTraits(mode != .original ? .isSelected : [])
                .accessibilityIdentifier("organizing-preview-switch-first")
            Button {
                raw = true
                layout = false
            } label: {
                Text("原图").padding(.horizontal, 11).frame(minHeight: 36)
                    .background(raw ? NestStyle.apricot : Color.clear, in: Capsule())
            }.buttonStyle(.plain)
                .frame(minHeight: 44)
                .accessibilityAddTraits(raw ? .isSelected : [])
                .accessibilityIdentifier("organizing-preview-switch-second")
        }.foregroundStyle(NestStyle.ink)
    }

    private var markTools: some View {
        HStack(spacing: 0) {
            Button("放大照片", systemImage: "arrow.up.left.and.arrow.down.right") { zoom = true }
                .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44).accessibilityIdentifier("guide-zoom")
            Menu {
                Button("补一个圈", systemImage: "plus.circle") { edit(.init(photo: current)) }
                    .accessibilityIdentifier("guide-add")
                Button(layout ? "返回原位标记" : "看建议落点", systemImage: "mappin.and.ellipse") {
                    layout.toggle()
                    raw = false
                }.accessibilityIdentifier("guide-layout")
                if !isExtra {
                    Button(session.clearArea == nil ? "圈出要留空的位置" : "调整留空区域", systemImage: "rectangle.dashed") {
                        edit(.init(clearing: true))
                    }.accessibilityIdentifier("guide-clear")
                }
            } label: {
                Label("标记工具", systemImage: "pencil.and.outline")
                    .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
            }.accessibilityIdentifier("guide-tools")
        }.foregroundStyle(NestStyle.cinnamon)
    }

    private var steps: some View {
        OrganizingDisclosure(title: "整理步骤", identifier: "guide-step-list",
                             detail: session.completed == 0 ? "共 \(session.stages.count) 步" : "已做 \(session.completed) / \(session.stages.count)") {
            ForEach(Array(session.stages.enumerated()), id: \.element.id) { offset, stage in
                Divider().padding(.leading, 39)
                row(stage, number: offset + 1)
            }
        }.font(.headline)
    }

    private var furnitureLink: some View {
        let matched = target?.furnitureID != nil
        return Button(action: furniture) {
            Label(matched ? (target?.title.split(separator: "·").last.map(String.init)?
                      .trimmingCharacters(in: .whitespaces) ?? "已存入空间") : "存入空间",
                  systemImage: matched ? "checkmark.circle" : "cube")
                .frame(minHeight: 44)
        }.buttonStyle(.plain)
            .foregroundStyle(NestStyle.ink)
            .accessibilityIdentifier("organizing-match-furniture")
    }

    private var effectLink: some View {
        Button("看摆放效果", systemImage: "photo.on.rectangle") { render(current) }
            .buttonStyle(.plain).foregroundStyle(NestStyle.cinnamon)
            .frame(minHeight: 44).accessibilityIdentifier("organizing-render")
    }


    private func row(_ stage: OrganizingStage, number: Int) -> some View {
        let done = stage.status == .done
        return HStack(spacing: 4) {
            Button { openStep(stage.id) } label: {
                HStack(spacing: 12) {
                    Group {
                        if done { Image(systemName: "checkmark") }
                        else { Text(String(number)).monospacedDigit() }
                    }.font(.subheadline.weight(.bold)).frame(width: 29, height: 29)
                        .foregroundStyle(done ? NestStyle.moss : NestStyle.cinnamon)
                        .background(done ? NestStyle.leaf : NestStyle.apricot, in: Circle())
                    VStack(alignment: .leading, spacing: 5) {
                        Text((stage.needsReview ? "可能是" : "") + stage.title)
                            .font(.headline)
                        Text(rowDetail(stage))
                            .font(.subheadline).foregroundStyle(NestStyle.muted).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    if stage.status == .later { Text("稍后").font(.caption) }
                }.frame(minHeight: 50).padding(.vertical, 9).contentShape(.rect)
            }.buttonStyle(.plain).accessibilityIdentifier("guide-row-\(number)")
            if !done {
                Button { select(stage.id) } label: {
                    Image(systemName: "pencil").font(.body.weight(.medium)).foregroundStyle(NestStyle.moss)
                        .frame(width: 44, height: 44).contentShape(.rect)
                }.accessibilityLabel("修改第 \(number) 步，" + stage.title)
                    .accessibilityIdentifier("guide-edit-\(number)")
            }
        }
    }

    private func openStep(_ id: UUID) {
        guard let stage = session.stages.first(where: { $0.id == id }),
              stage.photograph != nil, stage.status != .done else { select(id); return }
        follow(id)
    }

    private func rowDetail(_ stage: OrganizingStage) -> String {
        if stage.status == .done { return "已完成" }
        if stage.photograph == nil { return stage.needsReview ? "先确认这一组" : stage.position.shortName }
        let prefix = stage.photograph?.photo == .supplement ? "补拍 · " : ""
        if let box = stage.photograph?.box {
            let location = PhotoLayout.location(CGPoint(x: box.midX, y: box.midY))
            return prefix + location + " · " + stage.placementLine
        }
        return prefix + stage.placementLine
    }

    private func select(_ id: UUID) {
        guard let stage = session.stages.first(where: { $0.id == id }) else { return }
        guard let item = stage.photograph, stage.status != .done else { editGroup(id); return }
        edit(.init(stage: stage, photo: item.photo))
    }
}

/// Keep the photo and action card in the same places for marked items and grouped steps.
struct OrganizingFollowStep: View {
    let image: Data
    let stage: OrganizingStage
    let session: OrganizingSession
    let edit: () -> Void
    let overview: () -> Void
    @Environment(\.dynamicTypeSize) private var type
    @State private var zoom = false
    @State private var raw = false

    @State private var checking = false

    private var frame: OrganizingPhoto {
        if let item = stage.photograph { return item.photo }
        if session.supplement != nil,
           stage.observations.contains(where: { $0.photo == .supplement && $0.box != nil }) { return .supplement }
        return .original
    }

    private var marks: [PhotoMark] { session.marks(in: frame, only: stage.id) }
    private var freeArea: CGRect? { frame == .original ? session.clearArea : nil }
    private var stepNumber: Int { (session.stages.firstIndex(where: { $0.id == stage.id }) ?? 0) + 1 }
    private var step: OrganizingServiceAdvice.Step? { session.serviceStep(for: stage) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            progress
            photograph
            VStack(alignment: .leading, spacing: 10) {
                Text(stage.photograph != nil ? stage.photoInstruction(showingMarks: !raw) : stage.needsReview ? "先核对\(stage.title)" : stage.title)
                    .font(NestStyle.title).accessibilityAddTraits(.isHeader)
                    .fixedSize(horizontal: false, vertical: true)
                if stage.photograph == nil {
                    Text(stage.needsReview ? "看一下照片里的物品，确认是这一组后再整理。"
                         : step?.action ?? stage.instruction(in: session.kind))
                        .font(.subheadline).foregroundStyle(NestStyle.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if stage.photograph != nil {
                    Text(stage.actionHint(scene: session.sceneHint)).font(.subheadline).foregroundStyle(NestStyle.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                OrganizingStepIllustration(stage: stage, kind: session.kind, image: image, shelf: session.shelfSlot)
                if !stage.needsReview { stepTools }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(15).nestPaperSurface()
        }
        .foregroundStyle(NestStyle.ink)
        .sheet(isPresented: $zoom) {
            PhotoZoomView(data: image, marks: marks, mode: stage.photograph == nil ? .original : .step,
                          clearArea: freeArea, initiallyHidden: raw)
        }
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 3) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    progressText.fixedSize()
                    Spacer(minLength: 0)
                    photoActions.fixedSize()
                }
                VStack(alignment: .leading, spacing: 0) {
                    progressText
                    photoActions
                }
            }
            ProgressView(value: Double(session.completed), total: Double(max(1, session.stages.count)))
                .tint(NestStyle.cinnamon).accessibilityHidden(true)
        }
    }

    private var progressText: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("第 \(stepNumber) 步" + (frame == .supplement ? " · 补拍" : ""))
                .font(.subheadline.weight(.semibold))
            Text("已整理 \(session.completed) / \(session.stages.count) \(session.unitName)")
                .font(.caption).monospacedDigit().foregroundStyle(NestStyle.muted)
                .accessibilityIdentifier("organizing-progress")
        }
    }

    private var photoActions: some View {
        HStack(spacing: 0) {
            if stage.photograph != nil {
                Button { raw.toggle() } label: {
                    Label(raw ? "显示标记" : "查看原图", systemImage: raw ? "eye.slash" : "eye")
                        .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44).contentShape(.rect)
                }.accessibilityIdentifier("guide-toggle")
                Button { zoom = true } label: {
                    Label("放大照片", systemImage: "arrow.up.left.and.arrow.down.right")
                        .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44).contentShape(.rect)
                }.accessibilityIdentifier("guide-zoom")
            }
            overviewButton.padding(.leading, 8)
        }.font(.subheadline.weight(.semibold)).foregroundStyle(NestStyle.cinnamon)
    }

    private var overviewButton: some View {
        Button("看全部", action: overview).font(.subheadline.weight(.semibold))
            .foregroundStyle(NestStyle.cinnamon)
            .frame(minHeight: 44).accessibilityIdentifier("guide-show-all")
    }

    @ViewBuilder private var photograph: some View {
        if stage.photograph != nil {
            PhotoGuideCanvas(data: image, marks: marks, mode: raw ? .original : .step,
                             clearArea: raw ? nil : freeArea, maximumHeight: type.isAccessibilitySize ? 232 : 302,
                             onPick: { _ in edit() })
                .accessibilityElement(children: .contain).accessibilityIdentifier("organizing-original-photo")
        } else {
            let rectangles = stage.observations.filter { $0.photo == frame }.compactMap(\.box)
            OrganizingMarkedPhoto(data: image, label: (frame == .supplement ? "补拍 · " : "原照 · ") + stage.title,
                                  marks: rectangles, maxHeight: 302, showCaption: false)
                .accessibilityIdentifier("organizing-original-photo")
        }
    }

    private var stepTools: some View {
        VStack(alignment: .leading, spacing: 4) {
            let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                                                  : AnyLayout(HStackLayout(spacing: 10))
            layout {
                Button(stage.wantsPlacement ? "指定去处" : stage.photograph == nil ? "改分组或位置" : "调整标记",
                       systemImage: stage.wantsPlacement ? "mappin.and.ellipse" : "pencil", action: edit)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("organizing-edit-stage")
                if !type.isAccessibilitySize { Spacer(minLength: 0) }
                Button {
                    checking.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Text("检查摆法")
                        Image(systemName: checking ? "chevron.up" : "chevron.down").font(.caption)
                    }.frame(minHeight: 44).contentShape(.rect)
                }.accessibilityValue(checking ? "已展开" : "已收起")
                    .accessibilityIdentifier("organizing-step-check")
            }.buttonStyle(.plain).font(.subheadline.weight(.medium)).foregroundStyle(NestStyle.cinnamon)
            if checking {
                VStack(alignment: .leading, spacing: 8) {
                    if stage.photograph == nil {
                        Text(step?.check ?? stage.check)
                    } else {
                        Text(stage.reason(avoiding: freeArea, scene: session.sceneHint,
                                          preference: session.reference?.preference))
                        if stage.destination != nil { Text("确认那里平稳、放得下，再移动物品。") }
                    }
                    if let reason = step?.reason, !reason.isEmpty { Text(reason) }
                    if stage.position == .shelf, let slot = session.shelfSlot { Text(slot.summary) }
                }.frame(maxWidth: .infinity, alignment: .leading)
                    .font(.subheadline).foregroundStyle(NestStyle.muted).padding(.top, 8)
            }
        }
    }
}
