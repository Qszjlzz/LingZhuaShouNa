import PhotosUI
import SwiftData
import SwiftUI

struct OrganizingJourneyView: View {
    let photo: CaptureRecord
    let initialTarget: OrganizingTarget?
    let reference: InspirationRecord?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.organizingActivityRoute) private var activityRoute
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query(sort: \HabitatRecord.updatedAt, order: .reverse) private var homes: [HabitatRecord]
    @Query(sort: \InspirationRecord.createdAt, order: .reverse) private var collections: [InspirationRecord]
    @State private var session = OrganizingSession()
    @State private var ready = false
    @State private var unsupported = false
    @State private var busy: String?
    @State private var message: String?
    @State private var serviceHint: String?
    @State private var panel: OrganizingPanel?
    @Environment(\.isDemoAccount) private var isDemo
    @AppStorage(NestLocal.key("organizing.shareUsage.v1")) private var shareUsage = false
    @State private var editingRequest = false
    @State private var requestText = ""
    @State private var revisionUndo: PlanRevisionUndo?
    @State private var serviceConsent = false
    @State private var showOriginal = false
    @State private var showInventory = false
    @State private var growth = false
    @State private var conditionsReview = false
    @State private var dailyReset = false
    @State private var finishing: CompletionDraft?
    private struct CompletionDraft: Identifiable {
        var id = UUID()
        var session: OrganizingSession
    }
    @State private var matchingFurniture = false
    @State private var markRequest: MarkRequest?
    @State private var feedback = 0
    @State private var operation: Task<Void, Never>?
    @State private var activityVisible = false

    private var target: OrganizingTarget? {
        guard let saved = session.target else { return nil }
        return OrganizingTarget.choices(in: homes).first { $0.homeID == saved.homeID && $0.id == saved.id }
    }

    private var referenceImageForService: Data? {
        guard session.reference?.personalLayout == nil else { return nil }
        return session.reference?.image
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Color.clear.frame(height: 0).id("journey-top")
                        VStack(alignment: .leading, spacing: 14) {
                        if unsupported {
                            ContentUnavailableView("暂时读不到这份整理", systemImage: "archivebox",
                                description: Text("原照片和进度仍保留。可以回到拍照，另开一份整理。"))
                        } else if !ready {
                            OrganizingMarkedPhoto(data: photo.imageData, label: "整理前", maxHeight: 400, showCaption: false)
                            ProgressView("正在照片里找物品…").frame(maxWidth: .infinity, minHeight: 56)
                                .accessibilityIdentifier("organizing-loading")
                        } else if session.isPaused {
                            PausedJourney(session: session, image: photo.imageData) { resume, note in
                                if resume { mutate { $0.resume(note: note) } }
                                else if mutate({ $0.pause(note: note) }) { dismiss() }
                            }
                        } else {
                            switch session.phase {
                            case .preview: overview(proxy)
                            case .working: work
                            case .review: review
                            }
                        }
                        }
                    }.padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 22)
                }
                .onChange(of: session.isPaused) { _, _ in proxy.scrollTo("journey-top", anchor: .top) }
                .onChange(of: session.phase) { _, _ in proxy.scrollTo("journey-top", anchor: .top) }
                .onChange(of: session.pending?.id) { _, _ in
                    if session.phase != .preview || !session.isBuildingManually {
                        proxy.scrollTo("journey-top", anchor: .top)
                    }
                }
            }
            .background { NestStyle.canvas.ignoresSafeArea() }
            .navigationTitle(session.phase == .working && !session.isPaused ? "跟着整理" :
                              session.phase == .review ? "整理结果" : "整理这一处")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .accessibilityHint(ready && !unsupported && !session.isFinished ? "保留当前进度，稍后可以继续" : "")
                        .accessibilityIdentifier("organizing-close")
                }
                if ready && !unsupported && !session.isPaused {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        if session.phase == .working && canShowLiveActivity && activityVisible {
                            liveActivityButton.labelStyle(.iconOnly)
                        }
                        settingsMenu
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { if ready && !unsupported && !session.isPaused { actionBar } }
            .sheet(isPresented: $conditionsReview) {
                ConditionsReview(image: photo.imageData, original: session.conditions) { input in
                    mutate { $0.setConditions(input) }
                }
            }
            .sheet(isPresented: $dailyReset) { DailyReset(preferredID: photo.id) }
            .sheet(item: $finishing) { draft in
                CompletionReview(proposed: draft.session, before: photo.imageData) { next in
                    if commit(next) { feedback += 1; return true }
                    return false
                }
            }
            .task { await restore(); if !isDemo { OrganizingMetrics.sync() } }
            .onChange(of: shareUsage) { _, _ in if !isDemo { OrganizingMetrics.sync() } }
            .onAppear {
                activityRoute?.visiblePhoto = photo.id
                activityVisible = OrganizingLiveActivity.isShowing(photo.id)
            }
            .onDisappear {
                operation?.cancel()
                busy = nil
                if activityRoute?.visiblePhoto == photo.id { activityRoute?.visiblePhoto = nil }
            }
            .sensoryFeedback(.success, trigger: feedback)
            .sheet(item: $panel) { panel in panelView(panel) }
            .sheet(isPresented: $growth) {
                NavigationStack {
                    GrowthRoom().toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { growth = false } } }
                }
            }
            .sheet(item: $markRequest) { request in
                PhotoMarkEditor(request: request, data: image(for: request.photo), session: session) { draft in
                    let old = session
                    guard commit(draft) else { return false }
                    revisionUndo = PlanRevisionUndo(before: old, applied: session)
                    return true
                }
            }
            .sheet(isPresented: $matchingFurniture) {
                FurnitureMatchView(session: session, imageData: photo.imageData) { newTarget in
                    mutate { $0.assignTarget(newTarget) }
                }
            }
            .sheet(isPresented: $showInventory) {
                ItemEditorView(habitatID: target?.homeID, roomID: target?.roomID, furnitureID: target?.furnitureID,
                    location: target?.title ?? "")
            }
            .alert("整理提示", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("知道了", role: .cancel) {}
            } message: { Text(message ?? "") }
            .alert("调整这次摆法", isPresented: $editingRequest) {
                TextField("左边留空，书每天都用", text: $requestText)
                Button("取消", role: .cancel) {}
                Button("调整") {
                    let before = session
                    var draft = before
                    let result = draft.revisePlan(requestText)
                    if draft == before || commit(draft) {
                        if draft != before { revisionUndo = PlanRevisionUndo(before: before, applied: session) }
                        message = result
                        requestText = ""
                    }
                }.disabled(requestText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } message: {
                Text("例如「左边留空，电脑别动」「没有收纳盒」「今天只整理一组」。用逗号分隔，按整组调整。")
            }
            .confirmationDialog("用在线服务再看一次？", isPresented: $serviceConsent, titleVisibility: .visible) {
                Button(referenceImageForService == nil ? "仅发送这张照片" : "发送两张图并生成方案") { runService() }
                Button("取消", role: .cancel) {}
            } message: {
                let host = OrganizingPlanService.configured?.url.host ?? "配置的服务"
                Text(referenceImageForService == nil ? "整理前的照片会发送给\(host)分析。"
                    : "整理前照片和这次选中的参考图会发送给\(host)，用来生成适合这处空间的步骤。")
            }
        }.tint(NestStyle.actionTint)
    }

    private func image(for frame: OrganizingPhoto) -> Data {
        frame == .supplement ? session.supplement ?? photo.imageData : photo.imageData
    }

    private func editStage(_ stage: OrganizingStage) {
        if stage.status == .done {
            message = "这一步已经完成。需要重做时，可以在结果页的「核对整理步骤」里选择重做。"
        } else if let observation = stage.photograph {
            markRequest = .init(stage: stage, photo: observation.photo)
        } else { panel = .edit(stage.id) }
    }

    private func overview(_ proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            planHeader
            planStatus
            if session.hasPhotoGuide {
                PhotoOverview(session: session, original: photo.imageData, target: target,
                              edit: { markRequest = $0 }, furniture: { matchingFurniture = true },
                              editGroup: { id in
                                  if let stage = session.stages.first(where: { $0.id == id }) { editStage(stage) }
                              }, follow: { id in
                                  mutate { $0.followMark(id) }
                              }, render: { panel = .render($0) })
                    .disabled(busy != nil)
            } else {
                planPreview
                Button("在照片上补一个圈", systemImage: "pencil.and.outline") { markRequest = .init() }
                    .buttonStyle(NestSecondaryButton()).disabled(busy != nil).accessibilityIdentifier("guide-manual")
                firstAction
            }
            if session.isBuildingManually && !session.quickAddGroups.isEmpty {
                manualGroupChoices
                    .id("manual-choices")
                    .onChange(of: session.stages.count) { previous, count in
                        // Adding a placement diagram above the grid should not push the next choice out of reach.
                        if count > previous {
                            proxy.scrollTo("manual-choices", anchor: UnitPoint(x: 0.5, y: 0.9))
                        }
                    }
            }
            if !session.hasPhotoGuide { planSteps }
            if !session.hasPhotoGuide {
                planSettings
            }
            if session.hasPhotoGuide {
                DisclosureGroup("整理详情") {
                    VStack(alignment: .leading, spacing: 8) {
                        planSettings
                        sourceLine
                    }.padding(.top, 6)
                }.font(.subheadline).tint(NestStyle.muted)
            } else { sourceLine }
        }
    }

    @ViewBuilder private func areaLabel(symbol: String) -> some View {
        if ready && session.phase == .preview && session.completed == 0 && session.target?.furnitureID == nil {
            Menu {
                ForEach(OrganizingKind.allCases) { kind in
                    Button {
                        if mutate({ $0.confirmKind(kind) }) {
                            serviceHint = nil
                            showOriginal = false
                        }
                    } label: {
                        if session.kind == kind && session.sceneHint == nil { Label(kind.rawValue, systemImage: "checkmark") }
                        else { Text(kind.rawValue) }
                    }.accessibilityIdentifier("organizing-kind-\(kind.rawValue)")
                }
                Divider()
                ForEach(OrganizingSession.additionalPhotoScenes, id: \.self) { scene in
                    Button {
                        if mutate({ $0.confirmPhotoScene(scene) }) {
                            serviceHint = nil
                            showOriginal = false
                        }
                    } label: {
                        if session.sceneHint == scene { Label(scene, systemImage: "checkmark") }
                        else { Text(scene) }
                    }.accessibilityIdentifier("organizing-scene-" + scene)
                }
            } label: {
                HStack(spacing: 5) {
                    Label(session.kind == .corner ? session.sceneHint ?? "选择整理区域" : session.kind.rawValue, systemImage: symbol)
                    Image(systemName: "chevron.up.chevron.down").font(.caption)
                }.font(.subheadline.weight(.semibold)).foregroundStyle(NestStyle.moss)
                    .frame(minHeight: 44).contentShape(.rect)
            }.disabled(busy != nil).accessibilityIdentifier("organizing-kind")
        } else {
            Label(session.kind == .corner ? session.sceneHint ?? "我的空间" : session.kind.rawValue, systemImage: symbol)
                .font(.caption.weight(.semibold)).foregroundStyle(NestStyle.moss)
        }
    }

    private var chooseReference: some View {
        Button("选参考图", systemImage: "photo.on.rectangle") { panel = .reference }
            .buttonStyle(NestSecondaryButton()).accessibilityIdentifier("organizing-choose-reference")
    }

    private var planHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            if session.reference == nil {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        areaLabel(symbol: "square.grid.2x2").fixedSize()
                        Spacer(minLength: 0)
                        chooseReference.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        areaLabel(symbol: "square.grid.2x2")
                        chooseReference
                    }
                }
            } else {
                areaLabel(symbol: "square.grid.2x2")
            }
            if let reference = session.reference {
                Button { panel = .reference } label: {
                    HStack(spacing: 11) {
                        if let data = reference.image, let thumbnail = LibraryImageData.thumbnail(data, maxPixel: 192) {
                            Image(uiImage: thumbnail).resizable().scaledToFill().frame(width: 48, height: 48)
                                .clipShape(.rect(cornerRadius: 10)).accessibilityHidden(true)
                        } else { Image(systemName: "bookmark.fill").font(.title3).foregroundStyle(NestStyle.moss) }
                        VStack(alignment: .leading, spacing: 5) {
                            Text(reference.title).font(.subheadline.weight(.semibold))
                            if let adaptation = session.adaptation {
                                Text(adaptation).font(.caption).foregroundStyle(.secondary)
                                    .accessibilityIdentifier("organizing-adaptation")
                            }
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }.foregroundStyle(NestStyle.ink).frame(maxWidth: .infinity, alignment: .leading).organizingCard()
                        .contentShape(.rect)
                }.buttonStyle(.plain).accessibilityIdentifier("organizing-current-reference")
            }
        }
    }

    @ViewBuilder private var planStatus: some View {
        if let busy { progressRow(busy) }
        if let serviceHint { note(serviceHint, symbol: "info.circle") }
        if referenceImageForService != nil, OrganizingPlanService.configured != nil, !session.usedImageReference {
            Button("用两张图生成方案", systemImage: "sparkles") { serviceConsent = true }
                .buttonStyle(NestSecondaryButton()).disabled(busy != nil)
                .accessibilityIdentifier("organizing-plan-with-reference")
        }
        if session.isBuildingManually, referenceImageForService == nil, OrganizingPlanService.configured != nil {
            Button("用在线识别生成方案", systemImage: "sparkles") { serviceConsent = true }
                .buttonStyle(NestSecondaryButton()).disabled(busy != nil)
                .accessibilityIdentifier("organizing-retry-online")
        }
    }

    @ViewBuilder private var planPreview: some View {
        if session.stages.isEmpty {
            original(stages: [], maxHeight: 196)
        } else if let stage = session.pending {
            if !stage.needsReview && session.stages.contains(where: { !$0.needsReview && $0.position != .stay }) {
                if showOriginal { sourcePhoto(stage) }
                else {
                    OrganizingDiagram(stages: session.stages, focus: stage.id, kind: session.kind,
                                      title: stage.position == .stay ? "整桌摆法" : "建议摆法",
                                      contextPhoto: session.isBuildingManually ? photo.imageData : nil)
                }
                OrganizingPhotoSwitcher(first: "摆放示意", second: photoOption(for: stage),
                                        secondSelected: $showOriginal, identifier: "organizing-preview-switch")
            } else { sourcePhoto(stage) }
        } else {
            original(stages: session.stages)
        }
    }

    @ViewBuilder private var planSteps: some View {
        ForEach(session.stages.prefix(6)) { stage in
            Button { panel = .edit(stage.id) } label: {
                HStack(alignment: .top, spacing: 12) {
                    stageGlyph(stage)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(stage.needsReview ? "可能是\(stage.title)" : stage.title).font(.subheadline.weight(.semibold))
                        Text(stage.needsReview ? "先确认这一组，再决定摆法" : (stage.position == .stay ? stage.stationaryLabel : stage.position.rawValue))
                            .font(.caption).foregroundStyle(NestStyle.muted)
                    }
                    Spacer()
                    Image(systemName: "ellipsis").font(.subheadline).foregroundStyle(.secondary)
                }.foregroundStyle(NestStyle.ink).frame(maxWidth: .infinity, alignment: .leading).organizingCard()
            }.buttonStyle(.plain).accessibilityIdentifier("organizing-stage-\(stage.group.rawValue)")
        }
        if !session.stages.isEmpty {
            Button("看摆放效果", systemImage: "photo.on.rectangle.angled") { panel = .render(.original) }
                .buttonStyle(NestSecondaryButton()).accessibilityIdentifier("organizing-render")
                .disabled(busy != nil)
        }
        if session.stages.count > 6 {
            DisclosureGroup("其余 \(session.stages.count - 6) 组") {
                ForEach(session.stages.dropFirst(6)) { stage in
                    Button { panel = .edit(stage.id) } label: {
                        Label(stage.title, systemImage: stage.group.symbol).frame(minHeight: 44)
                    }.accessibilityIdentifier("organizing-stage-\(stage.group.rawValue)")
                }
            }.font(.subheadline)
        }
        if session.stages.isEmpty {
            Button("补拍或选另一张", systemImage: "camera") { panel = .photo(.supplement) }
                .buttonStyle(NestSecondaryButton()).accessibilityIdentifier("organizing-empty-supplement")
        }
    }

    private var planSettings: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !session.hasPhotoGuide {
                Button {
                    matchingFurniture = true
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: target?.furnitureID == nil ? "plus.circle.fill" : "checkmark.circle.fill")
                            .foregroundStyle(NestStyle.moss)
                        Text(target?.furnitureID == nil ? (session.furnitureSuggestion.map { "把" + $0.title + "存入空间" } ?? "放进我的空间") : (target?.title ?? "我的空间"))
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption)
                    }.frame(minHeight: 44).contentShape(.rect)
                }.buttonStyle(.plain).disabled(busy != nil).accessibilityIdentifier("organizing-match-furniture")
            }
            Button {
                conditionsReview = true
            } label: {
                HStack {
                    Label(session.conditions?.summary ?? "现状与整理要求", systemImage: "slider.horizontal.3")
                        .multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption)
                }.font(.subheadline).padding(14).nestPaperSurface()
            }.buttonStyle(NestSpringButton()).disabled(busy != nil).accessibilityIdentifier("organizing-conditions")
            if session.kind != .drawer {
                Button { panel = .storage } label: {
                    Label("核对家具和层格", systemImage: "square.grid.3x3")
                        .frame(minHeight: 44).contentShape(.rect)
                }.accessibilityIdentifier("organizing-structure")
            }
            if let size = session.surface { measurementRow(size) }
            if let slot = session.shelfSlot {
                Label("已核对 · " + slot.summary, systemImage: "square.grid.3x3").font(.subheadline)
            }
            targetLine
        }
    }

    private func photoOption(for stage: OrganizingStage) -> LocalizedStringKey {
        if session.supplement != nil, stage.observations.contains(where: { $0.photo == .supplement && $0.box != nil }) {
            return "补拍标记"
        }
        return stage.observations.contains { $0.photo == .original && $0.box != nil } ? "原照标记" : "整理前照片"
    }

    @ViewBuilder private func sourcePhoto(_ stage: OrganizingStage) -> some View {
        let marks = stage.observations.filter { $0.photo == .supplement }.compactMap(\.box)
        if !marks.isEmpty, let supplement = session.supplement {
            OrganizingMarkedPhoto(data: supplement, label: "补拍 · " + stage.title, marks: marks, maxHeight: 248)
        } else {
            original(stages: [stage], maxHeight: 248)
        }
    }

    @ViewBuilder private var firstAction: some View {
        if let stage = session.pending {
            let step = session.serviceStep(for: stage)
            VStack(alignment: .leading, spacing: 8) {
                let heading = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                    : AnyLayout(HStackLayout(spacing: 8))
                heading {
                    HStack(spacing: 8) {
                        stageGlyph(stage)
                        Text(stage.title).font(.headline)
                    }
                    if !typeSize.isAccessibilitySize && !stage.needsReview && stage.position != .stay {
                        Image(systemName: "arrow.right").accessibilityHidden(true)
                    }
                    Text(stage.needsReview ? "待确认" : stage.position == .stay ? stage.stationaryLabel : stage.position.shortName)
                        .foregroundStyle(NestStyle.moss).font(.headline)
                }
                if stage.needsReview {
                    Button("确认这组物品", systemImage: "questionmark.circle") { panel = .edit(stage.id) }
                        .buttonStyle(NestSecondaryButton())
                } else {
                    if stage.position == .shelf, let slot = session.shelfSlot {
                        Label(slot.summary, systemImage: "square.grid.3x3")
                    }
                    Text(step?.action ?? stage.instruction(in: session.kind)).font(.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                    DisclosureGroup("检查摆法") {
                        Text(step?.check ?? stage.check)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }.font(.subheadline).tint(NestStyle.moss)
                }
            }.foregroundStyle(NestStyle.ink).frame(maxWidth: .infinity, alignment: .leading).organizingCard()
                .accessibilityElement(children: .contain).accessibilityIdentifier("organizing-first-action")
        }
    }

    private var manualGroupChoices: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(session.stages.isEmpty ? "点选照片里要整理的物品" : "已选 \(session.stages.count) 组，还可以继续添加")
                .font(.subheadline.weight(.semibold))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 220 : 130))], alignment: .leading, spacing: 8) {
                ForEach(session.quickAddGroups) { group in
                    Button {
                        mutate { $0.add(group: group) }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: group.symbol).foregroundStyle(NestStyle.violet)
                            Text(group.rawValue).font(.subheadline.weight(.medium))
                        }.padding(.horizontal, 10)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .background(NestStyle.wash, in: RoundedRectangle(cornerRadius: 14))
                            .contentShape(.rect)
                    }.buttonStyle(NestSpringButton())
                        .accessibilityIdentifier("organizing-manual-\(group.rawValue)")
                }
            }
        }.foregroundStyle(NestStyle.ink).organizingCard().disabled(busy != nil)
    }

    @ViewBuilder private var work: some View {
        if let stage = session.pending {
            VStack(alignment: .leading, spacing: 10) {
                if let busy { progressRow(busy) }
                if let serviceHint { note(serviceHint, symbol: "info.circle") }
                let hasExtra = session.supplement != nil && stage.observations.contains {
                    $0.photo == .supplement && $0.box != nil
                }
                OrganizingFollowStep(image: hasExtra ? session.supplement ?? photo.imageData : photo.imageData,
                                     stage: stage, session: session,
                                     edit: { editStage(stage) },
                                     overview: { mutate { $0.phase = .preview } })
                    .id(stage.id)
                    .disabled(busy != nil)
                HStack {
                    Button("暂停", systemImage: "pause.circle") {
                        if mutate({ $0.pause(note: $0.resumeNote ?? "") }) {
                            OrganizingLiveActivity.hide(photo.id)
                            activityVisible = false
                        }
                    }.accessibilityIdentifier("pause-journey")
                    Spacer(minLength: 0)
                    if session.completed > 0 {
                        Button("核对已完成的部分", systemImage: "checklist") {
                            finishing = CompletionDraft(session: session.completion())
                        }.accessibilityIdentifier("review-partial")
                    }
                }.font(.subheadline.weight(.medium)).foregroundStyle(NestStyle.muted).frame(minHeight: 44)
                if let note = session.resumeNote { Label(note, systemImage: "pencil").foregroundStyle(NestStyle.muted) }
                if let note = session.conditions?.summary { Label(note, systemImage: "pin").foregroundStyle(NestStyle.muted) }
            }
        } else { review }
    }

    private var review: some View {
        VStack(alignment: .leading, spacing: 16) {
            if session.isFinished {
                Label("已完成 \(session.completed) \(session.unitName)", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.medium)).foregroundStyle(NestStyle.moss)
                    .accessibilityIdentifier("organizing-result-count")
                Text(session.after == nil ? "这一处整理好了" : "对比整理前后")
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                if let after = session.after {
                    NestPhotoComparison(before: photo.imageData, after: after)
                    Button("更换完成照", systemImage: "camera") { panel = .photo(.after) }
                        .font(.subheadline.weight(.medium)).frame(minHeight: 44)
                        .accessibilityIdentifier("organizing-after-photo")
                } else {
                    finishedPicture
                    Button("拍摄或选择完成照", systemImage: "camera.fill") { panel = .photo(.after) }
                        .buttonStyle(OrganizingActionButton())
                        .accessibilityIdentifier("organizing-after-photo")
                }
            } else {
                Text("剩下的下次继续").font(NestStyle.title).accessibilityAddTraits(.isHeader)
                Text("已完成 \(session.completed) \(session.unitName)，还有 \(session.deferred) \(session.unitName)待整理。")
                    .font(.subheadline).foregroundStyle(NestStyle.muted)
                if session.completed > 0 { finishedPicture }
                else {
                    OrganizingMarkedPhoto(data: photo.imageData, label: "整理前", maxHeight: 280)
                }
            }
            if let id = session.savedCollectionID, collections.contains(where: { $0.id == id }) {
                Label("已收藏，下次可以直接用这套摆法。", systemImage: "bookmark.fill")
                    .font(.subheadline).foregroundStyle(NestStyle.moss)
                    .accessibilityIdentifier("organizing-saved-confirmation")
            }
            DisclosureGroup("核对整理步骤") {
                ForEach(session.stages) { stage in
                    HStack(spacing: 10) {
                        Image(systemName: stage.status == .done ? "checkmark.circle.fill" : "clock")
                            .foregroundStyle(stage.status == .done ? NestStyle.moss : NestStyle.muted)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(stage.title).font(.subheadline.weight(.semibold))
                            Text(stage.status == .done ? (stage.photograph == nil ? (stage.position == .stay ? "已核对" : stage.position.rawValue) : stage.placementLine) : "尚未完成")
                                .font(.caption).foregroundStyle(NestStyle.muted)
                        }
                        Spacer()
                        if stage.status == .done {
                            Button("重做") { mutate { $0.setStatus(.pending, for: stage.id); $0.phase = .working } }
                                .disabled(session.savedCollectionID != nil)
                        } else {
                            Button("继续") { mutate { $0.setStatus(.pending, for: stage.id) } }
                        }
                    }.frame(minHeight: 48)
                }
            }.font(.subheadline.weight(.medium)).tint(NestStyle.cinnamon)
                .padding(.horizontal, 15).padding(.vertical, 14).nestPaperSurface()
            if homes.contains(where: { $0.rewardedTaskIDs.contains(photo.id) }), session.isFinished {
                Button { growth = true } label: {
                    HStack(spacing: 10) {
                        Image("ProfileTidy").resizable().scaledToFit().frame(width: 36, height: 36).accessibilityHidden(true)
                        Text("本次整理 +10 积分")
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.caption)
                    }.frame(minHeight: 44).font(.subheadline.weight(.medium))
                }.buttonStyle(.plain).foregroundStyle(NestStyle.muted).accessibilityIdentifier("result-growth")
            }
        }.foregroundStyle(NestStyle.ink)
    }

    private var finishedPicture: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !OrganizingPicturePlan(session, completedOnly: true).items.isEmpty {
                Text("整理后 · 摆放示意").font(.subheadline.weight(.semibold))
                OrganizingPlacementPicture(session: session, original: photo.imageData, completedOnly: true)
            } else {
                OrganizingMarkedPhoto(data: photo.imageData, label: "整理前的照片", maxHeight: 280)
                Text("从原来的角度再拍一张，就能对比变化。")
                    .font(.subheadline).foregroundStyle(NestStyle.muted)
            }
        }.padding(14).nestPaperSurface()
    }

    @ViewBuilder private var actionBar: some View {
        VStack(spacing: 0) {
            if session.phase == .preview {
                Button(session.stages.isEmpty ? "自己添加一组" : (session.hasPhotoGuide && (session.completed > 0 || session.focusedStageID != nil) ? "继续整理" : "开始整理"),
                       systemImage: session.stages.isEmpty ? "plus" : "arrow.right") {
                    if session.stages.isEmpty { panel = .edit(nil) }
                    else {
                        showOriginal = false
                        mutate { $0.phase = $0.pending == nil ? .review : .working }
                    }
                }.buttonStyle(OrganizingActionButton()).disabled(busy != nil).accessibilityIdentifier("organizing-begin")
            } else if session.phase == .working, let stage = session.pending {
                let controls = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))
                controls {
                    Button("比较", systemImage: "rectangle.split.2x1") { panel = .render(stage.photograph?.photo ?? .original) }
                        .buttonStyle(NestSecondaryButton())
                        .accessibilityIdentifier("organizing-step-compare")
                    Button("稍后做") {
                        if session.completed > 0 && session.stages.filter({ $0.status == .pending }).count == 1 {
                            finishing = CompletionDraft(session: session.completion())
                        } else { mutate { $0.setStatus(.later, for: stage.id) } }
                    }
                        .buttonStyle(NestSecondaryButton()).accessibilityIdentifier("organizing-defer")
                    Button(stage.needsReview ? (stage.photograph == nil ? "确认这组" : "核对物品") : (stage.photograph == nil ? "这组放好了" : (stage.wantsPlacement ? "已自行摆好" : "完成这一步")),
                           systemImage: stage.needsReview ? "eye" : "checkmark") {
                        if stage.needsReview { editStage(stage) }
                        else if session.stages.filter({ $0.status == .pending }).count == 1 {
                            finishing = CompletionDraft(session: session.completion(finishing: stage.id))
                        } else if mutate({ $0.setStatus(.done, for: stage.id) }) { feedback += 1 }
                    }.buttonStyle(OrganizingActionButton(confirms: true))
                        .accessibilityIdentifier(stage.needsReview ? "organizing-confirm-group" : "organizing-complete-group")
                }
            } else if session.isFinished {
                let alreadySaved = collections.contains { $0.id == session.savedCollectionID }
                if !alreadySaved && session.after == nil {
                    Button("收藏我的摆法", systemImage: "bookmark") { panel = .save }
                        .buttonStyle(NestSecondaryButton()).accessibilityIdentifier("organizing-save-layout")
                } else {
                    Button(alreadySaved ? "完成" : "收藏我的摆法", systemImage: alreadySaved ? "checkmark" : "bookmark") {
                        if alreadySaved { dismiss() } else { panel = .save }
                    }.buttonStyle(OrganizingActionButton()).accessibilityIdentifier(alreadySaved ? "organizing-done" : "organizing-save-layout")
                }
            } else if !session.stages.isEmpty {
                Button(session.hasPhotoGuide ? "继续余下的步骤" : "继续稍后做的组", systemImage: "arrow.counterclockwise") {
                    mutate { $0.resumeDeferred() }
                }.buttonStyle(NestTactileButton()).accessibilityIdentifier("organizing-resume-deferred")
            } else {
                Button("添加一组", systemImage: "plus") { panel = .edit(nil) }
                    .buttonStyle(NestTactileButton()).accessibilityIdentifier("organizing-begin")
            }
        }.padding(.horizontal, 20).padding(.vertical, 8)
            .background { NestStyle.canvas.ignoresSafeArea(edges: .bottom) }
    }

    private var settingsMenu: some View {
        Menu {
            if session.phase != .preview && !session.isFinished {
                Button("看看整个方案", systemImage: "square.grid.2x2") { mutate { $0.phase = .preview } }
            }
            if !isDemo, OrganizingPlanService.configured != nil {
                Toggle("向团队分享分组数、进度和参考图使用情况", isOn: $shareUsage)
                    .accessibilityIdentifier("organizing-share-usage")
            }
            Button("关联到我的空间", systemImage: "house") { panel = .target }
            if session.isFinished {
                Button("按这次摆法恢复", systemImage: "clock.arrow.circlepath") { dailyReset = true }
                    .accessibilityIdentifier("daily-reset")
                Button("记录一件物品", systemImage: "shippingbox") { showInventory = true }
                    .accessibilityIdentifier("organizing-optional-item")
            }
            if !session.isFinished {
                if session.phase == .working {
                    Button("记录实际归位", systemImage: "shippingbox") { showInventory = true }
                        .accessibilityIdentifier("step-item")
                }
                if !session.stages.isEmpty {
                    Button("说说怎么改", systemImage: "text.bubble") { editingRequest = true }
                        .disabled(busy != nil).accessibilityIdentifier("organizing-revise")
                }
                if let undo = revisionUndo, undo.previous(ifUnchanged: session) != nil {
                    Button(session.hasPhotoGuide ? "撤销上次调整" : "撤销上次摆法调整", systemImage: "arrow.uturn.backward") {
                        guard busy == nil, let previous = undo.previous(ifUnchanged: session) else { return }
                        if commit(previous) { revisionUndo = nil }
                    }.disabled(busy != nil).accessibilityIdentifier("organizing-undo-revision")
                }
                Button("现状与整理要求", systemImage: "slider.horizontal.3") { conditionsReview = true }
                Button("位置能不能用", systemImage: "cabinet") { panel = .storage }
                    .accessibilityIdentifier("organizing-menu-storage")
                if session.kind != .drawer {
                    Button(session.surface == nil ? "实景测量家具" : "重新实景测量", systemImage: "viewfinder") {
                        panel = .scan
                    }.accessibilityIdentifier("organizing-scan-room")
                }
                Button("参考摆法", systemImage: "bookmark") { panel = .reference }
                Button("添加一组", systemImage: "plus") { panel = .edit(nil) }
                Button("补一个圈", systemImage: "pencil.and.outline") { markRequest = .init() }
                Button("存入空间", systemImage: "cube") { matchingFurniture = true }
                Button("补拍", systemImage: "camera") { panel = .photo(.supplement) }
                    .accessibilityIdentifier("organizing-supplement")
                if canShowLiveActivity && (session.phase != .working || !activityVisible) { liveActivityButton }
                if OrganizingPlanService.configured != nil {
                    Button("用在线识别再看一次", systemImage: "sparkles") { serviceConsent = true }.disabled(busy != nil)
                }
            }
        } label: { Image(systemName: "ellipsis.circle").accessibilityLabel("整理选项") }
            .accessibilityIdentifier("organizing-options")
    }

    private var canShowLiveActivity: Bool {
        activityRoute != nil && OrganizingLiveActivity.enabled && !session.stages.isEmpty && !session.isFinished
    }

    private var liveActivityButton: some View {
        Button(activityVisible ? "关闭实时进度" : "在锁屏和灵动岛显示整理进度",
               systemImage: activityVisible ? "livephoto" : "livephoto.slash") {
            toggleLiveActivity()
        }.accessibilityIdentifier("organizing-live-activity")
    }

    private var sourceLine: some View {
        let detail: (String, String) = switch session.source {
        case .device: ("本机识别 · 结果可修改", "iphone")
        case .localService, .service: (session.serviceDescription ?? "已识别原照", "sparkles")
        case .manual: ("分组由你确认", "hand.tap")
        case .unavailable: ("自动识别没有得到清楚的分组", "eye.slash")
        }
        return Label(detail.0, systemImage: detail.1).font(.caption).foregroundStyle(.secondary)
            .accessibilityIdentifier("organizing-source")
    }

    private var targetLine: some View {
        Button { panel = .target } label: {
            Label(target?.title ?? (session.target == nil ? "关联到我的空间（可选）" : "原空间已变更，更新关联"),
                  systemImage: "house")
                .font(.footnote).frame(minHeight: 38, alignment: .leading)
        }.buttonStyle(.plain).foregroundStyle(.secondary).accessibilityIdentifier("organizing-select-target")
    }

    private func measurementRow(_ current: OrganizingSurfaceMeasurement) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Label("本次尺寸  \(current.formatted)", systemImage: "ruler").font(.subheadline.weight(.semibold))
            if let h = current.height { Text("外部高度约 \(Int((h * 100).rounded())) 厘米").font(.caption) }
            if let room = current.room { Text(room.summary).font(.caption) }
            if let previous = session.reference?.personalLayout?.surface, previous.category == current.category {
                Text("原摆法所在的家具  \(previous.formatted)").font(.caption)
                if current.isSmaller(than: previous) {
                    Text("这件家具更窄或更浅。先确认原摆法需要的空位，再照着摆。").font(.caption)
                }
            }
        }
        .foregroundStyle(NestStyle.ink).organizingCard()
        .accessibilityIdentifier("organizing-scanned-measurements")
    }

    private func original(stages: [OrganizingStage], maxHeight: CGFloat = 280) -> some View {
        let marks = stages.flatMap(\.observations).filter { $0.photo == .original }.compactMap(\.box)
        let caption = marks.isEmpty ? "整理前的照片"
            : session.source == .device ? "橙圈为大致范围，请核对实物" : (stages.count == 1 ? "橙圈内 · " + (stages.first?.title ?? "本组物品") : "整理前 · 原照标记")
        return OrganizingMarkedPhoto(data: photo.imageData, label: caption,
                                     marks: marks, maxHeight: maxHeight)
            .accessibilityIdentifier("organizing-original-photo")
    }

    private func header(_ title: String, subtitle: String?, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            areaLabel(symbol: symbol)
            Text(title).font(.system(.title, design: .rounded, weight: .bold))
                .foregroundStyle(NestStyle.ink).accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle).font(.subheadline).foregroundStyle(NestStyle.muted).fixedSize(horizontal: false, vertical: true)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func note(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol).font(.footnote).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading).organizingCard()
    }

    private func stageGlyph(_ stage: OrganizingStage) -> some View {
        Image(systemName: stage.group.symbol).font(.subheadline.weight(.medium)).foregroundStyle(NestStyle.moss)
            .frame(width: 34, height: 34).background(NestStyle.moss.opacity(0.13), in: .rect(cornerRadius: 10))
            .accessibilityHidden(true)
    }

    @ViewBuilder private func panelView(_ route: OrganizingPanel) -> some View {
        switch route {
        case .render(let angle):
            RoomPreviewSheet(image: photo.imageData, session: session, angle: angle)
        case .target: targetPanel
        case .storage: storagePanel
        case .scan:
            OrganizingRoomScanView(kind: session.kind) { measurement in
                mutate { $0.setSurface(measurement) }
            }
        case .reference:
            OrganizingReferencePicker(records: collections, current: session.reference) {
                panel = nil
                updateReference($0)
            }
        case .photo(let role):
            OrganizingPhotoPanel(role: role, before: photo.imageData) { data in
                panel = nil
                if role == .after { _ = mutate { $0.after = data } }
                else { supplement(data) }
            }
        case .edit(let id):
            let stage = session.stages.first { $0.id == id }
            OrganizingEditPanel(stage: stage, session: session, onStorage: {
                panel = .storage
            }, onSave: { group, name, position in
                mutate { draft in
                    if let stage {
                        draft.replaceGroup(for: stage.id, with: group, title: name)
                    } else { draft.add(group: group, title: name) }
                    if let changed = draft.stages.first(where: { $0.group == group && $0.photograph == nil }) {
                        if let position { draft.setPosition(position, for: changed.id) }
                        else if stage?.manualPosition == true { draft.useSuggestedPosition(for: changed.id) }
                    }
                }
                panel = nil
            }, onRemove: {
                if let stage { mutate { $0.remove(stage.id) } }
                panel = nil
            })
        case .save:
            OrganizingSavePanel(defaultTitle: (target?.title.split(separator: "·").last.map(String.init)?
                .trimmingCharacters(in: .whitespaces) ?? session.kind.rawValue) + "的摆法") { title in
                if saveArrangement(title) { panel = nil }
            }
        }
    }

    private var targetPanel: some View {
        NavigationStack {
            Form {
                Section {
                    Button("只整理这张照片") {
                        mutate { $0.assignTarget(nil) }
                        panel = nil
                    }.accessibilityIdentifier("organizing-no-target")
                    ForEach(OrganizingTarget.choices(in: homes)) { option in
                        Button {
                            mutate { $0.assignTarget(option) }
                            panel = nil
                        } label: {
                            HStack {
                                Text(option.title)
                                Spacer()
                                if target?.id == option.id { Image(systemName: "checkmark") }
                            }
                        }.accessibilityIdentifier("organizing-target-\(option.kind.rawValue)")
                    }
                } header: { Text("关联到空间") } footer: {
                    Text(homes.isEmpty ? "还没有建立空间。你可以先整理，之后从「空间」建好房间再回来关联。"
                         : "关联后可以从同一房间继续整理。照片和已完成的摆法保持原样。")
                }
                if !session.isFinished && session.completed == 0 && target?.furnitureID == nil {
                    Section("照片里的收纳面") {
                        ForEach(OrganizingKind.allCases) { kind in
                            Button {
                                mutate { $0.confirmKind(kind) }
                                panel = nil
                            } label: {
                                HStack {
                                    Text(kind.rawValue)
                                    Spacer()
                                    if session.kind == kind { Image(systemName: "checkmark") }
                                }
                            }
                        }
                    }
                }
            }.nestFormBackdrop().navigationTitle("这是哪里？").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("关闭") { panel = nil } } }
        }
    }

    private var storagePanel: some View {
        NavigationStack {
            Form {
                if session.storageOptions.contains(.shelf) {
                    if let size = session.surface { measurementRow(size) }
                    ShelfSlotSection(initial: session.shelfSlot) { slot in
                        mutate { $0.confirmSlot(slot) }
                    }
                }
                Section {
                    ForEach(session.storageOptions) { position in
                        Toggle("有空的\(position.shortName)", isOn: Binding(get: { session.confirmed.contains(position) },
                            set: { available in mutate { $0.setAvailable(position, available) } }))
                            .disabled(position == .tray && session.conditions?.avoidBox == true)
                            .accessibilityIdentifier("organizing-storage-\(position.shortName)")
                    }
                } header: { Text("确认能用的收纳位置") } footer: {
                    Text("只有你看到还有空位的抽屉、盒子或层位，才会放进方案。已经摆好的分组不动。")
                }
                Section {
                    if session.kind == .desk {
                        ForEach([("启用左侧留白", [OrganizingPosition.leftBack, .leftFront]),
                                 ("启用右侧留白", [OrganizingPosition.rightBack, .rightFront])], id: \.0) { label, side in
                            Toggle(label, isOn: Binding(get: {
                                side.allSatisfy { session.blocked?.contains($0) == true }
                            }, set: { reserved in
                                mutate { $0.setReserved(side, reserved) }
                            })).disabled(side.contains(where: { session.reservedByConditions?.contains($0) == true }))
                        }
                    }
                    ForEach(OrganizingPosition.visible) { position in
                        Toggle("\(position.rawValue)还有空间", isOn: Binding(get: { session.blocked?.contains(position) != true },
                            set: { available in mutate { $0.setAvailable(position, available) } }))
                            .disabled(session.reservedByConditions?.contains(position) == true)
                    }
                } footer: { Text("关掉某处后，未摆放的组会换位置。已经摆好的组保留原位。") }
                if session.kind != .drawer {
                    Section {
                        Button("实景测量家具", systemImage: "viewfinder") { panel = .scan }
                        if session.surface != nil {
                            Button("移除本次测量", role: .destructive) { mutate { $0.setSurface(nil) } }
                        }
                    } footer: {
                        Text("RoomPlan 可以估测家具外部尺寸。抽屉余量与实际可用位置由你确认。")
                    }
                }
            }.nestFormBackdrop().navigationTitle("检查摆放位置").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { panel = nil } } }
        }
    }

    @MainActor private func restore() async {
        guard !ready else { return }
        var fresh = OrganizingSession(target: initialTarget, kind: initialTarget?.kind ?? .corner,
                                     kindConfirmed: initialTarget?.furnitureID != nil)
        if let savedData = photo.sortingData {
            guard let saved = OrganizingSession.read(savedData) else { unsupported = true; ready = true; return }
            fresh = saved
            if fresh.analyzed {
                session = saved
                ready = true
                if let reference, session.reference?.collectionID != reference.id {
                    updateReference(.init(collection: reference))
                }
                return
            }
        }
        if fresh.reference == nil, let reference { fresh.reference = .init(collection: reference) }
        if let reference = fresh.reference { fresh.reference = await interpreted(reference) }
        guard !Task.isCancelled else { return }
        do {
            let scan = try await RoomLens.shared.organizingScan(photo.imageData)
            try Task.checkCancellation()
            fresh.apply(scan, photo: .original)
        } catch is CancellationError { return }
        catch { fresh.analyzed = true; fresh.source = .unavailable }
        guard !Task.isCancelled else { return }
        ready = true
        commit(fresh)
    }

    @MainActor private func interpreted(_ value: OrganizingReference) async -> OrganizingReference {
        guard !value.explicitlyChosen, value.preference == nil, let data = value.image else { return value }
        var result = value
        result.preference = try? await RoomLens.shared.organizingPreference(data)
        return result
    }

    private func updateReference(_ value: OrganizingReference?) {
        operation?.cancel()
        busy = nil
        serviceHint = nil
        guard let value else {
            mutate { $0.setReference(nil) }
            return
        }
        if value.explicitlyChosen || value.preference != nil || value.image == nil {
            mutate { $0.setReference(value) }
            return
        }
        busy = "正在看参考图…"
        operation = Task {
            let result = await interpreted(value)
            guard !Task.isCancelled else { return }
            mutate { $0.setReference(result) }
            busy = nil
        }
    }

    private func supplement(_ data: Data) {
        operation?.cancel()
        busy = "正在看补拍照片…"
        operation = Task {
            do {
                let scan = try await RoomLens.shared.organizingScan(data, photo: .supplement)
                guard !Task.isCancelled else { return }
                let before = session
                var draft = before
                if draft.replaceSupplement(data, with: scan) {
                    if commit(draft) {
                        revisionUndo = PlanRevisionUndo(before: before, applied: session)
                        serviceHint = before.supplement == nil
                            ? "已加入补拍中看清的物品。"
                            : "已更新补拍。原有进度和已确认的名称保留，旧角度的圈选已移除，可在菜单里撤销。"
                    }
                } else {
                    message = "这次没有看清新的物品，原来的照片和进度都保留了。"
                }
            } catch is CancellationError { return }
            catch { message = "暂时读不清补拍照片。原来的方案和进度还在。" }
            busy = nil
        }
    }

    private func progressRow(_ title: String) -> some View {
        HStack {
            ProgressView(title).font(.footnote)
            Spacer()
            Button("停止等待") {
                operation?.cancel()
                operation = nil
                busy = nil
                serviceHint = session.stages.isEmpty ? "可以对照照片手动添加分组。" : "已保留当前方案和进度。"
            }.frame(minHeight: 44).accessibilityIdentifier("organizing-stop-waiting")
        }
    }

    private func runService() {
        guard let service = OrganizingPlanService.configured else { return }
        operation?.cancel()
        let context = OrganizingPlanService.Context(session)
        let reference = session.reference
        let referenceImage = referenceImageForService
        busy = referenceImage == nil ? "正在查看这张照片…" : "正在对照两张图…"
        serviceHint = nil
        operation = Task {
            do {
                let result = try await service.plan(photo.imageData, reference: referenceImage, context: context)
                guard !Task.isCancelled else { return }
                guard session.reference == reference, session.kind.rawValue == context.kind, !session.isFinished else {
                    busy = nil
                    return
                }
                if mutate({ $0.applyService(result.scan, advice: result.advice) }) {
                    if referenceImage != nil && !session.usedImageReference {
                        serviceHint = "先按原照整理。可以重试，或换一张摆法更清楚的参考图。"
                    } else if result.cloudFellBack {
                        serviceHint = "云端暂时不可用，已使用本地识别服务。"
                    }
                    if session.usedImageReference { showOriginal = false }
                }
            } catch {
                guard !Task.isCancelled else { return }
                serviceHint = "在线服务暂时不可用。本机方案和进度都还在。"
                message = serviceHint
            }
            busy = nil
        }
    }

    private func toggleLiveActivity() {
        if activityVisible {
            OrganizingLiveActivity.hide(photo.id)
            activityVisible = false
        } else {
            do {
                try OrganizingLiveActivity.show(photo.id, session: session)
                activityVisible = OrganizingLiveActivity.isShowing(photo.id)
            } catch {
                message = "系统暂时没能显示整理的实时进度。你可以从首页接着整理。"
            }
        }
    }

    @discardableResult private func mutate(_ change: (inout OrganizingSession) -> Void) -> Bool {
        var draft = session
        change(&draft)
        guard draft != session else { return true }
        return commit(draft)
    }

    @discardableResult private func commit(_ draft: OrganizingSession) -> Bool {
        var next = draft
        next.updatedAt = Date()
        do {
            if let after = next.after, after != session.after,
               let saved = collections.first(where: { $0.id == next.savedCollectionID }),
               saved.imageData == (session.after ?? photo.imageData) {
                saved.imageData = after
                if saved.note == "我实际整理过的摆法。封面是整理前照片。" { saved.note = "我实际整理过的摆法" }
                saved.updatedAt = next.updatedAt
            }
            photo.sortingData = try JSONEncoder().encode(next)
            if !session.isFinished && next.isFinished {
                GrowthBalance.reward(photo.id, for: next, in: homes)
            }
            try context.save()
            if !isDemo { OrganizingMetrics.sync(OrganizingMetric(before: session, after: next)) }
            session = next
            if activityRoute != nil { OrganizingLiveActivity.refresh(photo.id, session: next) }
            return true
        } catch {
            context.rollback()
            if !session.analyzed { session = next }
            message = "这次更改未能保存。请留在这个页面再试一次。"
            return false
        }
    }

    private func saveArrangement(_ title: String) -> Bool {
        guard session.isFinished else { return false }
        if collections.contains(where: { $0.id == session.savedCollectionID }) { return true }
        do {
            var next = session
            let record = InspirationRecord(title: title, sourceURL: "",
                note: session.after == nil ? "我实际整理过的摆法。封面是整理前照片。" : "我实际整理过的摆法",
                imageData: session.after ?? photo.imageData)
            record.arrangementData = try JSONEncoder().encode(session.reusableLayout)
            record.tagsText = "我的摆法,\(session.kind.rawValue)"
            record.updatedAt = Date()
            next.savedCollectionID = record.id
            next.updatedAt = Date()
            let encoded = try JSONEncoder().encode(next)
            context.insert(record)
            photo.sortingData = encoded
            try context.save()
            session = next
            feedback += 1
            return true
        } catch {
            context.rollback()
            message = "摆法还没存到收藏，请再试一次。"
            return false
        }
    }
}

