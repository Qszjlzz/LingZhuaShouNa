import SwiftUI

struct MarkRequest: Identifiable {
    var id = UUID()
    var stage: OrganizingStage?
    var photo: OrganizingPhoto = .original
    var clearing = false
}

/// This editor only mutates its local draft until the user taps Save.
struct PhotoMarkEditor: View {
    let request: MarkRequest
    let data: Data
    let session: OrganizingSession
    let onSave: (OrganizingSession) -> Bool
    @Environment(\.dismiss) private var dismiss
    @FocusState private var typing: Bool
    @State private var name: String
    @State private var group: OrganizingGroup
    @State private var region: CGRect?
    @State private var choice: PhotoMove
    @State private var placing = false
    @State private var warning: String?
    @State private var confirmRemoval = false
    @State private var dragStart: CGRect?

    init(request: MarkRequest, data: Data, session: OrganizingSession, onSave: @escaping (OrganizingSession) -> Bool) {
        self.request = request
        self.session = session
        self.data = data
        self.onSave = onSave
        _region = State(initialValue: request.clearing ? session.clearArea : request.stage?.photograph?.box)
        _name = State(initialValue: request.stage?.title ?? "")
        _group = State(initialValue: request.stage?.group ?? .other)
        _choice = State(initialValue: request.stage?.photoChoice ?? .suggested)
        _placing = State(initialValue: request.stage?.wantsPlacement == true)
    }

