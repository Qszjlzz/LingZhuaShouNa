import Foundation

struct Finding: Identifiable {
    var id: String { title+reason }
    var title: String
    var reason: String
    var action: String
    var rect: CGRect
}

struct SortMove: Codable, Identifiable {
    var object: Sighting
    var id: UUID { object.id }
    var target: String
    var locked = false
    var itemID: UUID?
    var placed = false
    var sticker: Data?
    var point: CGPoint?
    var reason:String?
    var manual:Bool?
    var frequent: Bool?
    var useOften: Bool { frequent == true }
    var pendingName: Bool { object.name == "待确认物品" || object.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }
    var drink: Bool { ["杯子","水瓶"].contains(object.name) }
    var originalZone: String {
        object.box.midX < 0.34 ? "左侧" : object.box.midX > 0.66 ? "右侧" : "中间"
    }
}

struct SortingPlan: Codable {
    var evidence: ScanEvidence
    var moves: [SortMove]
    var furnitureID: UUID?
    var referenceID: UUID?
    var reference:DeskReference?
    var useSavedHabits:Bool?
    // Refreshed from the current home on open, never copied into photo backups.
    var deskHabits:[DeskHabit]?
    var guide: GuideSettings?
    var afterPhoto: Data?
    var preference = "中间留白"
    var budget = 10
    var revision = 1
    var rendered: Data?
    var supplement: Data?
    var supplementSummary: String?
    var checkedDrawer: String?
    var hasSpace: Bool?
    var usableDrawer: String? {
        guard furnitureID != nil, hasSpace == true, let checkedDrawer,
              ["上抽屉","下抽屉"].contains(checkedDrawer) else { return nil }
        return checkedDrawer
    }
    mutating func reviewDrawer(_ zone:String?, space:Bool?) {
        checkedDrawer=zone
        hasSpace=space
        for i in moves.indices where !moves[i].placed && moves[i].target.contains("抽屉") && moves[i].target != usableDrawer {
            moves[i].target=moves[i].originalZone
            moves[i].manual=nil; moves[i].reason=nil
            moves[i].point=nil
        }
        edit()
    }
    var enhancement: String?
    var dismissed = Set<String>()
    static let zones = ["左侧","中间","右侧","上抽屉","下抽屉"]
    static let fixed: Set<String> = ["显示屏","笔记本电脑","键盘"]
    init(evidence: ScanEvidence) {
        self.evidence = evidence
        moves = evidence.objects.filter { !["椅子","桌子","电视柜"].contains($0.name) }.map { object in
            let keep = Self.fixed.contains(object.name)
            var m = SortMove(object:object,target:"",locked:keep)
            m.target = keep ? m.originalZone : (object.box.midX < 0.5 ? "左侧" : "右侧")
            return m
        }
        arrange()
    }

    mutating func edit() {
        revision += 1
        rendered = nil
        enhancement = nil
    }

    mutating func arrange() {
        edit()
        if let guide { personalize(guide);return }
        for i in moves.indices where !moves[i].locked && !moves[i].placed {
            let book = ["书本","笔","剪刀"].contains(moves[i].object.name)
            let name = moves[i].object.name
            moves[i].point = nil
            if name == "待确认物品" {
                moves[i].target=moves[i].originalZone
                continue
            }
            let right = preference.contains("靠右") || preference.contains("放右")
            var zone = (book != right) ? "左侧" : "右侧"
            if preference.contains("左侧留白") { zone="右侧" }
            if preference.contains("右侧留白") { zone="左侧" }
            if ["杯子","水瓶"].contains(name) {
                let devices=moves.filter { Self.fixed.contains($0.object.name) }
                if let x=devices.map({$0.object.box.midX}).min(by:{abs($0-0.5)>abs($1-0.5)}) {
                    zone=x<0.5 ? "右侧":"左侧"
                }
            }
            if (preference.contains("抽屉") || preference.contains("清爽留白")),
               let drawer=usableDrawer, ["剪刀","笔","耳机","遥控器","线缆","眼镜"].contains(name) {
                zone=drawer
            }
            moves[i].target=zone
        }
    }