private enum OrganizingPanel: Identifiable {
    case render(OrganizingPhoto), target, storage, scan, reference, photo(OrganizingPhotoPanel.Role), edit(UUID?), save
    var id: String {
        switch self {
        case .render(let angle): "render-" + angle.rawValue
        case .target: "target"
        case .storage: "storage"
        case .scan: "scan"
        case .reference: "reference"
        case .photo(let role): role.rawValue
        case .edit(let id): id?.uuidString ?? "new"
        case .save: "save"
        }
    }
}

struct OrganizingPhotoPanel: View {
    enum Role: String { case supplement, after }
    let role: Role
    let before: Data
    let action: (Data) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if role == .after {
                        OrganizingMarkedPhoto(data: before, label: "整理前", maxHeight: 254, showCaption: false)
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("organizing-angle-reference")
                    }
                    Text(role == .after ? "照着整理前的角度再拍一张，方便对比变化。"
                         : "拍清想补充的物品。已经摆好的位置会保留。")
                        .font(.subheadline).foregroundStyle(NestStyle.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    OrganizingPhotoControls(subject: role == .after ? "完成照" : "补拍",
                        role: role == .after ? .after : .supplement, action: action)
                }.padding(20)
            }.background { NestStyle.canvas.ignoresSafeArea() }
                .navigationTitle(role == .after ? "完成照" : "补拍这一处").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
        }
    }
}

