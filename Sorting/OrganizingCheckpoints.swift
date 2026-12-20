import SwiftUI
import SwiftData

struct OrganizingConditions: Codable, Equatable {
    var goal = ""
    var note = ""
    var leaveLeft = false
    var leaveRight = false
    var avoidBox = false

    var isEmpty: Bool { goal.isEmpty && note.isEmpty && !leaveLeft && !leaveRight && !avoidBox }
    var summary: String {
        [goal, leaveLeft ? "左边留空" : "", leaveRight ? "右边留空" : "", avoidBox ? "不用收纳盒" : "", note]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var cleaned: Self {
        var copy = self
        copy.goal = String(goal.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        copy.note = String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
        return copy
    }
}

extension OrganizingSession {
    mutating func setConditions(_ input: OrganizingConditions) {
        let next = input.cleaned
        var manual = blocked ?? []
        manual.subtract(reservedByConditions ?? [])
        var reserved = Set<OrganizingPosition>()
        if next.leaveLeft { reserved.formUnion([.leftBack, .leftFront]) }
        if next.leaveRight { reserved.formUnion([.rightBack, .rightFront]) }
        reservedByConditions = reserved.subtracting(manual)
        blocked = manual.union(reserved)
        if next.avoidBox { confirmed.remove(.tray) }
        conditions = next.isEmpty ? nil : next
        arrange()
    }

    mutating func pause(note: String) {
        guard isActive else { return }
        pausedAt = Date()
        let value = String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
        resumeNote = value.isEmpty ? nil : value
    }

    mutating func resume(note: String) {
        pause(note: note)
        pausedAt = nil
        if pending == nil && deferred > 0 { resumeDeferred() }
    }

    /// A completion preview is a value copy until the user approves it.
    func completion(finishing stageID: UUID? = nil) -> Self {
        var value = self
        if let stageID, let stage = value.pending, stage.id == stageID, !stage.needsReview {
            value.setStatus(.done, for: stage.id)
        }
        for i in value.stages.indices where value.stages[i].status == .pending {
            value.stages[i].status = .later
        }
        value.phase = .review
        value.pausedAt = value.isFinished ? nil : Date()
        return value
    }

    /// A daily reset copies the user's chosen groups, not a claim about current contents.
    /// The new photo is independent. Previously available drawers are rechecked.
    func dailyReset(sourceID: UUID, target current: OrganizingTarget?) -> Self? {
        guard isFinished else { return nil }
        var fresh = OrganizingSession(target: current, kind: kind, kindConfirmed: true, source: .manual, analyzed: true)
        fresh.baselineID = sourceID
        var template = reusableLayout
        template.shelfSlot = nil
        template.surface = nil
        var reference = OrganizingReference(image: after ?? Data())
        reference.image = after
        reference.title = spaceName + " · 上次的摆法"
        reference.personalLayout = template
        reference.explicitlyChosen = true
        reference.preference = template.preference
        fresh.setReference(reference)
        for entry in template.placements {
            fresh.add(group: entry.group, title: entry.alias)
        }
        if let conditions { fresh.setConditions(conditions) }
        fresh.phase = .preview
        return fresh
    }
}

struct ConditionFields: View {
    @Binding var value: OrganizingConditions
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("整理目标", systemImage: "scope").font(.headline)
            TextField("例如，腾出写字的地方", text: $value.goal, axis: .vertical)
                .lineLimit(1...3).padding(15).nestPaperSurface().accessibilityIdentifier("organizing-goal")
            VStack(spacing: 7) {
                Toggle("左边留空", isOn: $value.leaveLeft).accessibilityIdentifier("reserve-left")
                Divider()
                Toggle("右边留空", isOn: $value.leaveRight).accessibilityIdentifier("reserve-right")
                Divider()
                Toggle("不用收纳盒", isOn: $value.avoidBox).accessibilityIdentifier("avoid-box")
            }.tint(NestStyle.moss).padding(16).nestPaperSurface()
            Label("其他要求", systemImage: "pencil").font(.headline)
            TextField("例如，耳机每天都用", text: $value.note, axis: .vertical)
                .lineLimit(2...5).padding(15).nestPaperSurface().accessibilityIdentifier("conditions-note")
            Text("开关会调整未完成的步骤。文字仅作本次提醒。").font(.caption).foregroundStyle(NestStyle.muted)
        }.foregroundStyle(NestStyle.ink)
    }
}

struct ConditionsReview: View {
    let image: Data
    let save: (OrganizingConditions) -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var draft: OrganizingConditions
    init(image: Data, original: OrganizingConditions?, save: @escaping (OrganizingConditions) -> Bool) {
        self.image = image
        self.save = save
        _draft = State(initialValue: original ?? OrganizingConditions())
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 21) {
                    OrganizingMarkedPhoto(data: image, label: "现状照", maxHeight: 198)
                    ConditionFields(value: $draft)
                }.padding(20)
            }.scrollDismissesKeyboard(.interactively).background { NestWarmBackdrop() }
                .navigationTitle("整理前").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
                .safeAreaInset(edge: .bottom) {
                    Button("查看方案") { if save(draft) { dismiss() } }
                        .buttonStyle(NestPrimaryButton()).accessibilityIdentifier("save-conditions")
                        .padding(18).background(NestStyle.wash)
                }
        }
    }
}

