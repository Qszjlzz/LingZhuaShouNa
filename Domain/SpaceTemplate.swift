import Foundation

struct SpaceTemplate: Identifiable, Sendable {
    var id: String
    var title: String
    var subtitle: String
    var kind: HabitatKind
    var homeStyle: HomeStyle?
    var layout: HabitatLayout

    static func options(for kind: HabitatKind, style: HomeStyle) -> [SpaceTemplate] {
        catalog.filter { template in
            template.kind == kind && (kind != .home || template.homeStyle == style)
        }
    }

    private static let catalog: [SpaceTemplate] = {
        var templates: [SpaceTemplate] = []

        let dormFloor = FloorUnit(name: "生活区")
        templates.append(SpaceTemplate(
            id: "dorm.single", title: "一间宿舍", subtitle: "先把自己的生活空间安放好",
            kind: .dorm, homeStyle: nil,
            layout: HabitatLayout(rooms: [room("宿舍", .bedroom, dormFloor, 0, 0, 9, 7)], floors: [dormFloor])
        ))
        templates.append(SpaceTemplate(
            id: "dorm.ensuite", title: "带独立卫浴", subtitle: "宿舍和卫浴，各有自己的位置",
            kind: .dorm, homeStyle: nil,
            layout: HabitatLayout(rooms: [
                room("宿舍", .bedroom, dormFloor, 0, 0, 9, 7),
                room("卫生间", .bathroom, dormFloor, 9, 0, 3, 4)
            ], floors: [dormFloor])
        ))
        templates.append(blank(id: "dorm.blank", kind: .dorm, floors: [dormFloor]))

        let workFloor = FloorUnit(name: "工作区")
        templates.append(SpaceTemplate(
            id: "workspace.single", title: "我的工位", subtitle: "一个专注工作的小天地",
            kind: .workspace, homeStyle: nil,
            layout: HabitatLayout(rooms: [room("工位", .workspace, workFloor, 0, 0, 7, 5)], floors: [workFloor])
        ))
        templates.append(SpaceTemplate(
            id: "workspace.extended", title: "工位与周边", subtitle: "也给旁边的储物区域留个位置",
            kind: .workspace, homeStyle: nil,
            layout: HabitatLayout(rooms: [
                room("工位", .workspace, workFloor, 0, 0, 7, 5),
                room("周边区域", .custom, workFloor, 7, 0, 4, 5)
            ], floors: [workFloor])
        ))
        templates.append(blank(id: "workspace.blank", kind: .workspace, floors: [workFloor]))

        for style in [HomeStyle.apartment, .flat] {
            let floor = FloorUnit(name: "一层")
            let prefix = "home.\(style.rawValue)"
            templates.append(SpaceTemplate(
                id: "\(prefix).one-bedroom", title: "一室一厅", subtitle: "小小的家，也能安排得很舒服",
                kind: .home, homeStyle: style,
                layout: HabitatLayout(rooms: [
                    room("卧室", .bedroom, floor, 0, 0, 7, 7),
                    room("客厅", .living, floor, 7, 0, 8, 7),
                    room("厨房", .kitchen, floor, 7, 7, 5, 4),
                    room("卫生间", .bathroom, floor, 0, 7, 4, 4)
                ], floors: [floor])
            ))
            templates.append(SpaceTemplate(
                id: "\(prefix).two-bedroom", title: "两室一厅", subtitle: "保留熟悉的布局，房间随时可以调整",
                kind: .home, homeStyle: style,
                layout: HabitatLayout(rooms: [
                    room("主卧", .bedroom, floor, 0, 0, 7, 7),
                    room("次卧", .bedroom, floor, 7, 0, 6, 7),
                    room("客厅", .living, floor, 0, 7, 9, 7),
                    room("厨房", .kitchen, floor, 9, 7, 4, 4),
                    room("卫生间", .bathroom, floor, 9, 11, 4, 3)
                ], floors: [floor])
            ))
            templates.append(SpaceTemplate(
                id: "\(prefix).three-bedroom", title: "三室两厅", subtitle: "空间多一些，也可以一次只整理一间",
                kind: .home, homeStyle: style,
                layout: HabitatLayout(rooms: [
                    room("主卧", .bedroom, floor, 0, 0, 7, 7),
                    room("次卧", .bedroom, floor, 7, 0, 6, 7),
                    room("第三间卧室", .bedroom, floor, 13, 0, 6, 7),
                    room("客厅", .living, floor, 0, 7, 9, 7),
                    room("餐厅", .living, floor, 9, 7, 6, 7),
                    room("厨房", .kitchen, floor, 15, 7, 4, 4),
                    room("卫生间", .bathroom, floor, 15, 11, 4, 3)
                ], floors: [floor])
            ))
            templates.append(blank(id: "\(prefix).blank", kind: .home, style: style, floors: [floor]))
        }

        let lowerFloor = FloorUnit(name: "一层")
        let upperFloor = FloorUnit(name: "二层")
        templates.append(SpaceTemplate(
            id: "home.loft.basic", title: "上下两层", subtitle: "楼下生活，楼上休息，分别慢慢布置",
            kind: .home, homeStyle: .loft,
            layout: HabitatLayout(rooms: [
                room("客厅", .living, lowerFloor, 0, 0, 9, 8),
                room("厨房", .kitchen, lowerFloor, 9, 0, 4, 5),
                room("卫生间", .bathroom, lowerFloor, 9, 5, 4, 3),
                room("卧室", .bedroom, upperFloor, 0, 0, 9, 7)
            ], floors: [lowerFloor, upperFloor])
        ))
        templates.append(blank(
            id: "home.loft.blank", kind: .home, style: .loft,
            floors: [lowerFloor, upperFloor]
        ))
        return templates
    }()

    private static func room(
        _ name: String, _ kind: RoomKind, _ floor: FloorUnit,
        _ x: Int, _ y: Int, _ width: Int, _ depth: Int
    ) -> RoomUnit {
        RoomUnit(name: name, kind: kind, floorID: floor.id, x: x, y: y, width: width, depth: depth)
    }

    private static func blank(
        id: String, kind: HabitatKind, style: HomeStyle? = nil, floors: [FloorUnit]
    ) -> SpaceTemplate {
        SpaceTemplate(
            id: id, title: "从空白开始", subtitle: "先留一个位置，房间以后再慢慢添加",
            kind: kind, homeStyle: style, layout: HabitatLayout(rooms: [], floors: floors)
        )
    }
}