private struct OrganizingSavePanel: View {
    let defaultTitle: String
    let save: (String) -> Void
    @State private var title = ""
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("给摆法起名字", text: $title).accessibilityIdentifier("organizing-layout-title")
                } footer: {
                    Text("分组和位置会存入「收藏」。有完成照时用它作封面，否则会标明封面是整理前的照片。")
                }
            }.nestFormBackdrop().navigationTitle("收藏我的摆法").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("收藏") {
                            let cleaned = title.trimmingCharacters(in: .whitespacesAndNewlines)
                            save(String((cleaned.isEmpty ? defaultTitle : cleaned).prefix(120)))
                        }.accessibilityIdentifier("organizing-save-confirm")
                    }
                }.task { if title.isEmpty { title = defaultTitle } }
        }
    }
}

private struct OrganizingEditPanel: View {
    let stage: OrganizingStage?
    let session: OrganizingSession
    let onStorage: () -> Void
    let onSave: (OrganizingGroup, String, OrganizingPosition?) -> Void
    let onRemove: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var group: OrganizingGroup
    @State private var name: String
    @State private var position: OrganizingPosition?

    init(stage: OrganizingStage?, session: OrganizingSession, onStorage: @escaping () -> Void,
         onSave: @escaping (OrganizingGroup, String, OrganizingPosition?) -> Void, onRemove: @escaping () -> Void) {
        self.stage = stage
        self.session = session
        self.onStorage = onStorage
        self.onSave = onSave
        self.onRemove = onRemove
        _group = State(initialValue: stage?.group ?? .other)
        _name = State(initialValue: stage?.alias ?? "")
        _position = State(initialValue: stage?.manualPosition == true ? stage?.position : nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                if stage?.needsReview == true {
                    Text("先按实际看到的用途选择。看错了可以改；这组不用整理也可以移除。")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Section("这组是什么") {
                    Picker("分类", selection: $group) {
                        ForEach(OrganizingGroup.allCases) { value in
                            Text(value.rawValue).tag(value).disabled(value != stage?.group
                                && session.stages.contains { $0.group == value && $0.status == .done })
                        }
                    }.accessibilityIdentifier("organizing-group-picker")
                    TextField("自定义组名（可选）", text: $name).accessibilityIdentifier("organizing-group-name")
                }
                if let candidate = stage {
                    Section {
                        Picker("位置", selection: $position) {
                            Text("由方案建议").tag(OrganizingPosition?.none)
                            ForEach(session.possiblePositions.filter { session.canAssign($0, to: candidate) }) { value in
                                Text(value.rawValue).tag(Optional(value))
                            }
                        }.accessibilityIdentifier("organizing-position-picker")
                        Button("检查哪些位置能用", systemImage: "cabinet", action: onStorage)
                            .accessibilityIdentifier("organizing-open-storage")
                    } header: { Text("实际摆放") } footer: {
                        Text(candidate.needsReview || group != candidate.group
                             ? "确认分类后会重新安排位置。" : candidate.position == .stay ? candidate.stationaryLabel : "当前建议放在\(candidate.position.shortName)")
                    }
                    Button("从方案移除这组", role: .destructive, action: onRemove)
                        .accessibilityIdentifier("organizing-remove-stage")
                }
            }.nestFormBackdrop().navigationTitle(stage == nil ? "添加一组" : "调整这一组").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(stage == nil ? "添加" : "确认") { onSave(group, String(name.prefix(40)), position) }
                            .accessibilityIdentifier("organizing-edit-confirm")
                    }
                }
                .onChange(of: group) { _, _ in position = nil }
        }
    }
}