    var findings: [Finding] {
        var result = [Finding]()
        let objects = moves.filter { !$0.placed && $0.object.name != "待确认物品" }.map(\.object)
        let center = CGRect(x:0.29,y:0.37,width:0.42,height:0.51)
        let central = objects.filter { !Self.fixed.contains($0.name) && center.contains(CGPoint(x:$0.box.midX,y:$0.box.midY)) && $0.box.width < 0.65 }
        func area(_ group:[Sighting]) -> CGRect { group.reduce(CGRect.null) { $0.union($1.box) } }
        if evidence.scene == "书桌", !central.isEmpty {
            let names = Set(central.map(\.name)).sorted().prefix(3).joined(separator:"、")
            result.append(Finding(title:"给桌面中间留点空",reason:"\(names)占到了桌面中间，摊开本子时可能需要挪动。",action:"先把暂时不用的移到两侧，留出一整块书写区。",rect:area(central).intersection(center)))
        }
        for name in ["杯子","水瓶","书本","笔","手机","线缆"] {
            let group = objects.filter { $0.name == name }
            let bounds = area(group)
            if ["杯子","水瓶"].contains(name), let drink=group.first(where: { cup in
                objects.contains { Self.fixed.contains($0.name) && $0.box.insetBy(dx:-0.09,dy:-0.06).intersects(cup.box) }
            }), let device = objects.first(where: { Self.fixed.contains($0.name) && $0.box.insetBy(dx:-0.09,dy:-0.06).intersects(drink.box) }) {
                result.append(Finding(title:"饮品和设备靠得近",reason:"画面中\(name)紧邻\(device.name)，拿取时容易碰倒。",action:"先将饮品移到远离设备的平稳位置。",rect:drink.box))
            }
            if group.count >= 2 && bounds.width > 0.36 {
                result.append(Finding(title:"\(name)分散在几处",reason:"同类物品横跨画面，拿取时要来回找。",action:"先留下一件常用的，其余集中放到同一处。",rect:bounds))
            }
        }
        let crowd = objects.filter { a in objects.filter { b in a.box.insetBy(dx:-0.04,dy:-0.04).intersects(b.box) }.count >= 3 }
        if !crowd.isEmpty {
            result.append(Finding(title:"几件物品挤在一起",reason:"照片里的物品轮廓靠得很近，后面的东西可能不容易拿到。",action:"从最外侧开始，先分开常用和备用物品。",rect:area(crowd)))
        }
        if evidence.scene=="书桌",result.isEmpty,let loose=objects.first(where:{["笔","剪刀","眼镜","线缆","遥控器"].contains($0.name)}) {
            result.append(Finding(title:"先收好这件小物",reason:"照片里有一件可能是\(loose.name)的小物，如果不用了，散放在桌上容易被其他东西盖住。",action:"常用就放在顺手的一侧，暂时不用可以先检查抽屉。",rect:loose.box))
        }
        return Array(result.filter { !dismissed.contains($0.id) && !dismissed.contains($0.title) }.prefix(3))
    }

    var steps: [SortMove] { moves.filter { !$0.locked && !$0.placed && $0.object.name != "待确认物品" && !$0.object.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }.sorted { $0.object.box.midY > $1.object.box.midY } }
    var layout: String {
        moves.enumerated().map { i,m in
            let xy = m.point.map { "(\(Int($0.x*100))%,\(Int($0.y*100))%)" } ?? ""
            return "\(i+1).\(m.object.name) 原图中心(\(Int(m.object.box.midX*100))%,\(Int(m.object.box.midY*100))%) → \(m.locked || m.object.name == "待确认物品" ? "原位不动" : m.target + xy)"
        }.joined(separator:"\n")
    }
}


enum TidyGoal: String, Codable, CaseIterable {
    case space = "留出书写区"
    case reach = "常用放手边"
    case display = "集中陈列"

    var reason:String {
        switch self {
        case .space: "中间留给摊开的书和本子，备用小件优先入抽屉。"
        case .reach: "每天拿的放在惯用手一侧，其他物品归到另一侧。"
        case .display: "把喜欢的物件沿桌后排开，前面留给正在做的事。"
        }
    }
}

struct GuideSettings: Codable {
    var goal:TidyGoal = .space
    var leftHand = false
    var preserve = false
    var wish = ""
    var running = false
    var queue = [UUID]()
    var skipped = Set<UUID>()
    var hand:String { leftHand ? "左侧":"右侧" }
    var other:String { leftHand ? "右侧":"左侧" }

    mutating func interpret(_ text:String) {
        if text.contains("左手") { leftHand=true }
        if text.contains("右手") { leftHand=false }
        if text.contains("习惯") || text.contains("微调") { preserve=true }
        if ["陈列","展示","摆件"].contains(where:text.contains) { goal = .display }
        else if ["留白","写字","空出","抽屉","学习"].contains(where:text.contains) { goal = .space }
        else if ["顺手","手边","常用"].contains(where:text.contains) { goal = .reach }
    }
}

