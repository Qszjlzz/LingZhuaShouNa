import SwiftUI
import SwiftData
import PhotosUI
import AVFoundation

struct SortingView: View {
    let photo: CaptureRecord
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var homes:[HabitatRecord]
    @Query private var inventory:[InventoryRecord]
    @Query private var favorites:[InspirationRecord]
    @State private var plan = SortingPlan(evidence: .init(scene:"其他",style:"",objects:[],panels:[],elapsedMS:0))
    @State private var ready = false
    @State private var status = ""
    @State private var active = ""
    @State private var camera = false
    @State private var extra:PhotosPickerItem?
    @State private var busy = false
    @State private var single = false
    @State private var cloud = false
    @State private var creating = false
    @State private var showPanels = false
    @State private var stage = false
    @State private var goals = false
    @State private var afterPicker:PhotosPickerItem?
    @State private var afterCamera=false
    @Environment(\.colorScheme) private var scheme
    private var running:Bool { plan.criteria.running }
    private var title:String {
        if running {return plan.currentMove == nil ? "看看整理成果":"跟着整理"}
        if goals {return "描述你的目标"}
        return stage ? "试着摆一摆":"看看这一角"
    }
    @State private var target:UUID?
    @State private var selectedBox = CGRect(x:0.25,y:0.25,width:0.5,height:0.5)
    @State private var sceneImage:UIImage?
    @State private var customName = ""
    @Environment(\.scenePhase) private var scenePhase
    @State private var placement:SortMove?
    @State private var existing:UUID?
    @State private var cloudRunning = false
    @State private var remember=false
    @State private var referenceTask:Task<Void,Never>?
    @State private var analyzing=false
    private var currentHome:HabitatRecord? { homes.first { $0.id==desk?.home } }
    private struct Desk:Identifiable {
        let home:UUID
        let room:UUID
        let id:UUID
        let title:String
    }
    private var desks:[Desk] {
        homes.flatMap { h -> [Desk] in
            guard let layout = try? h.decodedLayout() else { return [] }
            return (layout.furniture ?? []).compactMap { f in
                guard f.kind == .desk,let r = layout.rooms.first(where:{$0.id==f.roomID}) else { return nil }
                return Desk(home:h.id,room:r.id,id:f.id,title:"\(h.name) · \(r.name) · \(f.name)")
            }
        }
    }
    private var desk:Desk? { desks.first { $0.id == plan.furnitureID } }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    if let sceneImage, !stage && !goals && !running { markedImage(sceneImage) }
                    if !ready { if status.isEmpty { ProgressView("正在看这张照片…") } else { Text(status) } }
                    else {
                        if !status.isEmpty { Text(status).font(.callout).foregroundStyle(.secondary) }
                        if running {
                            if let move=plan.currentMove {
                                StepFocusView(plan:$plan,photo:photo.imageData,move:move,save:{persist()})
                            } else { review }
                        } else if goals {
                            GuideGoalView(plan:$plan,data:photo.imageData,favorites:favorites,analyzing:analyzing,selectReference:selectReference,save:{persist()})
                        } else if stage { workspace } else { diagnostics }
                        if !running && !goals {
                        if let text = plan.enhancement { Text(text).padding().background(.background,in:.rect(cornerRadius:16)) }
                        if let data = plan.rendered,let im = UIImage(data:data) {
                            Text("整理后 · AI 预览").font(.headline)
                            Image(uiImage:im).resizable().scaledToFit().clipShape(.rect(cornerRadius:16))
                        }
                        Button("云端分析与效果图",systemImage:"sparkles") { cloud=true }
                            .disabled(cloudRunning)
                        if cloudRunning { ProgressView("正在处理，可以继续查看方案") }
                        Button("记为物品",systemImage:"shippingbox") { creating=true }.accessibilityIdentifier("capture-create-item")
                        }
                    }
                }.padding(20)
            }
            .id(title+(plan.currentMove?.id.uuidString ?? ""))
            .background(scheme == .dark ? NestStyle.paper:Color(red:0.969,green:0.948,blue:0.922))
            .safeAreaInset(edge:.bottom) { if ready { nextAction } }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if running || stage || goals { ToolbarItem(placement:.cancellationAction) {
                    Button(running ? "改方案":stage ? "改需求":"看原图") {
                        if running {plan.criteria.running=false;stage=true;goals=false}
                        else if stage {stage=false;goals=true}
                        else {goals=false}
                        persist()
                    }
                } }
                ToolbarItem(placement:.confirmationAction) { Button("完成") { if !ready || persist() { dismiss() } } }
            }
            .task {
                if !ready {
                    await restore()
                    #if DEBUG
                    let args=ProcessInfo.processInfo.arguments
                    if args.contains("--ui-testing") && args.contains("--reset-ui-testing-store") && args.contains("--guide-screens") { await captureGuideScreens() }
                    #endif
                }
            }
            .onDisappear { if ready { persist() } }
            .onChange(of:scenePhase) { if ready && scenePhase == .inactive { persist() } }
            .sheet(isPresented:$creating) { ItemEditorView(imageData:photo.imageData) }
            .sheet(isPresented:$cloud) { CloudSheet(data:photo.imageData,plan:plan,selection:selectedBox,submit:send) }
            .sheet(item:$placement) { move in confirmation(move) }
            .fullScreenCover(isPresented:$camera) {
                GuidedCamera(subject:"抽屉") { im in
                    camera=false
                    if let im,let data=im.jpegData(compressionQuality:0.85) { Task { await supplement(data) } }
                }.ignoresSafeArea()
            }
            .fullScreenCover(isPresented:$afterCamera) {
                GuidedCamera(subject:"完成照") { im in
                    afterCamera=false
                    if let im,let bytes=im.jpegData(compressionQuality:0.85) { saveAfter(bytes) }
                }.ignoresSafeArea()
            }
            .task(id:afterPicker) {
                if let item=afterPicker {
                    if let raw=try? await item.loadTransferable(type:Data.self) {saveAfter(raw)}
                    else {status="没有读到完成照，请再选一次。"}
                    afterPicker=nil
                }
            }
            .task(id:extra) {
                if let item=extra {
                    if let data=try? await item.loadTransferable(type:Data.self) { await supplement(data) }
                    extra=nil
                }
            }
        }
    }

    private func markedImage(_ image:UIImage) -> some View {
        Image(uiImage:image).resizable().scaledToFit().overlay {
            GeometryReader { g in
                let w=g.size.width,h=g.size.height
                if ready && !stage {
                    if showPanels {
                        ForEach(plan.evidence.panels,id:\.self) { b in
                            Button { target=nil;customName="";selectedBox=b;single=true } label: { Rectangle().stroke(.white,style:StrokeStyle(lineWidth:2,dash:[5])) }
                                .frame(width:w*b.width,height:h*b.height).position(x:w*b.midX,y:h*b.midY)
                        }
                    } else {
                        ForEach(Array(plan.findings.enumerated()),id:\.element.id) { i,f in
                            let b=f.rect
                            Button { active=f.id;selectedBox=b } label: {
                                RoundedRectangle(cornerRadius:10).fill(.orange.opacity(0.1))
                                    .stroke(.white,lineWidth:active==f.id ? 3:1.5)
                                    .overlay(alignment:.topLeading) { Text("\(i+1)").font(.caption.bold()).foregroundStyle(.white).frame(width:26,height:26).background(.orange,in:.circle) }
                            }.frame(width:max(28,w*b.width),height:max(28,h*b.height)).position(x:w*b.midX,y:h*b.midY)
                                .accessibilityLabel(f.title)
                        }
                    }
                    if single {
                        Rectangle().stroke(.mint,lineWidth:3).frame(width:w*selectedBox.width,height:h*selectedBox.height)
                            .position(x:w*selectedBox.midX,y:h*selectedBox.midY)
                    }
                }
            }
        }.clipShape(.rect(cornerRadius:20))
    }

    private var diagnostics:some View {
        Group {
            HStack {
                Menu {
                    ForEach(["书桌","抽屉柜","打开的抽屉","衣柜","开放架","其他"],id:\.self) { value in
                        Button(value) { plan.evidence.scene=value;plan.edit();persist() }
                    }
                } label: { Label(plan.evidence.scene,systemImage:"chevron.down.circle") }
                Spacer()
                Text("\(plan.moves.filter { !$0.placed }.count) 件待核对").font(.subheadline).foregroundStyle(.secondary)
            }
            if plan.findings.isEmpty {
                Text("没看出明确的拥挤区域。可以点选下方物品，或框出想整理的地方。").foregroundStyle(.secondary)
            }
            ForEach(Array(plan.findings.enumerated()),id:\.element.id) { i,f in
                VStack(alignment:.leading,spacing:9) {
                    Button { active=f.id; selectedBox=f.rect } label: {
                        Text("\(i+1)   \(f.title)").font(.headline)
                    }
                    Text(f.reason).font(.subheadline).foregroundStyle(.secondary)
                    Text(f.action).font(.callout)
                    Button("这里没问题") { plan.dismissed.insert(f.id);persist() }.font(.caption)
                }.frame(maxWidth:.infinity,alignment:.leading).padding()
                    .background(.background,in:.rect(cornerRadius:18))
                    .overlay { if active==f.id { RoundedRectangle(cornerRadius:18).stroke(.orange) } }
            }
            Button("说说想怎么整理",systemImage:"slider.horizontal.3") {
                if plan.guide == nil { plan.guide=GuideSettings() }
                goals=true
            }
                .frame(maxWidth:.infinity).buttonStyle(.borderedProminent).controlSize(.large)
                .accessibilityIdentifier("sort-plan")
            if !plan.evidence.panels.isEmpty {
                Toggle("查看可能的分隔边界",isOn:$showPanels)
                Text("点虚线框核对范围。门板、书本也可能有相似边缘。").font(.footnote).foregroundStyle(.secondary)
            }
            ScrollView(.horizontal) {
                HStack {
                    ForEach(plan.moves.filter { !$0.placed }) { m in
                        Button(m.object.name) { single=true;selectedBox=m.object.box;target=m.id;customName=m.object.name=="待确认物品" ? "" : m.object.name }.buttonStyle(.bordered)
                    }
                }
            }
            DisclosureGroup("框选物品或补录",isExpanded:$single) {
                AreaControls(box:$selectedBox)
                TextField("物品名称",text:$customName).textFieldStyle(.roundedBorder)
                Button(target == nil ? "添加到方案" : "更正这件物品") {
                    if let target,let i=plan.moves.firstIndex(where:{$0.id==target && !$0.placed}) {
                        plan.moves[i].object.name=customName
                        plan.moves[i].object.box=selectedBox
                        plan.moves[i].object.score=1
                        plan.moves[i].sticker=nil
                        plan.edit();persist();return
                    }
                    let item=Sighting(name:customName,box:selectedBox,score:1)
                    plan.moves.append(SortMove(object:item,target:"左侧"))
                    target=item.id;plan.edit();persist()
                }.disabled(customName.trimmingCharacters(in:.whitespaces).isEmpty)
                if target != nil { Button("另框一件") { target=nil;customName="" } }
                if let target,plan.moves.contains(where:{$0.id==target && !$0.placed}) {
                    Button("抠出这件物品",systemImage:"scissors") {
                        let area=selectedBox
                        busy=true
                        Task {
                            defer { busy=false }
                            do {
                                let png=try await RoomLens.shared.sticker(photo.imageData,box:area)
                                if let i=plan.moves.firstIndex(where:{$0.id==target}) {
                                    plan.moves[i].sticker=png;plan.moves[i].object.box=area
                                    plan.edit();persist();goals=true
                                }
                            } catch { status="主体没有分开，请靠近单件物品重新框选。" }
                        }
                    }.disabled(busy)
                }
            }
            if busy { ProgressView() }
        }
    }


    private var workspace:some View {
        Group {
            Picker("整理哪张桌子",selection:$plan.furnitureID) {
                Text("先试摆").tag(UUID?.none)
                ForEach(desks) { d in Text(d.title).tag(Optional(d.id)) }
            }.disabled(plan.moves.contains(where:\.placed)).onChange(of:plan.furnitureID) { plan.supplement=nil;plan.supplementSummary=nil;plan.reviewDrawer(nil,space:nil);plan.useSavedHabits=nil;refreshHabits();plan.arrange();persist() }
            if desk == nil { Text("先在空间里添加书桌，选中后可以保存实际位置。").font(.footnote) }
            HStack {
                Text(plan.criteria.goal.rawValue).font(.headline)
                Spacer()
                Text(plan.criteria.leftHand ? "左手习惯":"右手习惯").font(.subheadline).foregroundStyle(.secondary)
            }
            Text(plan.criteria.goal.reason).font(.callout)
            if let summary=plan.previewReference {
                Label(summary,systemImage:"bookmark").font(.subheadline)
            }
            MemoryControls(plan:$plan,forget:forget,save:{persist()})
            PlacementBoard(plan:$plan,photo:photo.imageData,save:{persist()})
            if plan.moves.contains(where: { $0.pendingName }) {
                Button("还有物品待确认，回原图核对") { stage=false;goals=false }
            }
            Text("拖动试摆，点下方位置可换到抽屉。格位大小和能否放下，需要实物核对。").font(.footnote).foregroundStyle(.secondary)
            if let data=plan.supplement,let image=UIImage(data:data) {
                Image(uiImage:image).resizable().scaledToFit().frame(maxHeight:140)
                Text(plan.supplementSummary ?? "").font(.caption)
            }
            HStack {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button("补拍抽屉") {
                        Task { if await AVCaptureDevice.requestAccess(for:.video) { camera=true } else { status="相机未授权，可以从相册补图。" } }
                    }
                }
                PhotosPicker("选择抽屉照片",selection:$extra,matching:.images)
            }
            if desk != nil {
                Menu {
                    ForEach(["上抽屉","下抽屉"],id:\.self) { zone in
                        Button("\(zone)有空位") { plan.reviewDrawer(zone,space:true);plan.arrange();persist() }
                    }
                    Button("都放不下") { plan.reviewDrawer(nil,space:false);plan.arrange();persist() }
                } label: {
                    Label(plan.usableDrawer.map { "已确认\($0)有空位" } ?? (plan.hasSpace == false ? "只在桌面摆放" : "核对抽屉空位后重新排布"),systemImage:"tray")
                }
            }
            ForEach($plan.moves) { $m in
                VStack(alignment:.leading) {
                    HStack {
                        TextField("物品名称",text:$m.object.name).disabled(m.placed)
                            .onChange(of:m.object.name) { m.reason=nil;plan.edit() }
                        if m.placed { Label("已归位",systemImage:"checkmark.circle").font(.caption) }
                        else {
                            Button(m.locked ? "解锁":"固定",systemImage:m.locked ? "lock":"lock.open") {
                                m.locked.toggle();m.manual=nil;m.reason=nil;m.point=nil;m.target=m.originalZone;plan.edit();persist()
                            }
                            Button("移除",systemImage:"minus.circle",role:.destructive) {
                                let id=m.id;plan.moves.removeAll{$0.id==id};plan.edit();persist()
                            }.labelStyle(.iconOnly)
                        }
                    }
                    if m.object.name=="待确认物品" {
                        Text("识别不确定，点名称更正后再归位。").font(.footnote).foregroundStyle(.secondary)
                    }
                    if !m.locked && !m.placed {
                        if let reason=m.reason { Text(reason).font(.caption).foregroundStyle(.secondary) }
                        Picker("预定位置",selection:Binding(get:{ m.target },set:{ zone in
                            plan.setManualPosition(m.id,zone:zone);persist()
                        })) {
                            ForEach(SortingPlan.zones,id:\.self) { z in Text(z).tag(z) }
                        }.pickerStyle(.segmented)
                        if m.manual==true {
                            Button("恢复建议") { m.manual=nil;plan.arrange();persist() }.font(.caption)
                        }
                    }
                }.padding().background(.background,in:.rect(cornerRadius:16))
            }
            Picker("可用时间",selection:$plan.budget) {
                ForEach([5,10,30],id:\.self) { t in Text("\(t) 分钟").tag(t) }
            }.pickerStyle(.segmented).onChange(of:plan.budget) { plan.edit();persist() }
            Text("本轮先做").font(.headline)
            ForEach(plan.nextBatch) { m in
                HStack {
                    ItemCutout(data:photo.imageData,move:m,side:44)
                    Text("\(m.object.name) → \(m.target)")
                }
            }
            if plan.nextBatch.isEmpty {
                Text("没有可移动的物品。可以更正名称、解除固定或回原图补录。")
            }
        }
    }

    @ViewBuilder private var nextAction:some View {
        if running,let m=plan.currentMove {
            Button { existing=nil;remember=false;placement=m } label: {
                Text("放好了").frame(maxWidth:.infinity)
            }.buttonStyle(.borderedProminent).tint(Color(red:0.19,green:0.51,blue:0.37))
                .controlSize(.large).padding().background(.bar).accessibilityIdentifier("sort-step")
        } else if !running && (goals || stage) {
            Button {
                if goals {
                    let c=plan.criteria
                    plan.preference=c.goal.rawValue+" · "+c.hand+"顺手 · "+c.wish
                    refreshHabits()
                    plan.guide=c
                    plan.arrange()
                    goals=false;stage=true
                } else {
                    plan.beginRound()
                }
                persist()
            } label: {
                Text(goals ? "预览整理方案":"开始整理 · \(plan.nextBatch.count) 步").frame(maxWidth:.infinity)
            }.buttonStyle(.borderedProminent).controlSize(.large)
                .tint(Color(red:0.46,green:0.32,blue:0.23)).padding().background(.bar)
                .disabled(analyzing || (stage && plan.nextBatch.isEmpty)).accessibilityIdentifier(goals ? "guide-preview":"guide-begin")
        }
    }

    private func saveAfter(_ data:Data) {
        guard let bytes=LibraryImageData.downsample(data) else {status="完成照读取失败";return}
        let old=plan.afterPhoto
        plan.afterPhoto=bytes
        if !persist() { plan.afterPhoto=old }
    }

    private var review:some View {
        VStack(alignment:.leading,spacing:16) {
            let placed=plan.moves.filter(\.placed)
            let skipped=plan.steps.filter {plan.criteria.skipped.contains($0.id)}
            let unknown=plan.moves.filter { !$0.placed && $0.pendingName }
            HStack {
                Image("ProfileAvatar").resizable().scaledToFit().frame(width:62,height:62)
                VStack(alignment:.leading) {
                    Text(plan.steps.isEmpty && unknown.isEmpty ? "这一角整理好了":"这一轮先到这里").font(.title3.bold())
                    Text("已放好 \(placed.count) 件 · 稍后做 \(skipped.count) 件 · 待核对 \(unknown.count) 件").font(.footnote)
                }
            }
            if !plan.nextBatch.isEmpty {
                Button("继续下一轮 · 还剩 \(plan.candidateSteps.count) 件") {plan.beginRound();persist()}.buttonStyle(.borderedProminent)
            }
            if !skipped.isEmpty {
                Button("继续刚才跳过的物品") {plan.criteria.skipped.removeAll();plan.beginRound();persist()}
            }
            if !unknown.isEmpty {
                Button("回原图核对物品") { plan.criteria.running=false;stage=false;goals=false;persist() }
            }
            ComparisonPhoto(before:photo.imageData,after:plan.afterPhoto)
            HStack {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button("拍完成照") {
                        Task {
                            if await AVCaptureDevice.requestAccess(for:.video) { afterCamera=true }
                            else { status="相机未授权，可选择相册里的完成照。" }
                        }
                    }
                }
                PhotosPicker(plan.afterPhoto==nil ? "从相册选择完成照":"更换完成照",selection:$afterPicker,matching:.images)
            }
            ForEach(placed) { m in
                HStack {
                    ItemCutout(data:photo.imageData,move:m,side:44)
                    Text(m.object.name)
                    Spacer()
                    Text(m.itemID == nil ? "已放好 · 仅本次":"已归位").font(.footnote)
                    Text(m.target)
                }.padding(10).background(.background,in:.rect(cornerRadius:14))
            }
        }
    }

    private func confirmation(_ move:SortMove) -> some View {
        NavigationStack {
            Form {
                Text("\(desk?.title ?? "") · \(move.target)")
                if move.target.contains("抽屉") { Text("请打开抽屉确认还有空位，放好后再保存。") }
                if desk == nil {
                    Text("还没有关联书桌。这次只记录整理进度，不写入物品库。")
                } else {
                Picker("物品",selection:$existing) {
                    Text("新建\(move.object.name)").tag(UUID?.none)
                    ForEach(inventory.filter { item in !plan.moves.contains(where:{$0.itemID==item.id}) }) { item in
                        Text("\(item.name) · \(LibraryItemLocation.displayName(for:item,in:homes))").tag(Optional(item.id))
                    }
                }
                if existing==nil && inventory.contains(where:{$0.name==move.object.name}) {
                    Text("物品库已有同名记录，可以选择原来的物品。")
                }
                }
                if desk != nil && !move.drink {
                    Toggle("下次也把\(move.object.name)放在\(move.target)",isOn:$remember)
                    Text("只对这张桌子的同名物品生效，可以在预览方案里忘记。").font(.caption).foregroundStyle(.secondary)
                }
                Button(desk == nil ? "记录这一步":"已放好，保存实际位置") { commit(move) }.accessibilityIdentifier("save-placement")
            }.nestFormBackdrop().navigationTitle("核对归位").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("取消") { placement=nil } }
        }.presentationDetents([.medium,.large])
    }

    private func commit(_ move:SortMove) {
        guard let i=plan.moves.firstIndex(where:{$0.id==move.id && !$0.placed}) else { placement=nil;return }
        let before=plan
        guard let desk else {
            plan.moves[i].placed=true;plan.edit()
            if !persist() { plan=before }
            placement=nil;return
        }
        let item:InventoryRecord
        if let existing {
            guard let saved=inventory.first(where:{$0.id==existing}) else { placement=nil;return }
            item=saved
        } else {
            item=InventoryRecord(name:move.object.name);item.id=move.id
            item.imageData=move.sticker ?? RoomLens.crop(photo.imageData,move.object.box).flatMap { UIImage(cgImage:$0).jpegData(compressionQuality:0.82) }
            context.insert(item)
        }
        item.habitatID=desk.home;item.roomID=desk.room;item.furnitureID=desk.id
        item.storageSlot=move.target=="上抽屉" ? .deskUpper : move.target=="下抽屉" ? .deskLower:nil
        item.placementStatusRaw="placed";item.updatedAt=Date();item.location=desk.title+" · "+move.target
        plan.moves[i].itemID=item.id;plan.moves[i].placed=true;plan.edit()
        if remember,let home=currentHome {
            home.deskMemory.remember(plan.moves[i],on:desk.id)
            refreshHabits()
        }
        if !persist() { plan=before }
        placement=nil
    }

    #if DEBUG
    private func captureGuideScreens() async {
        func screenshot(_ name:String) async {
            try? await Task.sleep(for:.seconds(1.6))
            guard let window = UIApplication.shared.connectedScenes.compactMap({$0 as? UIWindowScene}).first?.keyWindow else {return}
            let image=UIGraphicsImageRenderer(bounds:window.bounds).image { _ in
                window.drawHierarchy(in:window.bounds,afterScreenUpdates:true)
            }
            try? image.pngData()?.write(to:URL.documentsDirectory.appending(path:"guide-"+name+".png"),options:.atomic)
        }
        await screenshot("original")
        goals=true
        plan.criteria.wish="我用左手写字，想留出中间"
        plan.criteria.interpret("左手写字")
        let sample=ProcessInfo.processInfo.environment["DESK_REFERENCE"] != nil
        if sample,let record=favorites.first {
            // A manual correction for the open book on the lower right of SortingFixture.
            let book=Sighting(name:"书本",box:CGRect(x:0.77,y:0.62,width:0.22,height:0.37),score:1)
            plan.moves.append(SortMove(object:book,target:"左侧"))
            plan.criteria=GuideSettings()
            selectReference(record.id,0)
            await referenceTask?.value
            if let i=plan.reference?.hints.firstIndex(where:{$0.name=="书本"}) {
                plan.reference?.hints[i].enabled=true
            }
        }
        await screenshot("goal")
        plan.arrange()
        goals=false;stage=true
        await screenshot("layout")
        plan.beginRound()
        await screenshot("step")
        if sample,let m=plan.currentMove {
            plan.setManualPosition(m.id,zone:"左侧")
            if let changed=plan.currentMove {
                remember=true;placement=changed
                await screenshot("remember")
                commit(changed)
                try? await Task.sleep(for:.seconds(1))
                var next=SortingPlan(evidence:ScanEvidence(scene:"书桌",style:"",objects:[changed.object],panels:[],elapsedMS:0))
                next.guide=GuideSettings()
                next.furnitureID=plan.furnitureID
                next.reference=plan.reference
                next.referenceID=plan.referenceID
                plan=next
                refreshHabits()
                plan.arrange()
            }
        } else if let m=plan.currentMove {commit(m)}
        await screenshot("result")
    }
    #endif

    private func restore() async {
        sceneImage=UIImage(data:photo.imageData)
        if let bytes=photo.sortingData {
            guard let saved=try? JSONDecoder().decode(SortingPlan.self,from:bytes) else { status="无法读取这份方案";return }
            plan=saved
            if let id=plan.referenceID,!favorites.contains(where:{$0.id==id}) { plan.referenceID=nil;plan.reference=nil }
            refreshHabits();ready=true;return
        }
        do {
            plan=SortingPlan(evidence:try await RoomLens.shared.analyze(photo.imageData))
            if desks.count==1 { plan.furnitureID=desks.first?.id }
            persist()
        } catch { status="暂时无法自动识别，可以手动框选。" }
        ready=true
    }

    @discardableResult private func persist() -> Bool {
        do {
            var snapshot=plan
            snapshot.deskHabits=nil
            photo.sortingData=try JSONEncoder().encode(snapshot);try context.save();return true
        }
        catch { context.rollback();status="保存失败，请重试";return false }
    }

    private func refreshHabits() {
        plan.deskHabits=currentHome?.deskMemory.on(plan.furnitureID)
    }

    private func forget(_ name:String) {
        guard let desk,let home=currentHome else {return}
        let before=plan
        home.deskMemory.forget(desk.id,name:name)
        refreshHabits()
        plan.arrange()
        if !persist() {plan=before}
    }

    private func selectReference(_ id:UUID?,_ index:Int) {
        referenceTask?.cancel()
        plan.referenceID=id
        plan.reference=nil
        plan.edit()
        analyzing=false
        guard let f=favorites.first(where:{$0.id==id}) else {persist();return}
        let note=f.note
        let images=f.images
        let empty=ScanEvidence(scene:"其他",style:"",objects:[],panels:[],elapsedMS:0)
        plan.reference=DeskReference(scan:empty,index:index)
        plan.reference?.note=note
        guard images.indices.contains(index) else {persist();return}
        let bytes=images[index]
        analyzing=true
        referenceTask=Task {
            let scan=(try? await RoomLens.shared.analyze(bytes)) ?? empty
            guard !Task.isCancelled,plan.referenceID==id,plan.reference?.index==index else {return}
            plan.reference=DeskReference(scan:scan,index:index)
            plan.reference?.note=note
            analyzing=false
            persist()
        }
    }

    private func supplement(_ raw:Data) async {
        guard let data=LibraryImageData.downsample(raw),let scan=try? await RoomLens.shared.analyze(data) else { status="没有读到抽屉照片";return }
        plan.reviewDrawer(nil,space:nil)
        plan.supplement=data
        let names=Set(scan.objects.map(\.name)).sorted().joined(separator:"、")
        plan.supplementSummary=names.isEmpty ? "没认出物品，仍需核对内部空位。" : "可能已有\(names)，请核对剩余空间。"
        plan.edit();persist()
    }

    private func send(_ service:DeskService,_ bytes:Data,_ prompt:String,_ render:Bool) {
        let revision=plan.revision
        cloudRunning=true
        Task {
            defer { cloudRunning=false }
            do {
                let (text,image)=try await service.request(image:bytes,prompt:prompt,render:render)
                guard plan.revision==revision else { status="布局已变更，请按新布局重试";return }
                if let image { plan.rendered=image } else { plan.enhancement=text }
                persist()
            } catch { status="云端处理失败，本机方案已保留。请检查服务地址和模型。" }
        }
    }
}