private struct OrganizingReferencePicker: View {
    let records: [InspirationRecord]
    let current: OrganizingReference?
    let apply: (OrganizingReference?) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @State private var selected: OrganizingReference?
    @State private var album: PhotosPickerItem?
    @State private var showCollections = true
    @State private var imageError = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    if let reference = selected {
                        if let data = reference.image { OrganizingMarkedPhoto(data: data, label: "这次参考的图片", maxHeight: 240) }
                        Text(reference.title).font(.headline)
                        if let record = records.first(where: { $0.id == reference.collectionID }), record.images.count > 1 {
                            ScrollView(.horizontal) {
                                HStack {
                                    ForEach(Array(record.images.enumerated()), id: \.offset) { index, data in
                                        Button {
                                            selected = .init(collection: record, imageIndex: index)
                                        } label: {
                                            if let image = UIImage(data: data) {
                                                Image(uiImage: image).resizable().scaledToFill().frame(width: 54, height: 54)
                                                    .clipShape(.rect(cornerRadius: 8))
                                                    .overlay { if reference.imageIndex == index { RoundedRectangle(cornerRadius: 8).strokeBorder(NestStyle.accent, lineWidth: 3) } }
                                            }
                                        }.accessibilityLabel("参考图 \(index + 1)")
                                    }
                                }
                            }
                        }
                        preferenceOptions(reference)
                        Button("用这份参考", systemImage: "checkmark") { apply(selected) }
                            .buttonStyle(NestTactileButton()).accessibilityIdentifier("organizing-reference-apply")
                    }
                    if selected == nil && current == nil {
                        Button("这次不参考") { dismiss() }
                            .font(.subheadline.weight(.medium)).foregroundStyle(NestStyle.honey)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .accessibilityIdentifier("organizing-skip-reference")
                    } else {
                        Button("换一条收藏", systemImage: "bookmark") { showCollections.toggle() }
                            .buttonStyle(NestSecondaryButton())
                    }
                    if showCollections {
                        if records.isEmpty {
                            VStack(spacing: 10) {
                                ModelIllustration(name: "Model-workspace").frame(height: 185)
                                Text("还没有收藏的摆法").font(.headline)
                                Text("可以从相册选图，也可以跳过这一步。")
                                    .multilineTextAlignment(.center).font(.subheadline).foregroundStyle(NestStyle.muted)
                            }.frame(maxWidth: .infinity).padding(.bottom, 6)
                        }
                        ForEach(records) { record in
                            Button {
                                selected = .init(collection: record)
                                showCollections = false
                            } label: {
                                HStack {
                                    LibraryThumbnail(data: record.imageData, symbol: record.savedArrangement == nil ? "bookmark" : "checkmark.seal")
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(record.title).font(.headline).lineLimit(2)
                                        Text(record.savedArrangement == nil ? "收藏灵感" : "我的摆法")
                                            .font(.caption).foregroundStyle(NestStyle.muted)
                                    }
                                    Spacer()
                                    Image(systemName: "plus").font(.headline).foregroundStyle(NestStyle.honey)
                                        .frame(width: 34, height: 34).background(NestStyle.wash, in: .circle)
                                        .accessibilityHidden(true)
                                }.foregroundStyle(NestStyle.ink).organizingCard()
                            }.buttonStyle(NestSpringButton()).accessibilityIdentifier("organizing-reference-record")
                        }
                    }
                    #if DEBUG && targetEnvironment(simulator)
                    if ProcessInfo.processInfo.arguments.contains("--ui-testing"),
                       ProcessInfo.processInfo.arguments.contains("--organizing-photo-fixtures"),
                       let raw = ProcessInfo.processInfo.environment["ORGANIZING_TEST_REUSE"],
                       let image = Data(base64Encoded: raw) {
                        Button("使用测试参考图") {
                            selected = .init(image: image)
                            showCollections = false
                        }.accessibilityIdentifier("organizing-test-reference")
                    }
                    #endif
                    PhotosPicker(selection: $album, matching: .images) {
                        Label("从相册选参考图", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity)
                    }.buttonStyle(NestSecondaryButton()).accessibilityIdentifier("organizing-reference-album")
                    if current != nil {
                        Button("移除这次参考", role: .destructive) { apply(nil) }
                            .buttonStyle(.bordered).accessibilityIdentifier("organizing-reference-remove")
                    }
                }.padding(20).foregroundStyle(NestStyle.ink)
            }.background { NestWarmBackdrop() }
                .navigationTitle("参考摆法").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
                .task { if selected == nil { selected = current; showCollections = current == nil } }
                .task(id: album) {
                    guard let item = album else { return }
                    if let raw = try? await item.loadTransferable(type: Data.self), let data = LibraryImageData.downsample(raw) {
                        selected = .init(image: data)
                        showCollections = false
                    } else if !Task.isCancelled { imageError = true }
                    album = nil
                }
                .alert("参考图暂时读不到", isPresented: $imageError) { Button("知道了", role: .cancel) {} }
        }
    }

    private func preferenceOptions(_ reference: OrganizingReference) -> some View {
        let twoAcross = !type.isAccessibilitySize && type < .xxxLarge
        return VStack(alignment: .leading, spacing: 9) {
            Text("想借鉴哪一点？").font(.subheadline.bold())
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: twoAcross ? 2 : 1), spacing: 10) {
                ForEach(OrganizingPreference.allCases) { option in
                    let chosen = reference.explicitlyChosen && reference.preference == option
                    Button {
                        var updated = reference
                        updated.preference = chosen ? reference.personalLayout?.preference : option
                        updated.explicitlyChosen = !chosen
                        selected = updated
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(chosen ? NestStyle.moss : NestStyle.muted)
                            Text(option.rawValue).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                        }.padding(.horizontal, 10).padding(.vertical, 6)
                            .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                            .background(chosen ? NestStyle.leaf : NestStyle.paper, in: .rect(cornerRadius: 17))
                            .overlay { RoundedRectangle(cornerRadius: 17).strokeBorder(chosen ? NestStyle.moss : NestStyle.border) }
                    }.buttonStyle(NestSpringButton())
                        .accessibilityLabel(option.rawValue)
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                        .accessibilityIdentifier("organizing-preference-" + option.rawValue)
                }
            }
            Button {
                var updated = reference
                updated.preference = reference.personalLayout?.preference
                updated.explicitlyChosen = false
                selected = updated
            } label: {
                Label("按参考自动判断", systemImage: reference.explicitlyChosen ? "circle" : "checkmark.circle.fill")
                    .font(.subheadline.weight(.medium)).foregroundStyle(NestStyle.moss)
                    .frame(minHeight: 44)
            }.buttonStyle(NestSpringButton()).accessibilityAddTraits(reference.explicitlyChosen ? [] : .isSelected)
                .accessibilityIdentifier("organizing-reference-preference")
        }
    }
}