extension SortingPlan {
    var criteria:GuideSettings {
        get { guide ?? GuideSettings() }
        set { guide=newValue }
    }
    var smallNames:Set<String> { ["剪刀","笔","耳机","遥控器","线缆","眼镜","鼠标","充电器"] }
    var candidateSteps:[SortMove] {
        let available = steps.filter { !criteria.skipped.contains($0.id) }
        return available.sorted { a,b in
            func rank(_ m:SortMove)->Int {
                if m.drink { return 0 }
                if m.originalZone=="中间" { return 1 }
                if m.target.contains("抽屉") { return 2 }
                return m.originalZone=="左侧" ? 3:4
            }
            return rank(a)<rank(b)
        }
    }
    var nextBatch:[SortMove] { Array(candidateSteps.prefix(max(1,budget/2))) }
    var currentMove:SortMove? {
        for id in criteria.queue where !criteria.skipped.contains(id) {
            if let m=moves.first(where:{$0.id==id && !$0.locked && !$0.placed && !$0.pendingName}) {return m}
        }
        return nil
    }
    mutating func beginRound() {
        let ids=nextBatch.map(\.id)
        criteria.queue=ids
        criteria.running=true
    }
    mutating func personalize(_ style:GuideSettings) {
        var counts=[String:Int]()
        let devices=moves.filter { $0.locked && Self.fixed.contains($0.object.name) }
        for i in moves.indices where !moves[i].placed && !moves[i].locked {
            let m=moves[i]
            if m.manual==true {continue}
            moves[i].reason=nil
            var zone=style.other
            if m.pendingName { moves[i].point=nil; moves[i].target=m.originalZone;continue }
            if m.drink {
                let left=devices.filter{$0.object.box.midX<0.5}.count
                zone=devices.isEmpty ? style.other : left>devices.count-left ? "右侧":"左侧"
            } else if let choice=preferredLocation(for:m,style:style) {
                zone=choice.zone
                moves[i].reason=choice.reason
            } else if style.goal == .space,let drawer=usableDrawer,smallNames.contains(m.object.name) {
                zone=drawer
            } else if style.goal == .reach {
                zone=smallNames.contains(m.object.name) ? style.hand:style.other
            } else if style.goal == .display {
                zone=style.other
            } else {
                zone=["书本","纸张","文件"].contains(m.object.name) ? style.other:style.hand
            }
            moves[i].target=zone
            guard !zone.contains("抽屉") else { moves[i].point=nil;continue }
            let index=counts[zone,default:0]
            counts[zone]=index+1
            let cx:CGFloat=zone=="左侧" ? 0.17:zone=="中间" ? 0.5:0.83
            let row=CGFloat(index/2)*0.21
            let near=m.useOften || (style.goal == .reach && zone==style.hand)
            let cy:CGFloat=near ? max(0.25,0.82-row):min(0.85,0.26+row)
            moves[i].point=CGPoint(x:cx+(index%2==0 ? -0.075:0.075),y:cy)
        }
    }
    func instruction(_ m:SortMove)->String {
        let name=m.object.name
        if m.drink { return "拿稳\(name)，放在远离插座和电脑的平处，别挨着桌沿。伸手拿时试试会不会碰到设备。" }
        if m.target.contains("抽屉") {
            return "拉开\(m.target)，先比一下空位，把\(name)和同类放在一起。轻推抽屉，确认能关上再记录。"
        }
        if m.target=="中间" { return "把\(name)放到选好的位置。试着做一次平时的动作，确认不会挡手。" }
        if (m.useOften && m.target==criteria.hand) || (criteria.goal == .reach && m.target==criteria.hand) {
            return "坐回平常的位置，把\(name)放在伸手能拿到的地方。试拿一次，手臂不用跨过键盘就合适。"
        }
        if criteria.goal == .display {
            return "把\(name)沿桌后放好，和旁边的物品对齐。坐下看一眼，别挡住屏幕和光线。"
        }
        if name.contains("线") { return "让线沿桌后绕到\(m.target)，预留接头的活动长度，试着移动设备看看会不会拉紧。" }
        return "把\(name)靠\(m.target)放好，摊开常用的本子试试。能翻页、不压住其他物品就可以了。"
    }
}
