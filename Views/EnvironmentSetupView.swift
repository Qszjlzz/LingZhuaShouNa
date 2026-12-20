import SwiftUI

/// New spaces contain only the configuration and geometry the user confirms.
struct EnvironmentSetupView: View {
    let onCreate: (String, SpaceTemplate) -> Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isDemoAccount) private var demo
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    @State private var step = 0
    @State private var recipe = QuickHomeRecipe(dormCapacity: 6, workspaceStyle: .single, desktopShape: .straight, desktopScreen: .open)
    @State private var name = "我的小家"
    @State private var plan = SetupPlan()
    @State private var history: [SetupPlan] = []
    @State private var floor = 0
    @State private var selected: String?
    @State private var error = false
    @State private var restoredDraft = false
    @State private var restoringRecipe: QuickHomeRecipe?
    @State private var confirming = false
    @FocusState private var editing: Bool

    private var home: Bool { recipe.kind == .home }
    private var finalStep: Int { home ? 3 : 2 }
    private var arrange: Bool { home && step == 2 }
    private var title: String {
        if step == 0 { return "选择你的空间" }
        if step == finalStep { return "确认空间" }
        if arrange { return "调整布局" }
        return home ? "选择户型" : recipe.kind == .dorm ? "选择床位" : "选择桌型"
    }
    private var summary: String {
        if let scene = recipe.sceneConfiguration {
            return scene.kind == .dorm ? "\(scene.dormCapacity)人间 · \(scene.bedPosition) · \(scene.bedStyle.title)" : scene.deskSummary
        }
        return "\(recipe.bedrooms)室 · \(recipe.livingRooms)厅 · \(recipe.bathrooms)卫 · \(recipe.style == .loft ? 2 : 1)层"
    }
    private var template: SpaceTemplate { plan.template(for: recipe) }
    private var cleanName: String { String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60)) }
    private var draft: IntroDraft { IntroDraft(recipe: recipe, name: name, plan: plan, step: step, floor: floor) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                GeometryReader { geo in
                    ScrollViewReader { scroll in
                        ScrollView {
                            VStack(spacing: 16) {
                                if step == 0 {
                                    Text(title).font(.title.bold()).frame(maxWidth: .infinity, alignment: .leading)
                                        .accessibilityIdentifier("onboarding-title")
                                }
                                progress
                                if step == 0 {
                                    invitation(height: geo.size.height)
                                } else if step == finalStep {
                                    review(height: geo.size.height)
                                } else if home {
                                    chooseHome(height: geo.size.height)
                                } else {
                                    PersonalScenePicker(recipe: $recipe, height: geo.size.height)
                                }
                            }.foregroundStyle(NestStyle.ink)
                                .padding(.horizontal, 22).padding(.vertical, 12)
                                .frame(maxWidth: 580).frame(maxWidth: .infinity).id("start")
                        }.scrollBounceBehavior(.basedOnSize)
                            .scrollDismissesKeyboard(.interactively)
                            .onChange(of: step) { _, _ in scroll.scrollTo("start", anchor: .top) }
                    }
                }
                footer
            }
            .background { NestWarmBackdrop() }
            .navigationTitle(step == 0 ? "" : title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("返回上一步", systemImage: "chevron.left") {
                        editing = false
                        if step == 0 { dismiss() }
                        else { selected = nil; step -= 1 }
                    }.accessibilityIdentifier(step == 0 ? "cancel-setup" : "onboarding-back")
                }
                if arrange {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("撤销", systemImage: "arrow.uturn.backward") {
                            if let previous = history.popLast() { plan = previous; selected = nil }
                        }.disabled(history.isEmpty).accessibilityIdentifier("undo-order")
                    }
                } else if step > 0 {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("稍后再添加", systemImage: "xmark") { dismiss() }.accessibilityIdentifier("cancel-setup")
                    }
                }
            }
            .task { restore() }
            .onChange(of: draft) { _, value in
                guard restoredDraft, !demo, !confirming, let data = try? JSONEncoder().encode(value) else { return }
                UserDefaults.standard.set(data, forKey: Self.draftKey)
            }
            .onChange(of: recipe) { old, new in
                if new == restoringRecipe { restoringRecipe = nil; return }
                restoringRecipe = nil
                if old.kind != new.kind {
                    recipe.selectedSpot = 1
                    name = new.kind == .home ? "我的小家" : new.kind == .dorm ? "我的宿舍" : "我的工位"
                    selected = nil
                    floor = 0
                }
                if old.style != new.style { floor = 0 }
                if home && old.kind == .home && old.makeTemplate().id != new.makeTemplate().id {
                    plan.order = []; history = []; selected = nil
                }
            }
            .alert("还没保存好", isPresented: $error) { Button("再试一下", role: .cancel) {} }
                message: { Text("选好的位置还在，可以返回调整或重新保存。") }
        }.tint(NestStyle.actionTint)
    }

    private var progress: some View {
        HStack(spacing: 6) {
            ForEach(0...finalStep, id: \.self) { i in
                Capsule().fill(i <= step ? NestStyle.moss : NestStyle.border)
                    .frame(width: i <= step ? 24 : 7, height: 4)
            }
        }.accessibilityElement(children: .ignore)
            .accessibilityLabel("第\(step+1)步，共\(finalStep+1)步")
    }

    private func invitation(height: CGFloat) -> some View {
        VStack(spacing: 24) {
            ModelIllustration(name: recipe.kind == .home ? "Model-living" : recipe.kind == .dorm ? "Model-dorm" : "Model-workspace")
                .scaleEffect(1.12).frame(height: max(220, min(430, height - 215)))
                .frame(maxWidth: .infinity).accessibilityIdentifier("setup-preview")
            HStack(spacing: 3) {
                ForEach(HabitatKind.allCases) { kind in
                    Button { recipe.kind = kind } label: {
                        Text(kind == .home ? "小家" : kind.title)
                            .font(.headline).frame(maxWidth: .infinity, minHeight: 45)
                            .foregroundStyle(recipe.kind == kind ? NestStyle.actionTint : NestStyle.muted)
                            .background(recipe.kind == kind ? NestStyle.paper : .clear, in: Capsule())
                    }.buttonStyle(NestSpringButton()).accessibilityIdentifier("environment-\(kind.rawValue)")
                        .accessibilityAddTraits(recipe.kind == kind ? .isSelected : [])
                }
            }.padding(4).background(NestStyle.sand, in: Capsule())
        }.sensoryFeedback(.selection, trigger: recipe.kind)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.23), value: recipe.kind)
    }

    private func rooms(_ layout: HabitatLayout) -> [RoomUnit] {
        guard layout.floors.indices.contains(floor) else { return [] }
        let id = layout.floors[floor].id
        return layout.rooms.filter { $0.floorID == id }
    }

    @ViewBuilder private var floors: some View {
        if recipe.style == .loft {
            Picker("楼层", selection: $floor) {
                Text("1F").tag(0)
                Text("2F").tag(1)
            }.pickerStyle(.segmented).frame(maxWidth: 176).accessibilityIdentifier("setup-floor")
        }
    }

    private func chooseHome(height: CGFloat) -> some View {
        let layout = template.layout
        let visible = rooms(layout)
        let focused = visible.first(where: { $0.name == selected })?.name ?? visible.first?.name
        return VStack(spacing: 14) {
            floors
            if visible.isEmpty {
                ContentUnavailableView("这一层还是空的", systemImage: "square.stack", description: Text("创建后也可以添加房间。"))
            } else {
                HomeIllustration(rooms: visible, selected: arrange ? selected : focused, named: arrange,
                                 choose: { pick($0.name, in: layout) },
                                 exchange: arrange ? { a, b in exchange(a.name, b.name, in: layout) } : nil)
                    .frame(height: max(180, min(370, height - (recipe.style == .loft ? 342 : 300))))
            }
            if arrange {
                Text(selected.map { "已选\($0)，再点一间换位" } ?? "拖到另一间，或依次点两间换位")
                    .font(.subheadline).foregroundStyle(NestStyle.muted).multilineTextAlignment(.center)
                    .accessibilityIdentifier("exchange-hint")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: type.isAccessibilitySize ? 140 : 94), spacing: 8)], spacing: 7) {
                    ForEach(visible, id: \.name) { room in
                        Button(room.name) { pick(room.name, in: layout) }
                            .buttonStyle(NestFilterPill(selected: selected == room.name))
                            .accessibilityIdentifier("exchange-" + room.name)
                    }
                }
                if let selected { ratio(selected) }
            } else {
                let columns = type.isAccessibilitySize ? 1 : 3
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: columns)) {
                    count("客厅", $recipe.livingRooms, 3, "living-rooms")
                    count("卧室", $recipe.bedrooms, 4, "bedrooms")
                    count("卫生间", $recipe.bathrooms, 3, "bathrooms")
                }
                if let focused { ratio(focused) }
                HStack(spacing: 12) {
                    Picker("楼层数", selection: $recipe.style) {
                        Text("单层").tag(HomeStyle.apartment)
                        Text("双层").tag(HomeStyle.loft)
                    }.pickerStyle(.segmented).accessibilityIdentifier("floor-count")
                    Menu {
                        Toggle("阳台", isOn: $recipe.includesBalcony).accessibilityIdentifier("home-extra-balcony")
                        Toggle("就餐茶桌", isOn: $recipe.includesDining).accessibilityIdentifier("home-extra-dining")
                        Toggle("玄关鞋柜区", isOn: $recipe.includesEntry).accessibilityIdentifier("home-extra-entry")
                    } label: {
                        Image(systemName: "plus").frame(width: 44, height: 44)
                            .background(NestStyle.paper, in: Circle())
                    }.accessibilityLabel("补充小区域").accessibilityIdentifier("extra-areas-menu")
                }
            }
        }
    }

    private func count(_ text: String, _ value: Binding<Int>, _ limit: Int, _ key: String) -> some View {
        VStack(spacing: 2) {
            Text(text).font(.subheadline.weight(.medium))
            HStack(spacing: 0) {
                Button { value.wrappedValue -= 1 } label: {
                    Image(systemName: "minus").frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                }.disabled(value.wrappedValue <= 0)
                    .accessibilityLabel("减少" + text).accessibilityIdentifier("less-" + key)
                Text("\(value.wrappedValue)").font(.title3.bold()).monospacedDigit().accessibilityIdentifier(key + "-count")
                Button { value.wrappedValue += 1 } label: {
                    Image(systemName: "plus").frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                }.disabled(value.wrappedValue >= limit)
                    .accessibilityLabel("增加" + text).accessibilityIdentifier("more-" + key)
            }.font(.headline)
        }.padding(.top, 12).padding(.bottom, 3).nestPaperSurface(cornerRadius: 19)
    }

    private func ratio(_ room: String) -> some View {
        HStack {
            Text(room + "大小").font(.subheadline).fixedSize(horizontal: true, vertical: false)
            Slider(value: Binding(get: { Double(plan.sizes[room] ?? 100) }, set: { plan.sizes[room] = Int($0) }),
                   in: 65...150, step: 5, onEditingChanged: { starting in if starting && arrange { remember() } })
                .accessibilityLabel(room + "大小").accessibilityIdentifier("room-size-" + room)
        }
    }

    private func remember() {
        if history.count >= 20 { history.removeFirst() }
        history.append(plan)
    }
    private func exchange(_ a: String, _ b: String, in layout: HabitatLayout) {
        guard a != b else { selected = nil; return }
        remember()
        plan.exchange(a, b, in: layout)
        selected = nil
    }
    private func pick(_ room: String, in layout: HabitatLayout) {
        if arrange, let selected { exchange(selected, room, in: layout) }
        else { selected = room }
    }

    private func review(height: CGFloat) -> some View {
        VStack(spacing: 18) {
            if home { floors }
            let preview = rooms(template.layout)
            Group {
                if let scene = recipe.sceneConfiguration { ConfiguredModel(scene: scene) }
                else if preview.isEmpty {
                    ContentUnavailableView("这一层还是空的", systemImage: "house")
                } else { HomeIllustration(rooms: preview, named: false) }
            }.frame(height: max(140, min(396, height - 232)))
            Text(summary).font(.headline).multilineTextAlignment(.center).accessibilityIdentifier("onboarding-summary")
            VStack(alignment: .leading, spacing: 7) {
                Text("空间名称").font(.subheadline).foregroundStyle(NestStyle.muted)
                TextField("给空间起个名字", text: $name).padding(16).nestPaperSurface(cornerRadius: 18)
                    .focused($editing).submitLabel(.done).accessibilityIdentifier("space-name")
                    .onChange(of: name) { _, value in if value.count > 60 { name = String(value.prefix(60)) } }
            }
        }
    }

    private var footer: some View {
        Button(step == finalStep ? "创建空间" : arrange ? "确认布局" : "继续") {
            if step < finalStep {
                if step == 1 && home { floor = 0 }
                selected = nil
                step += 1
                return
            }
            let value = template
            guard value.layout.isValid else { error = true; return }
            confirming = true
            if onCreate(cleanName, value) {
                if !demo { UserDefaults.standard.removeObject(forKey: Self.draftKey) }
            } else { confirming = false; error = true }
        }.buttonStyle(NestPrimaryButton()).disabled(confirming || (step == finalStep && cleanName.isEmpty))
            .accessibilityIdentifier(step == finalStep ? "create-space" : arrange ? "confirm-layout" : "onboarding-next")
            .padding(.horizontal, 22).padding(.vertical, 12).frame(maxWidth: 580).frame(maxWidth: .infinity)
            .background(NestStyle.wash)
    }

    private static var draftKey: String {
        if NestLocal.roomPreview { return "native-onboarding-draft-preview-v1" }
        return NestLocal.testing ? "native-onboarding-draft-test-v1" : "native-onboarding-draft-v1"
    }
    private func restore() {
        guard !restoredDraft else { return }
        defer { restoredDraft = true }
        guard !demo else { return }
        guard let data = UserDefaults.standard.data(forKey: Self.draftKey) else { return }
        if let draft = try? JSONDecoder().decode(IntroDraft.self, from: data) {
            restoringRecipe = draft.recipe
            recipe = draft.recipe
            plan = draft.plan
            name = draft.name
            step = min(max(0, draft.step), draft.recipe.kind == .home ? 3 : 2)
            floor = draft.recipe.style == .loft && draft.floor == 1 ? 1 : 0
        } else if let draft = try? JSONDecoder().decode(IntroductionDraft.self, from: data) {
            restoringRecipe = draft.recipe
            recipe = draft.recipe
            step = draft.kind == nil ? 0 : min(2, max(0, draft.step))
        }
    }
}