struct OrganizingMarkedPhoto: View {
    let data: Data
    let label: String
    var marks: [CGRect] = []
    var maxHeight: CGFloat = 290
    var showCaption = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 {
                let ratio = image.size.width / image.size.height
                Image(uiImage: image).resizable().aspectRatio(ratio, contentMode: .fit)
                    .overlay {
                        GeometryReader { size in
                            ForEach(Array(marks.enumerated()), id: \.offset) { index, box in
                                Ellipse()
                                    .stroke(.white, lineWidth: 5)
                                    .overlay { Ellipse().stroke(PhotoInk.orange, lineWidth: 2.5) }
                                    .frame(width: max(16, size.size.width * box.width), height: max(16, size.size.height * box.height))
                                    .position(x: size.size.width * box.midX, y: size.size.height * box.midY)
                                    .accessibilityHidden(true)
                            }
                        }
                    }.frame(maxHeight: maxHeight).clipShape(.rect(cornerRadius: 23))
                    .frame(maxWidth: .infinity).background(NestStyle.paper, in: .rect(cornerRadius: 23))
                    .accessibilityLabel(Text(label))
            } else {
                Label("照片暂时无法显示", systemImage: "photo.badge.exclamationmark")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 120)
                    .background(NestStyle.paper, in: .rect(cornerRadius: 16))
            }
            if showCaption { Text(label).font(.caption).foregroundStyle(.secondary) }
        }
    }
}

