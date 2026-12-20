import SwiftUI

/// A playful shared map. Only the selected person's corner becomes editable.
struct SceneMapView: View {
    let configuration: SceneConfiguration
    var interactive: Bool = true
    let onSelect: (Int) -> Void

    var body: some View {
        VStack(spacing: 16) {
            if !interactive {
                ConfiguredModel(scene: configuration)
                    .frame(maxWidth: .infinity)
                    .frame(height: configuration.kind == .dorm ? 314 : 210)
                    .accessibilityHidden(true)
                if configuration.kind == .dorm {
                    Label(configuration.bedPosition, systemImage: "bed.double.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(NestStyle.actionTint)
                        .padding(.vertical, 10).padding(.horizontal, 14)
                        .background(NestStyle.leaf, in: Capsule())
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(configuration.spotTitle(for: configuration.selectedSpot))
                        .accessibilityValue("我的位置")
                } else if configuration.workspaceStyle == .single {
                    Text(configuration.spotTitle(for: configuration.selectedSpot))
                        .font(.headline).foregroundStyle(NestStyle.ink)
                        .accessibilityValue("我的位置")
                } else {
                    workspaceMap
                }
            } else {
                window
                if configuration.kind == .dorm { dormMap }
                else { workspaceMap }
                Label("门口", systemImage: "door.left.hand.open")
                    .font(.system(.caption2, design: .rounded))
                    .foregroundStyle(NestStyle.muted)
                    .accessibilityHidden(true)
            }
        }
        .padding(20)
        .background(NestStyle.paper, in: RoundedRectangle(cornerRadius: 30))
        .overlay {
            RoundedRectangle(cornerRadius: 30)
                .strokeBorder(NestStyle.accent.opacity(0.13), lineWidth: 3)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(configuration.kind == .dorm ? "宿舍床位地图" : "工位地图")
        .accessibilityIdentifier("scene-map")
    }

    private var window: some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 4).fill(NestStyle.teal.opacity(0.22)).frame(width: 30, height: 9)
            Text("窗边").font(.system(.caption2, design: .rounded)).foregroundStyle(NestStyle.muted)
            RoundedRectangle(cornerRadius: 4).fill(NestStyle.teal.opacity(0.22)).frame(width: 30, height: 9)
        }
        .accessibilityHidden(true)
    }

    private var dormMap: some View {
        let frames = Array(1...configuration.bedFrameCount)
        // Odd frames are on the left. Both sides run from the entrance up to the window.
        return HStack(alignment: .top, spacing: 24) {
            dormColumn(frames.filter { !$0.isMultiple(of: 2) }.reversed())
            dormColumn(frames.filter { $0.isMultiple(of: 2) }.reversed())
        }
    }

    private func dormColumn(_ frames: [Int]) -> some View {
        VStack(spacing: 12) {
            ForEach(frames, id: \.self) { frame in
                if configuration.bedStyle == .bunk {
                    bunkFrame(frame)
                } else {
                    spotControl(frame) {
                        DormMapBed(
                            number: frame, style: configuration.bedStyle,
                            selected: configuration.selectedSpot == frame
                        )
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    private func bunkFrame(_ frame: Int) -> some View {
        VStack(spacing: 4) {
            Text("\(frame)号床架")
                .font(.system(.caption2, design: .rounded, weight: .medium))
                .foregroundStyle(NestStyle.muted)
                .accessibilityHidden(true)
            spotControl(frame * 2 - 1) { bunkSpot(frame * 2 - 1, title: "上铺") }
            spotControl(frame * 2) { bunkSpot(frame * 2, title: "下铺") }
        }
        .padding(7)
        .background(NestStyle.accent.opacity(0.05), in: RoundedRectangle(cornerRadius: 18))
    }

    private func bunkSpot(_ spot: Int, title: String) -> some View {
        let selected = configuration.selectedSpot == spot
        return HStack(spacing: 6) {
            Image(systemName: "bed.double.fill").imageScale(.small)
            Text(title).font(.system(.caption, design: .rounded, weight: .semibold))
            if selected { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)) }
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .foregroundStyle(selected ? NestStyle.accent : NestStyle.muted)
        .background(selected ? NestStyle.accent.opacity(0.16) : NestStyle.canvas, in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(selected ? NestStyle.accent : .clear, lineWidth: 2)
        }
    }

    private var workspaceMap: some View {
        let columns = configuration.workspaceStyle == .sharedSix ? 3 : (configuration.workspaceStyle == .single ? 1 : 2)
        return VStack(spacing: 10) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 9), count: columns), spacing: 16) {
                ForEach(Array(1...configuration.spotCount), id: \.self) { spot in
                    spotControl(spot) {
                        WorkspaceMapSeat(number: spot, selected: configuration.selectedSpot == spot)
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: configuration.workspaceStyle == .single ? 170 : .infinity)
            .background(NestStyle.accent.opacity(0.055), in: RoundedRectangle(cornerRadius: 23))
            Text(interactive ? (configuration.workspaceStyle == .single ? "自己的小角落" : "共用桌面，选好你的位置") : "我的位置 · " + configuration.spotTitle(for: configuration.selectedSpot))
                .font(.system(.caption2, design: .rounded))
                .foregroundStyle(NestStyle.muted)
        }
    }

    @ViewBuilder
    private func spotControl<Content: View>(_ spot: Int, @ViewBuilder content: () -> Content) -> some View {
        if interactive {
            Button { onSelect(spot) } label: { content() }
                .buttonStyle(.plain)
                .accessibilityLabel(configuration.spotTitle(for: spot))
                .accessibilityHint("选择这里，布置自己的区域")
                .accessibilityAddTraits(configuration.selectedSpot == spot ? .isSelected : [])
                .accessibilityIdentifier("scene-spot-\(spot)")
        } else {
            content()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(configuration.spotTitle(for: spot))
                .accessibilityValue(configuration.selectedSpot == spot ? "我的位置" : "")
        }
    }
}

private struct DormMapBed: View {
    let number: Int
    let style: DormBedStyle
    let selected: Bool

    var body: some View {
        HStack(spacing: 8) {
            VStack(spacing: 5) {
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: 8).fill(NestStyle.accent.opacity(selected ? 0.22 : 0.10))
                    RoundedRectangle(cornerRadius: 4).fill(NestStyle.paper)
                        .frame(width: 23, height: 10).padding(.top, 5)
                }
                .frame(width: 42, height: style == .loftDesk ? 38 : 54)
                if style == .loftDesk {
                    HStack(spacing: 4) {
                        Image(systemName: "desktopcomputer").font(.system(size: 12))
                        RoundedRectangle(cornerRadius: 2).frame(width: 10, height: 3)
                    }
                    .foregroundStyle(NestStyle.accent.opacity(0.7))
                    .frame(height: 15)
                }
            }
            VStack(spacing: 4) {
                Text("\(number)").font(.system(.headline, design: .rounded, weight: .bold))
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 13))
            }
            .foregroundStyle(selected ? NestStyle.accent : NestStyle.muted)
        }
        .frame(maxWidth: .infinity, minHeight: 76)
        .padding(.horizontal, 6)
        .background(selected ? NestStyle.accent.opacity(0.10) : NestStyle.canvas, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(selected ? NestStyle.accent : .clear, lineWidth: 2)
        }
    }
}

private struct WorkspaceMapSeat: View {
    let number: Int
    let selected: Bool

    var body: some View {
        VStack(spacing: 7) {
            Image(systemName: "desktopcomputer")
                .font(.system(size: 23, weight: .light))
            HStack(spacing: 4) {
                Text("\(number)").font(.system(.subheadline, design: .rounded, weight: .bold))
                if selected { Image(systemName: "checkmark.circle.fill").font(.system(size: 12)) }
            }
        }
        .foregroundStyle(selected ? NestStyle.accent : NestStyle.muted)
        .frame(maxWidth: .infinity, minHeight: 76)
        .background(selected ? NestStyle.accent.opacity(0.14) : NestStyle.canvas, in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(selected ? NestStyle.accent : .clear, lineWidth: 2)
        }
    }
}