private struct IntroDraft: Codable, Equatable {
    var recipe: QuickHomeRecipe
    var name: String
    var plan: SetupPlan
    var step: Int
    var floor: Int
}

private struct IntroductionDraft: Codable {
    var step: Int
    var kind: HabitatKind?
    var style: HomeStyle
    var bedrooms: Int
    var livingRooms: Int
    var bathrooms: Int
    var dormCapacity: Int
    var bedStyle: DormBedStyle
    var selectedSpot: Int
    var workspaceStyle: WorkspaceStyle
    var includesBalcony: Bool
    var includesDining: Bool
    var includesEntry: Bool

    init(step: Int, kind: HabitatKind?, recipe: QuickHomeRecipe) {
        self.step = step; self.kind = kind; style = recipe.style
        bedrooms = recipe.bedrooms; livingRooms = recipe.livingRooms; bathrooms = recipe.bathrooms
        dormCapacity = recipe.dormCapacity; bedStyle = recipe.bedStyle; selectedSpot = recipe.selectedSpot
        workspaceStyle = recipe.workspaceStyle; includesBalcony = recipe.includesBalcony
        includesDining = recipe.includesDining; includesEntry = recipe.includesEntry
    }

    var recipe: QuickHomeRecipe {
        var value = QuickHomeRecipe()
        value.kind = kind ?? .home; value.style = style
        value.bedrooms = min(4, max(0, bedrooms)); value.livingRooms = min(3, max(0, livingRooms))
        value.bathrooms = min(3, max(0, bathrooms)); value.dormCapacity = [4, 6, 8].contains(dormCapacity) ? dormCapacity : 4
        value.bedStyle = bedStyle; value.selectedSpot = selectedSpot; value.workspaceStyle = workspaceStyle
        value.includesBalcony = includesBalcony; value.includesDining = includesDining; value.includesEntry = includesEntry
        if let scene = value.sceneConfiguration { value.selectedSpot = scene.selectedSpot }
        return value
    }
}