private struct OrganizingPhotoSwitcher: View {
    let first: LocalizedStringKey
    let second: LocalizedStringKey
    @Binding var secondSelected: Bool
    let identifier: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 6))
        layout {
            option(first, selectsSecond: false, suffix: "first")
            option(second, selectsSecond: true, suffix: "second")
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    private func option(_ title: LocalizedStringKey, selectsSecond: Bool, suffix: String) -> some View {
        Button { secondSelected = selectsSecond } label: {
            Text(title).frame(maxWidth: .infinity)
        }
        .buttonStyle(NestFilterPill(selected: secondSelected == selectsSecond))
        .accessibilityIdentifier("\(identifier)-\(suffix)")
    }
}

extension LibraryImageData {
    /// Crop the preview pixels so the full photo cannot overlap nearby controls or VoiceOver frames.
    static func organizingStrip(_ data: Data) -> CGImage? {
        guard let image = thumbnail(data, maxPixel: 720)?.cgImage else { return nil }
        let height = min(image.height, image.width / 4)
        guard height > 0 else { return nil }
        let width = height * 4
        return image.cropping(to: CGRect(x: (image.width - width) / 2,
                                         y: (image.height - height) / 2,
                                         width: width, height: height))
    }
}

private struct OrganizingDiagram: View {
    let stages: [OrganizingStage]
    let focus: UUID?
    let kind: OrganizingKind
    var title = "建议摆法"
    var compact = false
    var contextPhoto: Data?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let columns = [GridItem(.flexible(), spacing: 5), GridItem(.flexible(), spacing: 5)]
    private var showsGrid: Bool {
        !dynamicTypeSize.isAccessibilitySize && stages.contains { !$0.needsReview && OrganizingPosition.visible.contains($0.position) }
    }

