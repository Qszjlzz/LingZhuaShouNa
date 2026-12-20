import Foundation
import CoreGraphics

struct LayoutHint:Identifiable, Codable {
    var id:String { name }
    var name:String
    var zone:String
    var area:CGRect
    var enabled=false
}

struct DeskReference:Codable {
    var index:Int
    var scene:String
    var hints:[LayoutHint]
    var side:String?
    var note:String?

    init(scan:ScanEvidence,index:Int) {
        self.index=index
        scene=scan.scene
        hints=[]
        guard scan.scene=="书桌" else {return}
        let visible=scan.objects.filter {
            $0.score >= 0.48 && $0.box.width<0.68 &&
            !SortingPlan.fixed.contains($0.name) &&
            !["杂物","椅子","桌子","待确认物品","电视柜","水瓶","杯子","悬挂衣物"].contains($0.name)
        }
        let groups=Dictionary(grouping:visible,by:\.name)
        for name in groups.keys.sorted() {
            guard let objects=groups[name] else {continue}
            let bounds=objects.reduce(CGRect.null) { $0.union($1.box) }
            let left=objects.allSatisfy { $0.box.midX<0.38 }
            let right=objects.allSatisfy { $0.box.midX>0.62 }
            guard left || right else {continue}
            hints.append(LayoutHint(name:name,zone:left ? "左侧":"右侧",area:bounds))
        }
    }
    func position(for name:String)->String? {
        hints.first { $0.enabled && $0.name==name }?.zone ?? side
    }
    var summary:String {
        var choices=hints.filter(\.enabled).map { "\($0.name)放\($0.zone)" }
        if let side {choices.append("其他物品集中在\(side)")}
        return choices.joined(separator:"，")
    }
}

// Only the final, confirmed choice is retained for a given desk and name.
struct DeskHabit:Codable,Equatable {
    let deskID:UUID
    let name:String
    let zone:String
    static func key(_ name:String)->String {
        name.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
    }
}

struct DeskMemory:Codable {
    private(set) var entries=[DeskHabit]()
    func on(_ id:UUID?)->[DeskHabit] { entries.filter { $0.deskID==id } }
    mutating func forget(_ id:UUID,name:String) {
        entries.removeAll { $0.deskID==id && DeskHabit.key($0.name)==DeskHabit.key(name) }
    }
    mutating func remember(_ move:SortMove,on id:UUID) {
        guard move.placed,move.itemID != nil,!move.pendingName,!move.drink,!move.locked,
              SortingPlan.zones.contains(move.target) else {return}
        forget(id,name:move.object.name)
        entries.append(DeskHabit(deskID:id,name:move.object.name,zone:move.target))
    }
}

extension SortingPlan {
    var previewReference:String? {
        guard let reference,!reference.summary.isEmpty else { return nil }
        let conflicts=moves.compactMap { move -> String? in
            guard !move.pendingName,!move.placed,!move.locked,!move.drink,
                  let requested=reference.position(for:move.object.name),requested != move.target else {return nil}
            let origin=move.manual==true ? "按你的调整" : move.useOften ? "方便常用" :
                move.reason=="沿用这张桌子上记住的位置" ? "按记住的习惯" : "按本次偏好"
            return "参考图选了\(requested)，\(move.object.name)\(origin)放\(move.target)"
        }
        if let first=conflicts.first { return first }
        return "参考收藏 · "+reference.summary
    }

    func preferredLocation(for m:SortMove,style:GuideSettings) -> (zone:String,reason:String)? {
        guard !m.pendingName,!m.placed,!m.locked,!m.drink else {return nil}
        if m.useOften {return (style.hand,"每天用，留在惯用手一侧")}
        if useSavedHabits != false,let id=furnitureID,let habit=deskHabits?.first(where:{
            $0.deskID==id && DeskHabit.key($0.name)==DeskHabit.key(m.object.name)
        }), Self.zones.contains(habit.zone),
           !habit.zone.contains("抽屉") || habit.zone==usableDrawer {
            return (habit.zone,"沿用这张桌子上记住的位置")
        }
        if style.preserve && m.originalZone != "中间" {return (m.originalZone,"保留原来的一侧")}
        if let zone=reference?.position(for:m.object.name),["左侧","右侧"].contains(zone) {
            return (zone,"按你选的收藏摆法")
        }
        return nil
    }

    mutating func setManualPosition(_ id:UUID,zone:String,point:CGPoint?=nil) {
        guard let i=moves.firstIndex(where:{$0.id==id && !$0.placed && !$0.locked}),
              Self.zones.contains(zone) else {return}
        moves[i].target=zone
        moves[i].point=point
        moves[i].manual=true
        moves[i].reason="你调整的位置"
        edit()
    }
}