    private var title: String {
        if request.clearing { return "留出一块空位" }
        if request.stage?.needsReview == true { return "核对圈里的物品" }
        return request.stage == nil ? "补一个圈" : "调整标记"
    }
    private var canSave: Bool {
        region != nil && (request.clearing || !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) && (!placing || target != nil)
    }
    private var target: CGPoint? {
        if case let .point(point) = choice { return point }
        if choice == .suggested && !placing && !request.clearing && region == request.stage?.photograph?.box { return request.stage?.destination }
        return nil
    }
    private var hint: String {
        if request.clearing { return "拖出要留空的范围，接下来的建议会避开这里。" }
        if placing { return target == nil ? "点照片里放得下的空位，或在下方选择保留原位。" : "绿色虚线圈是去处。点其他空位可以调整。" }
        return "点一下移动橙圈，沿物品的对角线拖动可重新圈选。"
    }
    private var editableMarks: [PhotoMark] {
        guard !request.clearing, let region else { return [] }
        return [.init(id: request.id, number: 1, box: region, name: name, destination: target)]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    if !request.clearing {
                        Picker("修改位置", selection: $placing) {
                            Text("圈出物品").tag(false)
                            Text("指定去处").tag(true)
                        }
                        .pickerStyle(.segmented).disabled(region == nil)
                        .accessibilityIdentifier("guide-editor-tool")
                    }
                    PhotoGuideCanvas(data: data, marks: editableMarks, mode: .editor,
                                    clearArea: request.clearing ? region : (request.photo == .original ? session.clearArea : nil),
                                    maximumHeight: 324, onDraw: draw)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(request.clearing ? "留空区域" : "照片标记")
                        .accessibilityValue(region == nil ? "尚未圈选" : (target == nil ? "已圈选" : "已指定去处"))
                        .accessibilityHint("也可以用下方的微调位置与大小来调整")
                        .accessibilityIdentifier("guide-editor-photo")
                    Label(hint, systemImage: "hand.draw").font(.subheadline).foregroundStyle(NestStyle.muted)
                    if let warning {
                        Label(warning, systemImage: "exclamationmark.circle").font(.subheadline).foregroundStyle(NestStyle.berry)
                            .accessibilityIdentifier("guide-editor-warning")
                    }
                    if !request.clearing { details }
                    fineTuning
                    if request.stage != nil || (request.clearing && session.clearArea != nil) {
                        Button(request.clearing ? "取消留空" : "移除这个圈", role: .destructive) { confirmRemoval = true }
                            .frame(maxWidth: .infinity, minHeight: 44).accessibilityIdentifier("guide-remove")
                    }
                }.padding(.horizontal, 18).padding(.vertical, 10)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(NestStyle.canvas)
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(request.stage?.needsReview == true ? "确认" : "保存") { submit() }
                        .disabled(!canSave).accessibilityIdentifier("organizing-edit-confirm")
                }
            }
            .confirmationDialog(request.clearing ? "取消这块留空区域？" : "从方案中移除这一步？原照会保留。",
                                isPresented: $confirmRemoval, titleVisibility: .visible) {
                Button("确认移除", role: .destructive) {
                    var copy = session
                    if let stage = request.stage { copy.remove(stage.id) }
                    else { copy.clearArea = nil; copy.arrange() }
                    if onSave(copy) { dismiss() }
                    else { warning = "没有保存成功，请再试一次。" }
                }.accessibilityIdentifier("guide-remove-confirm")
            }
        }.tint(NestStyle.actionTint)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 9) {
            TextField("物品名称，例如笔筒", text: $name)
                .focused($typing).submitLabel(.done).onSubmit { typing = false }
                .font(.headline).frame(minHeight: 44).accessibilityIdentifier("organizing-group-name")
            if !quickNames.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(quickNames, id: \.self) { suggestion in
                            Button(suggestion) {
                                typing = false
                                name = suggestion
                                if let revised = OrganizingGroup.forDetection(suggestion) { group = revised }
                                else if suggestion == "笔筒" { group = .storage }
                                else if suggestion == "花瓶" { group = .plants }
                                else if suggestion == "瓶子" { group = .drinks }
                            }
                            .buttonStyle(.bordered).buttonBorderShape(.capsule)
                            .font(.subheadline.weight(.medium)).frame(minHeight: 44)
                            .accessibilityIdentifier("guide-name-" + suggestion)
                        }
                    }
                }.scrollIndicators(.hidden)
            }
            if !placing {
                DisclosureGroup("物品分类") {
                    Picker("分类", selection: $group) {
                        ForEach(OrganizingGroup.allCases) { option in
                            Label(option.rawValue, systemImage: option.symbol).tag(option)
                        }
                    }.pickerStyle(.menu).frame(minHeight: 44).accessibilityIdentifier("guide-editor-category")
                }.font(.subheadline).frame(minHeight: 44)
            }
            Menu {
                Button("按照片建议", systemImage: "wand.and.stars") { placing = false; choice = .suggested }
                Button("保留原位", systemImage: "pin") { placing = false; choice = .stay }
                Button("在图上指定", systemImage: "scope") { placing = true; typing = false }
                ForEach(session.possiblePositions.filter { $0.needsConfirmation && group != .drinks && ($0 != .hanging || group == .clothes) }) { slot in
                    Button(slot.shortName) { placing = false; choice = .storage(slot) }
                }
            } label: {
                HStack {
                    Text("去处").foregroundStyle(NestStyle.ink)
                    Spacer()
                    Text(moveLabel)
                    Image(systemName: "chevron.up.chevron.down").font(.caption)
                }.frame(minHeight: 44).contentShape(.rect)
            }.accessibilityIdentifier("guide-editor-position")
        }.padding(.horizontal, 16).padding(.vertical, 9).nestPaperSurface()
          .onChange(of: name) { _, value in
              let key = value.trimmingCharacters(in: .whitespacesAndNewlines)
              if let inferred = OrganizingGroup.forDetection(key) { group = inferred }
              else if ["笔筒", "文具盒", "收纳盒"].contains(key) { group = .storage }
          }
          .onChange(of: group) { _, _ in
              if case .storage = choice { choice = .suggested }
              warning = nil
          }
    }

    private var quickNames: [String] {
        if session.sceneHint == "厨房台面" && (request.stage == nil || group == .drinks) {
            return ["碗", "杯子", "调料瓶", "餐盘", "锅", "洗洁精"].filter { $0 != request.stage?.title }
        }
        if session.sceneHint == "洗手台" && (request.stage == nil || group == .drinks || group == .care) {
            return ["洗手液", "牙刷", "漱口杯", "护肤品", "洗发水"].filter { $0 != request.stage?.title }
        }
        if request.stage == nil {
            switch session.kind {
            case .desk: return ["线缆", "纸张", "笔筒", "书本", "杯子"]
            case .wardrobe: return ["衣服", "背包", "手提包"]
            case .drawer, .shelf, .corner: return ["纸张", "收纳盒", "线缆", "杯子", "玩具"]
            }
        }
        if let stage = request.stage, ["杯子", "瓶子", "花瓶", "笔筒"].contains(stage.title) {
            return ["杯子", "笔筒", "瓶子", "花瓶"].filter { $0 != stage.title }
        }
        return []
    }

    private var moveLabel: String {
        if placing && target == nil { return "请点选位置" }
        switch choice {
        case .suggested: return "按照片建议"
        case .stay: return "保留原位"
        case .point(let point): return "图中" + PhotoLayout.zone(point).shortName
        case .storage(let slot): return slot.shortName
        }
    }

    private var fineTuning: some View {
        DisclosureGroup("微调位置与大小") {
            VStack(alignment: .leading, spacing: 6) {
                if region == nil {
                    Button("先放在中央") { region = .init(x: 0.4, y: 0.4, width: 0.2, height: 0.2) }
                        .frame(minHeight: 44)
                } else {
                    ForEach(0..<(placing ? 2 : 4), id: \.self) { axis in
                        let value = coordinate(axis)
                        Stepper(value: value, in: axis < 2 ? 0.04...0.96 : 0.04...1, step: 0.025) {
                            Text(["水平位置", "垂直位置", "宽度", "高度"][axis] + "  " + Double(value.wrappedValue).formatted(.percent.precision(.fractionLength(0))))
                        }
                    }
                }
            }.padding(.vertical, 10)
        }.font(.subheadline).frame(minHeight: 44)
    }

    private func coordinate(_ index: Int) -> Binding<CGFloat> {
        Binding(get: {
            guard let region else { return 0.5 }
            if placing { return index == 0 ? target?.x ?? 0.5 : target?.y ?? 0.5 }
            return [region.midX, region.midY, region.width, region.height][index]
        }, set: { value in
            guard let region else { return }
            if placing {
                var point = target ?? .init(x: 0.5, y: 0.5)
                if index == 0 { point.x = value } else { point.y = value }
                choice = .point(point)
            } else {
                var values = [region.midX, region.midY, region.width, region.height]
                values[index] = value
                self.region = PhotoLayout.centered(at: .init(x: values[0], y: values[1]), size: .init(width: values[2], height: values[3]))
            }
            warning = nil
        })
    }

    private func draw(_ start: CGPoint, _ end: CGPoint, _ finished: Bool) {
        typing = false
        warning = nil
        if placing { choice = .point(end); return }
        if dragStart == nil { dragStart = region ?? CGRect(x: 0, y: 0, width: 0.2, height: 0.2) }
        if let rect = PhotoLayout.box(from: start, to: end) { region = rect }
        else if finished { region = PhotoLayout.centered(at: end, size: dragStart?.size ?? .init(width: 0.2, height: 0.2)) }
        if finished { dragStart = nil }
    }

    private func submit() {
        guard let region else { return }
        var copy = session
        if request.clearing {
            if session.stages.contains(where: { stage in
                guard stage.manualPosition || stage.status == .done, let point = stage.destination,
                      stage.photograph?.photo == .original else { return false }
                return region.insetBy(dx: -0.04, dy: -0.04).contains(point)
            }) {
                warning = "这里有手动指定或已经摆好的物品，请换一块留空范围。"
                return
            }
            copy.clearArea = region
            copy.arrange()
        } else if !copy.saveMark(id: request.stage?.id, photo: request.photo, name: name, group: group, box: region, move: choice) {
            warning = "这里太靠边、已有标记或需要留空。请另选空位，杯壶和电器要分开。"
            return
        }
        if onSave(copy) { dismiss() }
        else { warning = "没有保存成功，请再试一次。" }
    }
}