    private func destination(for stage: OrganizingStage) -> String {
        if stage.needsReview { return "待确认" }
        return stage.position == .stay ? stage.stationaryLabel : stage.position.shortName
    }

    private func gridStage(at position: OrganizingPosition) -> OrganizingStage? {
        let atPosition = stages.filter { $0.position == position && !$0.needsReview }
        return atPosition.first { $0.id == focus } ?? atPosition.first
    }

    private func spokenLayout(_ visible: [OrganizingStage]) -> String {
        let placements = visible.map { "\($0.title)，\(destination(for: $0))" }
        return ([title] + placements).joined(separator: "。")
    }

    private func placement(_ stage: OrganizingStage) -> some View {
        Label(stage.title + " · " + destination(for: stage),
              systemImage: stage.needsReview ? "questionmark.circle" : stage.group.symbol)
            .font(.subheadline).foregroundStyle(stage.id == focus ? NestStyle.ink : .secondary)
    }

    var body: some View {
        let inGrid = showsGrid ? Set(OrganizingPosition.visible.compactMap { gridStage(at: $0)?.id }) : []
        let elsewhere = stages.filter { !inGrid.contains($0.id) }
        // Keep the current action visible when a photo yields a long list of groups.
        let foldOthers = focus != nil && elsewhere.count > 2
        let visible = stages.filter { !foldOthers || $0.id == focus || inGrid.contains($0.id) }
        let additional = elsewhere.filter { $0.id != focus }
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                if !compact {
                    HStack {
                        Label(title, systemImage: "square.split.2x2").font(.headline).foregroundStyle(NestStyle.ink)
                        Spacer()
                        if showsGrid {
                            Text("共 \(stages.count) 组 · 俯视示意").font(.caption2).foregroundStyle(NestStyle.muted)
                        }
                    }
                }
                if showsGrid {
                    if let contextPhoto, let strip = LibraryImageData.organizingStrip(contextPhoto) {
                        Image(decorative: strip, scale: 1)
                            .resizable()
                            .aspectRatio(4, contentMode: .fit)
                            .overlay(alignment: .topLeading) {
                                Text("整理前").font(.caption2.weight(.semibold))
                                    .foregroundStyle(.white).padding(.horizontal, 9).padding(.vertical, 4)
                                    .background(.black.opacity(0.72), in: .capsule).padding(8)
                            }
                            .clipShape(.rect(cornerRadius: 14))
                            .allowsHitTesting(false)
                    }
                    LazyVGrid(columns: columns, spacing: 5) {
                        ForEach(OrganizingPosition.visible) { position in
                            let stage = gridStage(at: position)
                            diagramPosition(position, stage: stage)
                        }
                    }.padding(7)
                        .background {
                            RoundedRectangle(cornerRadius: 14).fill(
                                NestStyle.wood
                            )
                        }
                        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(NestStyle.woodEdge, lineWidth: 1) }
                }
                ForEach(elsewhere.filter { !foldOthers || $0.id == focus }) { stage in
                    placement(stage)
                }
                if showsGrid && !compact && [.desk, .drawer, .corner].contains(kind) {
                    Text("站在你平常使用的一侧看，左右对照摆。").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(spokenLayout(visible)))
            .accessibilityIdentifier("organizing-diagram")
            if foldOthers {
                DisclosureGroup {
                    ForEach(additional) { stage in
                        placement(stage).frame(maxWidth: .infinity, alignment: .leading)
                    }
                } label: {
                    Text("其他 \(additional.count) 组的摆法")
                        .font(.subheadline.weight(.medium)).frame(minHeight: 44)
                }
                .tint(NestStyle.moss)
                .accessibilityIdentifier("organizing-additional-placements")
            }
        }.padding(compact ? 0 : 14)
            .background(compact ? Color.clear : NestStyle.paper, in: .rect(cornerRadius: 20))
    }

    private func diagramPosition(_ position: OrganizingPosition, stage: OrganizingStage?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(position.rawValue).font(.caption2).foregroundStyle(NestStyle.muted)
            if let stage {
                if compact {
                    Label(stage.title, systemImage: stage.group.symbol)
                        .font(.caption.weight(.semibold)).foregroundStyle(NestStyle.ink)
                        .lineLimit(2)
                } else {
                    VStack(spacing: 0) {
                        groupIllustration(stage.group)
                            .frame(width: 48, height: 32)
                            .accessibilityHidden(true)
                        Text(stage.title).font(.caption.weight(.semibold)).foregroundStyle(NestStyle.ink)
                            .multilineTextAlignment(.center).lineLimit(2)
                    }.frame(maxWidth: .infinity)
                }
            } else if compact {
                Text("空位").font(.caption2).foregroundStyle(NestStyle.muted)
            } else {
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, minHeight: compact ? 41 : 70, alignment: .topLeading)
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background {
            let focused = stage.map { $0.id == focus } ?? false
            RoundedRectangle(cornerRadius: 9)
                .fill(focused ? NestStyle.accent.opacity(0.31) : NestStyle.paper.opacity(stage == nil ? 0.42 : 0.73))
        }
        .accessibilityLabel(position.rawValue + "，" + (stage?.title ?? "无建议分组"))
    }

    @ViewBuilder private func groupIllustration(_ group: OrganizingGroup) -> some View {
        switch group {
        case .study: Image("ArrangementBooks").resizable().scaledToFit()
        case .care: Image("ArrangementCare").resizable().scaledToFit()
        case .daily: Image("ArrangementEssentials").resizable().scaledToFit()
        default:
            Image(systemName: group.symbol)
                .font(.title3.weight(.semibold)).foregroundStyle(NestStyle.moss)
        }
    }
}

private extension View {
    func organizingCard() -> some View {
        padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .nestPaperSurface(cornerRadius: 19)
    }
}

private extension OrganizingStage {
    var stationaryLabel: String {
        switch group {
        case .drinks: "先检查电线"
        case .sorting: "先确认去留"
        case .plants: "检查采光"
        case .bin: "留出动线"
        default: "保留原位"
        }
    }
}


private struct ShelfSlotSection: View {
    let initial: VerifiedShelf?
    let confirm: (VerifiedShelf) -> Void
    @State private var levels = 1
    @State private var columns = 1
    @State private var level = 1
    @State private var column = 1

    private var slot: VerifiedShelf? {
        VerifiedShelf(levels: levels, columns: columns, level: level, column: column)
    }

    var body: some View {
        Section {
            Stepper("一共 \(levels) 层", value: $levels, in: 1...20)
                .onChange(of: levels) { _, n in level = min(level, n) }
            Stepper("从上数第 \(level) 层", value: $level, in: 1...levels)
            Stepper("这一层共 \(columns) 格", value: $columns, in: 1...20)
                .onChange(of: columns) { _, n in column = min(column, n) }
            Stepper("从左数第 \(column) 格", value: $column, in: 1...columns)
            Button(initial != nil && slot == initial ? "已确认这格可用" : "已试放，确认这格可用") {
                if let slot { confirm(slot) }
            }.disabled(slot == nil || initial == slot).accessibilityIdentifier("organizing-confirm-slot")
            if let initial { Text(initial.summary).font(.footnote) }
        } header: { Text("手动核对层架 · 可选") }
          footer: { Text("按正面所见填写。只有确认后才记入摆法。RoomPlan 不测格内余量，取消下方的空层位会清除记录。") }
          .onAppear {
              if let initial {
                  levels = initial.levels
                  columns = initial.columns
                  level = initial.level
                  column = initial.column
              }
          }
    }
}

private struct RoomPreviewSheet: View {
    let image: Data
    let session: OrganizingSession
    @State private var angle: OrganizingPhoto
    @Environment(\.dismiss) private var dismiss
    @State private var base = ""
    @State private var model = ""
    @State private var key = ""
    @State private var preview: Data?
    @State private var failed = false
    @State private var request: Task<Void, Never>?

    init(image: Data, session: OrganizingSession, angle: OrganizingPhoto) {
        self.image = image
        self.session = session
        let hasExtra = session.supplement != nil && !session.marks(in: .supplement).isEmpty
        _angle = State(initialValue: hasExtra && (angle == .supplement || session.marks(in: .original).isEmpty)
                       ? .supplement : .original)
    }