struct PausedJourney: View {
    let session: OrganizingSession
    let image: Data
    let decision: (Bool, String) -> Void
    @State private var note: String
    init(session: OrganizingSession, image: Data, decision: @escaping (Bool, String) -> Void) {
        self.session = session
        self.image = image
        self.decision = decision
        _note = State(initialValue: session.resumeNote ?? "")
    }
    var body: some View {
        VStack(spacing: 18) {
            OrganizingMarkedPhoto(data: image, label: "整理前", maxHeight: 218)
            Text("进度已保存").font(NestStyle.title)
            Text("已完成 \(session.completed) / \(session.stages.count) \(session.unitName)").foregroundStyle(NestStyle.muted)
                .accessibilityIdentifier("pause-count")
            if let group = session.pending ?? session.stages.first(where: { $0.status == .later }) {
                Label("下一" + session.unitName + " · " + group.title, systemImage: group.group.symbol).font(.headline)
            }
            TextField("下次继续时，要记得什么？", text: $note, axis: .vertical)
                .lineLimit(2...5).padding(16).nestPaperSurface().accessibilityIdentifier("resume-note")
            Button("继续整理", systemImage: "arrow.right") { decision(true, note) }
                .buttonStyle(OrganizingActionButton()).accessibilityIdentifier("resume-journey")
            Button("保存备注，稍后继续") { decision(false, note) }
                .buttonStyle(NestSecondaryButton()).accessibilityIdentifier("keep-paused")
        }.foregroundStyle(NestStyle.ink)
    }
}

struct CompletionReview: View {
    let proposed: OrganizingSession
    let before: Data
    let confirm: (OrganizingSession) -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var after: Data?
    @State private var addingPhoto = false
    @State private var saving = false
    @State private var failed = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    VStack(spacing: 8) {
                        Image(systemName: proposed.isFinished ? "checkmark.circle.fill" : "clock.fill")
                            .font(.system(size: 40, weight: .medium))
                            .foregroundStyle(NestStyle.moss)
                            .accessibilityHidden(true)
                        Text("完成了 \(proposed.completed) / \(proposed.stages.count) \(proposed.unitName)")
                            .font(NestStyle.title).accessibilityIdentifier("completion-count")
                        if !proposed.isFinished {
                            Text("余下 \(proposed.deferred) \(proposed.unitName)会保留，下次可以接着做。")
                                .font(.subheadline).foregroundStyle(NestStyle.muted)
                        }
                    }
                    if proposed.isFinished {
                        if let image = after ?? proposed.after {
                            NestPhotoComparison(before: before, after: image)
                        } else if !OrganizingPicturePlan(proposed, completedOnly: true).items.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("整理后 · 摆放示意").font(.headline)
                                OrganizingPlacementPicture(session: proposed, original: before, completedOnly: true)
                            }.padding(14).nestPaperSurface()
                        } else {
                            OrganizingMarkedPhoto(data: before, label: "整理前的照片", maxHeight: 218)
                        }
                        Button { addingPhoto = true } label: {
                            HStack(spacing: 10) {
                                Label(after == nil && proposed.after == nil ? "添加完成照（可选）" : "更换完成照",
                                      systemImage: "camera")
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                            }.frame(minHeight: 50).padding(.horizontal, 15).padding(.vertical, 4)
                                .nestPaperSurface().contentShape(.rect)
                        }.buttonStyle(.plain).foregroundStyle(NestStyle.cinnamon)
                            .accessibilityIdentifier("completion-add-photo")
                    }
                    DisclosureGroup("核对步骤") {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(proposed.stages) { stage in
                                HStack(spacing: 10) {
                                    Image(systemName: stage.status == .done ? "checkmark.circle.fill" : "clock")
                                        .foregroundStyle(stage.status == .done ? NestStyle.moss : NestStyle.muted)
                                    Text(stage.title)
                                    Spacer(minLength: 0)
                                    Text(stage.status == .done ? (stage.photograph == nil ? stage.position.shortName : stage.placementLine) : "稍后继续")
                                        .font(.subheadline).foregroundStyle(NestStyle.muted)
                                }.frame(minHeight: 44)
                            }
                        }.padding(.top, 8)
                    }.padding(16).nestPaperSurface()
                        .accessibilityIdentifier("completion-step-list")
                }.foregroundStyle(NestStyle.ink).padding(20)
            }.background { NestWarmBackdrop() }
                .navigationTitle("完成核对").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("返回继续") { dismiss() }.accessibilityIdentifier("back-to-steps") } }
                .safeAreaInset(edge: .bottom) {
                    Button(proposed.isFinished ? "确认全部完成" : "确认部分完成", systemImage: "checkmark") {
                        guard !saving else { return }
                        saving = true
                        var value = proposed
                        if let after { value.after = after }
                        if confirm(value) { dismiss() } else { saving = false; failed = true }
                    }.buttonStyle(OrganizingActionButton(confirms: true)).accessibilityIdentifier("confirm-completion")
                        .disabled(saving || proposed.completed == 0).padding(18).background(NestStyle.wash)
                }
                .alert("没有保存，请重试", isPresented: $failed) { Button("知道了", role: .cancel) {} }
        }
        .sheet(isPresented: $addingPhoto) {
            OrganizingPhotoPanel(role: .after, before: before) { selection in
                after = selection
                addingPhoto = false
            }
        }
        .interactiveDismissDisabled(after != nil)
    }
}
