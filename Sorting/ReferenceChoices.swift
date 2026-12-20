import SwiftUI

struct ReferenceChoices:View {
    @Binding var plan:SortingPlan
    let records:[InspirationRecord]
    let analyzing:Bool
    let choose:(UUID?,Int)->Void
    let save:()->Void
    private var selected:InspirationRecord? { records.first { $0.id==plan.referenceID } }
    @State private var gallery:[Data]=[]

    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            Menu {
                Button("不用参考图") { choose(nil,0) }
                ForEach(records) { f in Button(f.title) { choose(f.id,0) } }
            } label: {
                HStack {
                    Label(selected?.title ?? "参考一篇收藏",systemImage:"bookmark")
                        .lineLimit(2).multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName:"chevron.down")
                }.frame(minHeight:40)
            }
            if let record=selected {
                let index=plan.reference?.index ?? 0
                if gallery.indices.contains(index),let image=UIImage(data:gallery[index]) {
                    Image(uiImage:image).resizable().scaledToFit()
                        .overlay {
                            GeometryReader { g in
                                ForEach(plan.reference?.hints ?? []) { hint in
                                    let rect=hint.area
                                    RoundedRectangle(cornerRadius:6)
                                        .strokeBorder(hint.enabled ? Color.orange:Color.white,lineWidth:2.5)
                                        .frame(width:g.size.width*rect.width,height:g.size.height*rect.height)
                                        .position(x:g.size.width*rect.midX,y:g.size.height*rect.midY)
                                }
                            }
                        }.clipShape(.rect(cornerRadius:16)).frame(maxWidth:.infinity,maxHeight:210)
                }
                if gallery.count>1 {
                    ScrollView(.horizontal) {
                        HStack(spacing:10) {
                            ForEach(gallery.indices,id:\.self) { i in
                                Button {
                                    choose(record.id,i)
                                } label: {
                                    LibraryThumbnail(data:gallery[i],symbol:"photo")
                                        .overlay { if index==i { RoundedRectangle(cornerRadius:18).strokeBorder(.orange,lineWidth:3) } }
                                }.accessibilityLabel("参考第 \(i+1) 张").buttonStyle(.plain)
                            }
                        }
                    }
                }
                if analyzing { ProgressView("正在看这张图的摆法…") }
                else if let reference=plan.reference {
                    if let note=reference.note,!note.isEmpty {
                        Text(note).font(.subheadline).foregroundStyle(.secondary).lineLimit(3)
                        Button("用备注设置目标") { plan.criteria.interpret(note);save() }.font(.subheadline)
                    }
                    if !reference.hints.isEmpty {
                        Text("喜欢图里的哪一点？").font(.headline)
                        ForEach(reference.hints) { hint in
                            let matched=plan.moves.contains { $0.object.name==hint.name && !$0.locked && !$0.placed }
                            Button {
                                guard let i=plan.reference?.hints.firstIndex(where:{$0.id==hint.id}) else {return}
                                plan.reference?.hints[i].enabled.toggle()
                                plan.edit();save()
                            } label: {
                                HStack {
                                    Image(systemName:hint.enabled ? "checkmark.circle.fill":"circle")
                                    Text("\(hint.name)放\(hint.zone)")
                                    Spacer()
                                    if !matched { Text("本次没有可移动的同类").font(.caption) }
                                }.frame(minHeight:40)
                            }.disabled(!matched)
                        }
                    } else {
                        Text(record.imageData==nil ? "这篇收藏只有文字，可以手选摆法。" : "图里没看清明确的分区，你可以指定想留空的一侧。")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Picker("其他物品的摆法",selection:Binding(
                        get:{plan.reference?.side},
                        set:{plan.reference?.side=$0;plan.edit();save()}
                    )) {
                        Text("按目标").tag(String?.none)
                        Text("留空左边").tag(Optional("右侧"))
                        Text("留空右边").tag(Optional("左侧"))
                    }.pickerStyle(.segmented)
                    Text("留空偏好只调整其他可移动物品，优先照顾每天用的东西和记住的位置。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }.padding(14).background(.background,in:.rect(cornerRadius:18))
            .task(id:plan.referenceID) { gallery=selected?.images ?? [] }
    }
}

struct MemoryControls:View {
    @Binding var plan:SortingPlan
    let forget:(String)->Void
    let save:()->Void
    var body:some View {
        if let habits=plan.deskHabits,!habits.isEmpty {
            VStack(alignment:.leading,spacing:10) {
                Toggle("沿用这张桌子的习惯",isOn:Binding(
                    get:{plan.useSavedHabits != false},
                    set:{plan.useSavedHabits=$0;plan.arrange();save()}
                )).font(.headline)
                DisclosureGroup("记住的 \(habits.count) 个位置") {
                    ForEach(habits,id:\.name) { entry in
                        HStack {
                            Text("\(entry.name) · \(entry.zone)")
                            Spacer()
                            Button("忘记") { forget(entry.name) }
                        }.frame(minHeight:44)
                    }
                }
                if plan.useSavedHabits != false && habits.contains(where:{$0.zone.contains("抽屉") && plan.usableDrawer != $0.zone}) {
                    Text("记住的抽屉位置，需要先确认这次仍有空位。").font(.footnote)
                }
            }.padding(14).background(.background,in:.rect(cornerRadius:16))
        }
    }
}
