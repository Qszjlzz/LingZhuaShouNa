import Foundation

enum DormBedStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case loftDesk, bunk, single

    var id: String { rawValue }
    var title: String {
        switch self {
        case .loftDesk: "上床下桌"
        case .bunk: "普通上下铺"
        case .single: "普通单人床"
        }
    }
}

enum WorkspaceStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case single, islandFour, sharedSix

    var id: String { rawValue }
    var title: String {
        switch self {
        case .single: "单人工位"
        case .islandFour: "四人岛"
        case .sharedSix: "六人长桌"
        }
    }

    var spotCount: Int {
        switch self {
        case .single: 1
        case .islandFour: 4
        case .sharedSix: 6
        }
    }
}

/// The shared map and the one personal spot the user is arranging.
/// Bunk spots identify people: odd numbers are upper bunks, even numbers lower.
struct SceneConfiguration: Codable, Equatable, Sendable {
    var kind: HabitatKind
    var dormCapacity: Int
    var bedStyle: DormBedStyle
    var selectedSpot: Int
    var workspaceStyle: WorkspaceStyle
    // Optional for layouts and backups created before desktop customization.
    var desktopShape: DesktopShape?
    var desktopScreen: DesktopScreen?

    init(
        kind: HabitatKind,
        dormCapacity: Int = 4,
        bedStyle: DormBedStyle = .loftDesk,
        selectedSpot: Int = 1,
        workspaceStyle: WorkspaceStyle = .islandFour,
        desktopShape: DesktopShape? = nil,
        desktopScreen: DesktopScreen? = nil
    ) {
        self.kind = kind
        self.dormCapacity = [4, 6, 8].contains(dormCapacity) ? dormCapacity : 4
        self.bedStyle = bedStyle
        self.workspaceStyle = workspaceStyle
        self.desktopShape = desktopShape
        self.desktopScreen = desktopScreen
        let count = kind == .workspace ? workspaceStyle.spotCount : self.dormCapacity
        self.selectedSpot = min(count, max(1, selectedSpot))
    }

    var spotCount: Int { kind == .workspace ? workspaceStyle.spotCount : dormCapacity }
    var bedFrameCount: Int { bedStyle == .bunk ? dormCapacity / 2 : dormCapacity }
    var isValid: Bool { [4, 6, 8].contains(dormCapacity) && (1...spotCount).contains(selectedSpot) }

    func spotTitle(for spot: Int) -> String {
        if kind == .workspace { return "\(spot)号工位" }
        if bedStyle == .bunk {
            return "\((spot + 1) / 2)号床架 · \(spot.isMultiple(of: 2) ? "下铺" : "上铺")"
        }
        return "\(spot)号床"
    }

    var summary: String {
        switch kind {
        case .dorm: "\(dormCapacity)人间 · \(bedStyle.title) · \(spotTitle(for: selectedSpot))"
        case .workspace: deskSummary
        case .home: "家庭房间"
        }
    }

    var focusTitle: String {
        switch kind {
        case .dorm: "\(spotTitle(for: selectedSpot))的小天地"
        case .workspace: "\(spotTitle(for: selectedSpot))的小天地"
        case .home: "我的家"
        }
    }
}

enum DesktopShape: String, Codable, CaseIterable, Sendable {
    case straight = "一字形", left = "左 L 形", right = "右 L 形", u = "U 形", curved = "弧形内凹", corner = "转角五边形"
}
enum DesktopScreen: String, Codable, CaseIterable, Sendable {
    case open = "开放", front = "前屏风", enclosed = "三面围挡"
}

extension SceneConfiguration {
    var deskSummary: String {
        let seat = "\(workspaceStyle.title) · \(spotTitle(for: selectedSpot))"
        guard let desktopShape else { return seat }
        let desk = desktopShape.rawValue + " · " + (desktopScreen ?? .open).rawValue
        return workspaceStyle == .single ? desk : desk + " · " + seat
    }
    var bedFrame: Int { bedStyle == .bunk ? (selectedSpot + 1) / 2 : selectedSpot }
    var bedPosition: String {
        let left = !bedFrame.isMultiple(of: 2)
        let row = (bedFrame - 1) / 2
        let rows = (bedFrameCount + (left ? 1 : 0)) / 2
        let zone = rows == 1 ? "整侧" : row == 0 ? "靠门" : row == rows - 1 ? "靠窗" : rows == 4 ? (row == 1 ? "中间偏门" : "中间偏窗") : "中间"
        return (left ? "左排 · " : "右排 · ") + zone + (bedStyle == .bunk ? (selectedSpot.isMultiple(of: 2) ? " · 下铺" : " · 上铺") : "")
    }
    var dormModel: String {
        let style = bedStyle == .bunk ? "bunk" : bedStyle == .single ? "single" : "loft"
        return "\(style)-\(dormCapacity)"
    }
    var workModel: String {
        let i = DesktopShape.allCases.firstIndex(of: desktopShape ?? .straight) ?? 0
        let j = DesktopScreen.allCases.firstIndex(of: desktopScreen ?? .open) ?? 0
        return "Work-\(i)-\(j)"
    }
    // Keep the chosen side, window or door preference and bunk when the capacity changes.
    func adjustedSpot(capacity: Int, style: DormBedStyle) -> Int {
        let frames = style == .bunk ? capacity / 2 : capacity
        let left = !bedFrame.isMultiple(of: 2)
        let oldRows = (bedFrameCount + (left ? 1 : 0)) / 2
        let newRows = (frames + (left ? 1 : 0)) / 2
        let row = (bedFrame - 1) / 2
        let target = row > 0 && row == oldRows - 1 ? newRows - 1 : min(newRows - 1, row)
        let index = 2 * target + (left ? 1 : 2)
        return style == .bunk ? index * 2 - (bedStyle == .bunk && selectedSpot.isMultiple(of: 2) ? 0 : 1) : index
    }
}
