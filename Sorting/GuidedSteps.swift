import SwiftUI
import PhotosUI
import AVFoundation

struct GuideGoalView:View {
    @Binding var plan:SortingPlan
    let data:Data
    let favorites:[InspirationRecord]
    let analyzing:Bool
    let selectReference:(UUID?,Int)->Void
    let save:()->Void

    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack(alignment:.top) {
                Image("ProfileAvatar").resizable().scaledToFit().frame(width:48,height:48).accessibilityHidden(true)
                Text("收完以后，你最想在这张桌子上做什么？").font(.headline)
                    .padding(14).background(.background,in:.rect(cornerRadius:18))
            }
            Picker("整理方式",selection:$plan.criteria.preserve) {
                Text("保留原有习惯").tag(true)
                Text("换种摆法").tag(false)
            }.pickerStyle(.segmented)
            if plan.criteria.preserve { Text("两侧的东西尽量留在原来的那一边。").font(.footnote).foregroundStyle(.secondary) }
            HStack {
                TextField("比如，左手写字，想留出中间",text:$plan.criteria.wish,axis:.vertical)
                    .lineLimit(1...3).padding(12).background(.background,in:.rect(cornerRadius:16))
                Button {
                    let words=plan.criteria.wish
                    plan.criteria.interpret(words)
                    save()
                } label: { Image(systemName:"arrow.up.circle.fill").font(.largeTitle).frame(width:44,height:44) }
                    .accessibilityLabel("提取整理偏好")
            }
            if !favorites.isEmpty {
                ReferenceChoices(plan:$plan,records:favorites,analyzing:analyzing,choose:selectReference,save:save)
            }
            Text("选一个最在意的效果").font(.headline)
            ForEach(TidyGoal.allCases,id:\.self) { goal in
                Button {
                    plan.criteria.goal=goal
                    save()
                } label: {
                    HStack(spacing:12) {
                        GoalDiagram(goal:goal,left:plan.criteria.leftHand)
                        VStack(alignment:.leading,spacing:5) {
                            Text(goal.rawValue).font(.headline)
                            Text(goal.reason).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                        }
                        Spacer(minLength:0)
                        Image(systemName:plan.criteria.goal==goal ? "checkmark.circle.fill":"circle")
                            .foregroundStyle(plan.criteria.goal==goal ? NestStyle.accent:Color.secondary)
                    }.padding(12).background(.background,in:.rect(cornerRadius:18))
                        .overlay { if plan.criteria.goal==goal { RoundedRectangle(cornerRadius:18).stroke(NestStyle.accent,lineWidth:1.5) } }
                }.buttonStyle(.plain).accessibilityIdentifier("goal-"+goal.rawValue)
            }
            Picker("惯用手",selection:$plan.criteria.leftHand) {
                Text("左手").tag(true)
                Text("右手").tag(false)
            }.pickerStyle(.segmented)
            Text("哪些要留在手边？").font(.headline)
            ForEach($plan.moves) { $m in
                if !m.placed && !m.pendingName {
                    HStack {
                        ItemCutout(data:data,move:m,side:48)
                        Text(m.object.name)
                        Spacer()
                        Menu {
                            Button("每天用") { m.frequent=true;m.manual=nil;m.locked=false;save() }
                            Button("偶尔用") { m.frequent=false;m.manual=nil;m.locked=false;save() }
                            Button("别挪动") { m.locked=true;m.manual=nil;m.point=nil;m.target=m.originalZone;save() }
                        } label: {
                            Label(m.locked ? "别挪动":m.useOften ? "每天用":m.frequent==false ? "偶尔用":"选用法",systemImage:"chevron.down.circle")
                        }
                    }
                }
            }
        }
    }
}

struct GoalDiagram:View {
    let goal:TidyGoal
    let left:Bool
    var body:some View {
        ZStack {
            RoundedRectangle(cornerRadius:10).fill(Color(red:0.94,green:0.84,blue:0.72))
            RoundedRectangle(cornerRadius:2).fill(.brown).frame(width:30,height:5).offset(y:-20)
            if goal == .space {
                Image(systemName:"book.fill").font(.title2).foregroundStyle(.white).offset(y:6)
            }
            ForEach(0..<3,id:\.self) { index in
                let sign:CGFloat=left ? -1:1
                let x:CGFloat=goal == .display ? CGFloat(index-1)*18 : (index==0 ? -31:31)*sign
                let y:CGFloat=goal == .display ? -8:(index==1 ? 15:-6)
                RoundedRectangle(cornerRadius:3).fill([Color.brown,Color.orange,Color.teal][index])
                    .frame(width:index==1 ? 6:12,height:14).offset(x:x,y:y)
            }
        }.frame(width:86,height:60).accessibilityHidden(true)
    }
}

struct ItemCutout:View {
    let data:Data
    let move:SortMove
    let side:CGFloat
    var body:some View {
        Group {
            if let png=move.sticker,let image=UIImage(data:png) { Image(uiImage:image).resizable().scaledToFit() }
            else if let image=RoomLens.crop(data,move.object.box,margin:0.015) { Image(uiImage:UIImage(cgImage:image)).resizable().scaledToFit() }
            else { Image(systemName:"shippingbox") }
        }.frame(width:side,height:side).clipShape(.rect(cornerRadius:10)).accessibilityHidden(true)
    }
}