    private var prompt: String {
        let moves = session.stages.filter { $0.photograph?.photo != .supplement }.map { stage -> String in
            if let box = stage.photograph?.box {
                let source = "图中横向第" + Int(box.midX * 100).formatted() + "%、纵向第" + Int(box.midY * 100).formatted() + "%处的"
                let move: String
                if stage.needsReview || stage.wantsPlacement { move = "保留原位" }
                else if let point = stage.destination {
                    move = "移到横向第" + Int(point.x * 100).formatted() + "%、纵向第" + Int(point.y * 100).formatted() + "%处"
                } else { move = stage.placementLine }
                return source + stage.title + move
            }
            return stage.title + " → " + (stage.needsReview ? "保留原位" : stage.position.rawValue)
        }.joined(separator: "，")
        var area = ""
        if let free = session.clearArea {
            area = "不要把物品放在横向第\(Int(free.minX * 100))%至\(Int(free.maxX * 100))%、纵向第\(Int(free.minY * 100))%至\(Int(free.maxY * 100))%的预留区域。"
        }
        return "在原照片上做写实整理预览。保持视角、家具结构和光线，不增删物品。坐标从左上角起算。只按下列要求移动，其余保持原位。"
            + moves + "。" + area + (session.surface?.formatted ?? "") + " " + (session.shelfSlot?.summary ?? "")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let preview {
                        NestPhotoComparison(before: image, after: preview, preview: true)
                        Text("这是生成预览。你的完成照会单独保存。")
                            .font(.footnote).foregroundStyle(NestStyle.muted)
                    } else {
                        if session.hasPhotoGuide {
                            if session.supplement != nil, !session.marks(in: .supplement).isEmpty {
                                Picker("照片角度", selection: $angle) {
                                    Text("原照").tag(OrganizingPhoto.original)
                                    Text("补拍").tag(OrganizingPhoto.supplement)
                                }.pickerStyle(.segmented).disabled(request != nil)
                                    .accessibilityIdentifier("organizing-effect-angle")
                            }
                            PhotoGuideCanvas(data: angle == .supplement ? session.supplement ?? image : image,
                                             marks: session.marks(in: angle), mode: .layout,
                                             clearArea: angle == .original ? session.clearArea : nil, maximumHeight: 290)
                                .accessibilityElement(children: .contain)
                                .accessibilityIdentifier(angle == .original ? "organizing-effect-original" : "organizing-effect-supplement")
                        } else {
                            OrganizingMarkedPhoto(data: image, label: "整理前", maxHeight: 230)
                        }
                        VStack(alignment: .leading, spacing: 10) {
                            Text("整理后 · 摆放示意").font(.headline)
                            OrganizingPlacementPicture(session: session, original: image, completedOnly: false)
                        }.padding(14).nestPaperSurface()
                    }
                    DisclosureGroup("看每件物品的去处") {
                        ForEach(Array(session.stages.enumerated()), id: \.element.id) { index, stage in
                            HStack {
                                Text("\(index + 1)  " + stage.title)
                                Spacer()
                                Text(stage.photograph == nil ? OrganizingIllustratedPlacement(stage).caption : stage.placementLine)
                                    .foregroundStyle(NestStyle.muted)
                            }.font(.subheadline).frame(minHeight: 44)
                        }
                    }.padding(15).nestPaperSurface()
                    if angle == .original {
                        renderSettings
                    }
                }.foregroundStyle(NestStyle.ink).padding(20)
            }
            .background(NestStyle.canvas)
            .navigationTitle("预览整理效果").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
            .onDisappear { request?.cancel() }
        }
    }

    private var renderSettings: some View {
        OrganizingDisclosure(title: "生成写实效果图（可选）", identifier: "organizing-render-settings") {
            VStack(alignment: .leading, spacing: 14) {
                Text("仅在点击发送时，才会向下方服务发送整理前的照片和摆放说明。可能产生费用。")
                    .font(.footnote).foregroundStyle(NestStyle.muted)
                DisclosureGroup("查看生成说明") { Text(prompt).font(.footnote) }
                TextField("HTTPS 服务地址，含 /v1", text: $base).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("图片编辑模型", text: $model).textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField("API Key", text: $key)
                if request != nil {
                    ProgressView("正在生成效果图")
                    Button("停止生成") { request?.cancel(); request = nil }
                } else {
                    Button("发送照片并生成效果图") { generate() }
                        .buttonStyle(OrganizingActionButton())
                        .disabled(!base.hasPrefix("https://") || key.isEmpty || model.isEmpty)
                        .accessibilityIdentifier("organizing-render-send")
                }
                if failed { Text("没有收到可用的效果图。原方案仍然保留。").foregroundStyle(NestStyle.berry) }
            }
            .font(.subheadline).textFieldStyle(.roundedBorder).padding(.top, 12)
        }.font(.subheadline.weight(.medium))
    }

    private func generate() {
        let service = DeskService(base: base, key: key, model: model)
        failed = false
        request = Task {
            defer { if !Task.isCancelled { request = nil } }
            do {
                guard let data = UIImage(data: image)?.jpegData(compressionQuality: 0.86) else { throw URLError(.cannotDecodeContentData) }
                let (_, output) = try await service.request(image: data, prompt: prompt, render: true)
                try Task.checkCancellation()
                preview = output
            } catch { if !Task.isCancelled { failed = true } }
        }
    }
}

/// Both photographs stay fixed in the same viewport. Only the clipping edge moves.
struct NestPhotoComparison: View {
    let before: Data
    let after: Data
    var preview = false
    @State private var split: CGFloat = 0.5
    @State private var original: UIImage?
    @State private var result: UIImage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let original, let result {
                surface(original, result)
            } else if let picture = result ?? original {
                Image(uiImage: picture).resizable().scaledToFit().frame(maxHeight: 320)
                    .clipShape(.rect(cornerRadius: 22))
                    .accessibilityLabel(original == nil ? "整理后" : "整理前")
            } else {
                ContentUnavailableView("暂时无法显示照片", systemImage: "photo")
            }
        }
        .onChange(of: before, initial: true) { _, value in original = LibraryImageData.thumbnail(value, maxPixel: 1600); split = 0.5 }
        .onChange(of: after, initial: true) { _, value in result = LibraryImageData.thumbnail(value, maxPixel: 1600); split = 0.5 }
    }

    private func surface(_ first: UIImage, _ second: UIImage) -> some View {
        let ratio = max(0.72, min(1.9, first.size.width / max(1, first.size.height)))
        let id = preview ? "render-compare" : "organizing-compare"
        return VStack(spacing: 8) {
            Color.clear.aspectRatio(ratio, contentMode: .fit)
                .overlay {
                    GeometryReader { box in
                        let size = box.size
                        let edge = size.width * split
                        ZStack(alignment: .topLeading) {
                            if isSingle {
                                Image(uiImage: split == 1 ? first : second).resizable().scaledToFit()
                                    .frame(width: size.width, height: size.height)
                            } else {
                                image(second, size: size)
                                image(first, size: size)
                                    .mask(alignment: .leading) { Rectangle().frame(width: edge) }
                                Rectangle().fill(.white).frame(width: 2, height: size.height)
                                    .shadow(radius: 3).position(x: edge, y: size.height / 2)
                                Image(systemName: "arrow.left.and.right").font(.subheadline.bold())
                                    .foregroundStyle(.black.opacity(0.8))
                                    .frame(width: 42, height: 42).background(.white, in: Circle())
                                    .shadow(color: .black.opacity(0.2), radius: 5, y: 2)
                                    .position(x: min(size.width - 21, max(21, edge)), y: size.height / 2)
                                HStack {
                                    badge(preview ? "原照" : "整理前", isResult: false).opacity(split > 0.24 ? 1 : 0)
                                    Spacer()
                                    badge(preview ? "生成预览" : "整理后", isResult: true).opacity(split < 0.76 ? 1 : 0)
                                }.padding(12)
                            }
                        }.contentShape(Rectangle())
                            .simultaneousGesture(DragGesture(minimumDistance: 8).onChanged { value in
                                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                                split = max(0, min(1, value.location.x / max(1, size.width)))
                            })
                    }
                }
                .clipShape(.rect(cornerRadius: 22))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(preview ? "原照与生成预览对比" : "整理前后对比")
                .accessibilityIdentifier(id)
                .accessibilityValue("左图 \(Int((split * 100).rounded()))%")
                .accessibilityAdjustableAction { direction in
                    split = min(1, max(0, split + (direction == .increment ? 0.1 : -0.1)))
                }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    firstButton(id).fixedSize()
                    Spacer(minLength: 0)
                    centerButton(id).fixedSize()
                    Spacer(minLength: 0)
                    lastButton(id).fixedSize()
                }
                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        firstButton(id)
                        Spacer(minLength: 0)
                        lastButton(id)
                    }
                    centerButton(id)
                }
            }.font(.subheadline.weight(.medium))
            if isSingle {
                Text(split == 1 ? "整理前的照片" : preview ? "生成预览" : "你的完成照")
                    .font(.caption).foregroundStyle(NestStyle.muted)
            }
        }
    }

    private var isSingle: Bool { split == 0 || split == 1 }

    private func firstButton(_ id: String) -> some View {
        Button { move(to: 1) } label: {
            Text(preview ? "原照" : "整理前").frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityAddTraits(split == 1 ? .isSelected : [])
        .accessibilityIdentifier(id + "-first")
    }

    private func lastButton(_ id: String) -> some View {
        Button { move(to: 0) } label: {
            Text(preview ? "生成预览" : "整理后").frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityAddTraits(split == 0 ? .isSelected : [])
        .accessibilityIdentifier(id + "-second")
    }

    private func centerButton(_ id: String) -> some View {
        Button { move(to: 0.5) } label: {
            Text(isSingle ? "恢复对比" : "左右拖动对比").frame(minHeight: 44)
        }.foregroundStyle(NestStyle.muted)
            .accessibilityHint("重置分界线到中间")
            .accessibilityIdentifier(id + "-reset")
    }

    private func image(_ value: UIImage, size: CGSize) -> some View {
        Image(uiImage: value).resizable().scaledToFill().frame(width: size.width, height: size.height).clipped()
    }
    private func badge(_ label: String, isResult: Bool) -> some View {
        Text(label).font(.caption.weight(.semibold)).padding(.horizontal, 11).padding(.vertical, 6)
            .foregroundStyle(.white)
            .background(isResult ? Color(red: 0.72, green: 0.32, blue: 0.09)
                        : Color(red: 0.36, green: 0.25, blue: 0.19), in: Capsule())
    }
    private func move(to fraction: CGFloat) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) { split = fraction }
    }
}
