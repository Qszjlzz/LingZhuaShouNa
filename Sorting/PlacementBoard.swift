import SwiftUI

struct AreaControls:View {
    @Binding var box:CGRect
    var body:some View {
        VStack {
            HStack { Text("横向");Slider(value:$box.origin.x,in:0...max(0.001,1-box.width)) }
            HStack { Text("纵向");Slider(value:$box.origin.y,in:0...max(0.001,1-box.height)) }
            HStack { Text("宽度");Slider(value:$box.size.width,in:0.01...max(0.011,1-box.minX)) }
            HStack { Text("高度");Slider(value:$box.size.height,in:0.01...max(0.011,1-box.minY)) }
        }.font(.caption)
    }
}

struct PlacementBoard:View {
    @Binding var plan:SortingPlan
    let photo:Data
    var save:()->Void
    @State private var drag:UUID?
    @State private var point:CGPoint = .zero
    @State private var thumbs=[UUID:UIImage]()
    var body:some View {
        GeometryReader { geo in
            let w=geo.size.width
            let h=geo.size.height
            ZStack {
                RoundedRectangle(cornerRadius:18).fill(Color(red:0.94,green:0.81,blue:0.64))
                HStack {
                    ForEach(["左侧","中间","右侧"],id:\.self) { label in
                        Text(label).frame(maxWidth:.infinity)
                    }
                }.font(.caption.bold()).foregroundStyle(.brown).frame(maxHeight:.infinity,alignment:.top).padding(.top,10)
                ForEach(plan.moves.filter { !$0.pendingName && !$0.target.contains("抽屉") }) { m in
                    let p = position(m)
                    let shown = drag==m.id ? point:CGPoint(x:w*p.x,y:h*p.y)
                    Group {
                        if let image=thumbs[m.id] { Image(uiImage:image).resizable().scaledToFit() }
                        else { Text(m.object.name).font(.caption) }
                    }.frame(width:46,height:44)
                        .background(.white.opacity(m.sticker==nil ? 0.78:0),in:.rect(cornerRadius:8))
                        .overlay(alignment:.topTrailing) { if m.locked { Image(systemName:"lock.circle.fill").foregroundStyle(.orange) } }
                        .accessibilityLabel(m.object.name)
                        .position(shown).zIndex(drag==m.id ? 1:0)
                        .gesture(DragGesture(coordinateSpace:.named("layout")).onChanged { value in
                            guard !m.locked && !m.placed else { return }
                            drag=m.id;point=value.location
                        }.onEnded { value in
                            defer { drag=nil }
                            guard !m.locked && !m.placed else { return }
                            let x=min(0.92,max(0.08,value.location.x/w)),y=min(0.88,max(0.23,value.location.y/h))
                            plan.setManualPosition(m.id,zone:x<0.33 ? "左侧":x>0.67 ? "右侧":"中间",point:CGPoint(x:x,y:y))
                            save()
                        })
                }
            }.coordinateSpace(name:"layout")
        }.frame(height:255)
        .task(id:plan.moves.map { $0.id.uuidString+String($0.sticker?.count ?? 0) }) {
            for m in plan.moves {
                if let png=m.sticker { thumbs[m.id]=UIImage(data:png) }
                else if let cg=RoomLens.crop(photo,m.object.box) { thumbs[m.id]=UIImage(cgImage:cg) }
            }
        }
        ForEach(["上抽屉","下抽屉"],id:\.self) { zone in
            HStack {
                Label(zone,systemImage:"tray")
                ScrollView(.horizontal) {
                    HStack { ForEach(plan.moves.filter{!$0.pendingName && $0.target==zone}) { m in
                        if let image=thumbs[m.id] { Image(uiImage:image).resizable().scaledToFit().frame(width:38,height:38).accessibilityLabel(m.object.name) }
                    } }
                }
            }.padding(8).background(.background,in:.rect(cornerRadius:12))
        }
    }
    private func position(_ m:SortMove) -> CGPoint {
        if let p=m.point { return p }
        if m.locked { return CGPoint(x:max(0.08,min(0.92,m.object.box.midX)),y:max(0.23,min(0.88,m.object.box.midY))) }
        let group=plan.moves.filter { !$0.pendingName && $0.target==m.target && !$0.locked }
        let n=group.firstIndex(where:{$0.id==m.id}) ?? 0
        let x:CGFloat=m.target=="左侧" ? 0.17:m.target=="右侧" ? 0.83:0.5
        return CGPoint(x:x+(n%2==0 ? -0.076:0.076),y:0.23+0.64*CGFloat(n/2)/CGFloat(max(1,(group.count-1)/2)))
    }
}

struct CloudSheet:View {
    let data:Data
    let plan:SortingPlan
    let selection:CGRect
    let submit:(DeskService,Data,String,Bool)->Void
    @State private var box=CGRect(x:0,y:0,width:1,height:1)
    @State private var base=""
    @State private var key=""
    @State private var model=""
    @State private var render=false
    @Environment(\.dismiss) private var dismiss
    private var prompt:String {
        let visible=plan.moves.filter { box.contains(CGPoint(x:$0.object.box.midX,y:$0.object.box.midY)) }
        var partial=plan
        partial.moves=visible
        return (render ? "按布局编辑这张照片，保持镜头、桌体、背景和已有物品身份。":"用中文核对整理方案，指出可见的冲突和具体改法，未知容量请标明。")+"不得添置物品，禁止凭空移除。偏好 \(plan.preference)。时间 \(plan.budget)分钟。坐标以原图左上为起点，选区为 \(box)。\n"+partial.layout
    }
    var body:some View {
        NavigationStack {
            Form {
                Section("只发送下方选区和文字") {
                    if let im=RoomLens.crop(data,box) { Image(uiImage:UIImage(cgImage:im)).resizable().scaledToFit().frame(maxHeight:220) }
                    HStack {
                        Button("用框选范围") {box=selection}.buttonStyle(.borderless)
                        Spacer()
                        Button("整张照片") {box=CGRect(x:0,y:0,width:1,height:1)}.buttonStyle(.borderless)
                    }
                    AreaControls(box:$box)
                    Picker("处理",selection:$render) {Text("核对方案").tag(false);Text("生成效果图").tag(true)}.pickerStyle(.segmented)
                    Text(prompt).font(.footnote)
                }
                Section("兼容服务 · 仅本次使用") {
                    TextField("HTTPS 服务地址，含 /v1",text:$base).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("模型名称",text:$model).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("API Key",text:$key)
                    Button("发送到此服务") {
                        guard let im=RoomLens.crop(data,box),let jpeg=UIImage(cgImage:im).jpegData(compressionQuality:0.82) else { return }
                        submit(DeskService(base:base,key:key,model:model),jpeg,prompt,render);dismiss()
                    }.disabled(!base.hasPrefix("https://") || key.isEmpty || model.isEmpty)
                }
            }.nestFormBackdrop().navigationTitle("云端增强").toolbar { Button("取消") { dismiss() } }.onAppear { box=selection }
        }
    }
}