struct StepFocusView:View {
    @Binding var plan:SortingPlan
    let photo:Data
    let move:SortMove
    let save:()->Void
    private var ordinal:Int { (plan.criteria.queue.firstIndex(of:move.id) ?? 0)+1 }
    var body:some View {
        VStack(alignment:.leading,spacing:18) {
            HStack {
                Text("桌面\(move.originalZone)").font(.headline)
                Spacer()
                Text("第 \(ordinal) / \(plan.criteria.queue.count) 步").font(.subheadline.monospacedDigit())
            }
            if let im=UIImage(data:photo) {
                Image(uiImage:im).resizable().scaledToFit().overlay {
                    GeometryReader { g in
                        let b=move.object.box
                        let width=g.size.width,height=g.size.height
                        let area=CGRect(x:b.minX*width,y:b.minY*height,width:b.width*width,height:b.height*height).insetBy(dx:-4,dy:-4)
                        Path { path in
                            path.addRect(CGRect(origin:.zero,size:g.size))
                            path.addRoundedRect(in:area,cornerSize:CGSize(width:9,height:9))
                        }.fill(.black.opacity(0.33),style:FillStyle(eoFill:true))
                        RoundedRectangle(cornerRadius:9).stroke(.orange,lineWidth:3)
                            .frame(width:area.width,height:area.height).position(x:area.midX,y:area.midY)
                        Text(move.object.name).font(.caption.bold()).padding(6).background(.orange,in:.capsule).foregroundStyle(NestStyle.onAccent)
                            .position(x:min(width-45,max(45,area.midX)),y:area.minY>36 ? area.minY-17:min(height-15,area.maxY+17))
                    }
                }.clipShape(.rect(cornerRadius:22)).accessibilityLabel("原照片，当前物品在\(move.originalZone)")
            }
            VStack(alignment:.leading,spacing:14) {
                Text("把\(move.object.name)放到\(move.target)").font(.title3.bold())
                if let reason=move.reason { Text(reason).font(.subheadline).foregroundStyle(.secondary) }
                Text(plan.instruction(move)).font(.body).fixedSize(horizontal:false,vertical:true)
                HStack(spacing:16) {
                    Spacer()
                    ItemCutout(data:photo,move:move,side:66)
                    Image(systemName:"arrow.right").foregroundStyle(.orange).font(.title3.bold())
                    ZStack {
                        if move.target.contains("抽屉") {
                            VStack(spacing:3) {
                                ForEach(["上抽屉","下抽屉"],id:\.self) { z in
                                    Text(z).font(.caption).frame(width:116,height:28)
                                        .background(z==move.target ? Color.orange.opacity(0.55):Color.gray.opacity(0.12),in:.rect(cornerRadius:5))
                                }
                            }
                        } else {
                            RoundedRectangle(cornerRadius:10).fill(Color.brown.opacity(0.23))
                            let x=move.point?.x ?? (move.target=="左侧" ? 0.18:move.target=="右侧" ? 0.82:0.5)
                            let y=move.point?.y ?? 0.5
                            Image(systemName:"scope").foregroundStyle(.orange).font(.title2.bold()).offset(x:(x-0.5)*110,y:(y-0.5)*54)
                        }
                    }.frame(width:122,height:70)
                    Spacer()
                }.padding(.vertical,9).background(.brown.opacity(0.06),in:.rect(cornerRadius:16))
            }.padding(18).background(.background,in:.rect(cornerRadius:22))
            HStack {
                Menu("换位置") {
                    ForEach(SortingPlan.zones,id:\.self) { z in
                        Button(z) { retarget(z) }
                    }
                    Button("别动这件") {
                        if let i=plan.moves.firstIndex(where:{$0.id==move.id}) {
                            plan.moves[i].locked=true;plan.moves[i].point=nil;plan.moves[i].target=move.originalZone
                            plan.edit();save()
                        }
                    }
                }
                Spacer()
                Button("稍后再做") { plan.criteria.skipped.insert(move.id);save() }.accessibilityIdentifier("guide-skip")
            }
            if move.target.contains("抽屉") {
                Button("抽屉放不下，改放桌面") {
                    plan.reviewDrawer(nil,space:false)
                    plan.arrange();save()
                }
            }
        }
    }
    private func retarget(_ zone:String) {
        plan.setManualPosition(move.id,zone:zone);save()
    }
}


struct ComparisonPhoto:View {
    let before:Data
    let after:Data?
    @State private var fraction:CGFloat=0.5
    var body:some View {
        if let original=UIImage(data:before) {
            let result=after.flatMap {UIImage(data:$0)}
            Image(uiImage:original).resizable().scaledToFit()
                .overlay {
                    GeometryReader { g in
                        if let result {
                            Image(uiImage:result).resizable().scaledToFill()
                                .frame(width:g.size.width,height:g.size.height).clipped()
                                .mask(alignment:.trailing) {Rectangle().frame(width:g.size.width*(1-fraction))}
                            Rectangle().fill(.white).frame(width:2).offset(x:g.size.width*fraction)
                        }
                        HStack {
                            Text("整理前")
                            Spacer()
                            if result != nil {Text("完成照")}
                        }.font(.caption.bold()).padding(10).background(.black.opacity(0.35)).foregroundStyle(.white)
                    }
                }.clipShape(.rect(cornerRadius:20))
            if result != nil { Slider(value:$fraction,in:0...1).accessibilityLabel("前后照片分界线") }
            else {Text("从相近角度拍下现在的桌面，和原图比一比。").font(.callout)}
        }
    }
}