struct PersonalScenePicker: View {
    @Binding var recipe: QuickHomeRecipe
    let height: CGFloat
    @State private var expanded: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type

    init(recipe: Binding<QuickHomeRecipe>, height: CGFloat) {
        _recipe = recipe
        self.height = height
        _expanded = State(initialValue: recipe.wrappedValue.kind == .workspace && recipe.wrappedValue.workspaceStyle != .single)
    }

    private var previewHeight: CGFloat {
        // Leave space for both rows of seats as soon as the shared desk picker opens.
        if !dorm && expanded { return max(155, min(292, height - 422)) }
        return max(205, min(390, height - 270))
    }

    private var dorm: Bool { recipe.kind == .dorm }
    private var scene: SceneConfiguration { recipe.sceneConfiguration ?? SceneConfiguration(kind: .workspace) }
    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                ConfiguredModel(scene: scene) { recipe.selectedSpot = $0 }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 22)
                    .frame(height: previewHeight)
                HStack {
                    arrow(dorm ? "房型" : "桌型", -1, shiftModel)
                    Spacer()
                    arrow(dorm ? "房型" : "桌型", 1, shiftModel)
                }
            }
            Text(dorm ? "\(scene.dormCapacity)人间 · \(scene.bedPosition)" : scene.deskSummary)
                .multilineTextAlignment(.center).font(.headline)
                .accessibilityIdentifier("selected-scene-spot")
            HStack(spacing: 6) {
                let current = dorm ? recipe.dormCapacity / 2 - 2 : DesktopShape.allCases.firstIndex(of: recipe.desktopShape ?? .straight) ?? 0
                ForEach(0..<(dorm ? 3 : 6), id: \.self) { i in
                    Capsule().fill(i == current ? NestStyle.moss : NestStyle.border)
                        .frame(width: i == current ? 22 : 6, height: 6)
                }
            }.accessibilityHidden(true)
            if dorm {
                cycle("床型", recipe.bedStyle.title) { delta in
                    changeDorm(recipe.dormCapacity, next(DormBedStyle.allCases, recipe.bedStyle, delta))
                }
                if recipe.bedStyle == .bunk {
                    cycle("铺位", recipe.selectedSpot.isMultiple(of: 2) ? "下铺" : "上铺") { _ in
                        recipe.selectedSpot += recipe.selectedSpot.isMultiple(of: 2) ? -1 : 1
                    }
                }
            } else {
                cycle("围挡", (recipe.desktopScreen ?? .open).rawValue) { delta in
                    recipe.desktopScreen = next(DesktopScreen.allCases, recipe.desktopScreen ?? .open, delta)
                }
                DisclosureGroup("共享工位", isExpanded: $expanded) {
                    Picker("工位组合", selection: $recipe.workspaceStyle) {
                        ForEach(WorkspaceStyle.allCases) { style in Text(style.title).tag(style) }
                    }.pickerStyle(.segmented).padding(.vertical, 10)
                        .onChange(of: recipe.workspaceStyle) { _, value in recipe.selectedSpot = min(recipe.selectedSpot, value.spotCount) }
                    if scene.spotCount > 1 {
                        let columns = type.isAccessibilitySize ? 2 : scene.spotCount / 2
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: columns), spacing: 8) {
                            ForEach(1...scene.spotCount, id: \.self) { spot in
                                Button { recipe.selectedSpot = spot } label: {
                                    Text("\(spot)号位").frame(maxWidth: .infinity).contentShape(Rectangle())
                                }
                                    .buttonStyle(NestFilterPill(selected: spot == recipe.selectedSpot))
                                    .accessibilityLabel(scene.spotTitle(for: spot))
                                    .accessibilityIdentifier("scene-spot-\(spot)")
                            }
                        }
                    }
                }.font(.subheadline).tint(NestStyle.muted)
            }
        }.sensoryFeedback(.selection, trigger: scene)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: scene)
    }
    private func next<T: Equatable>(_ values: [T], _ current: T, _ delta: Int) -> T {
        values[((values.firstIndex(of: current) ?? 0) + delta + values.count) % values.count]
    }
    private func shiftModel(_ delta: Int) {
        if dorm { changeDorm(next([4, 6, 8], recipe.dormCapacity, delta), recipe.bedStyle) }
        else { recipe.desktopShape = next(DesktopShape.allCases, recipe.desktopShape ?? .straight, delta) }
    }
    private func changeDorm(_ capacity: Int, _ style: DormBedStyle) {
        recipe.selectedSpot = scene.adjustedSpot(capacity: capacity, style: style)
        recipe.dormCapacity = capacity
        recipe.bedStyle = style
    }
    private func arrow(_ label: String, _ delta: Int, _ change: @escaping (Int) -> Void) -> some View {
        Button { change(delta) } label: {
            Image(systemName: delta < 0 ? "chevron.left" : "chevron.right")
                .font(.body.bold()).foregroundStyle(NestStyle.ink)
                .frame(width: 44, height: 44).background(NestStyle.paper, in: Circle())
                .overlay(Circle().stroke(NestStyle.border))
        }.buttonStyle(NestSpringButton()).accessibilityLabel((delta < 0 ? "上一个" : "下一个") + label)
    }
    private func cycle(_ label: String, _ text: String, _ change: @escaping (Int) -> Void) -> some View {
        HStack {
            arrow(label, -1, change)
            Spacer()
            Text(text).font(.headline).accessibilityLabel("\(label)，\(text)")
            Spacer()
            arrow(label, 1, change)
        }.padding(5).background(NestStyle.sand, in: Capsule())
    }
}
