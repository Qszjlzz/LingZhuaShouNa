import SwiftUI

enum NestStyle {
    // Shared with the warm miniature illustrations. Semantic colours adapt with the system.
    static let accent = adaptive(light: 0x60744e, dark: 0xbace9f)
    static let actionTint = adaptive(light: 0x4c633e, dark: 0xbccfa5)
    static let onAccent = adaptive(light: 0xfffef6, dark: 0x242d1e)
    static let ink = adaptive(light: 0x704b36, dark: 0xfff0dc)
    static let muted = adaptive(light: 0x785e4b, dark: 0xd7c2aa)
    static let canvas = adaptive(light: 0xf6f1eb, dark: 0x29251f)
    static let wash = adaptive(light: 0xf7f1e8, dark: 0x2d2821)
    static let paper = adaptive(light: 0xffffff, dark: 0x383229)
    static let moss = adaptive(light: 0x61754f, dark: 0xbccfa5)
    static let border = adaptive(light: 0xe7dbca, dark: 0x55493b)
    static let leaf = adaptive(light: 0xe5ecd8, dark: 0x444e37)
    static let sand = adaptive(light: 0xeee6d9, dark: 0x473e33)
    static let honey = adaptive(light: 0x87552a, dark: 0xf4c28b)
    static let violet = adaptive(light: 0x8155a0, dark: 0xd6b2ef)
    static let berry = adaptive(light: 0xa6465c, dark: 0xffb1c3)
    static let teal = adaptive(light: 0x377574, dark: 0x9cdace)
    static let gold = adaptive(light: 0x965d16, dark: 0xf2c77f)
    static let apricot = adaptive(light: 0xf9e1c9, dark: 0x66432d)
    static let cinnamon = adaptive(light: 0x843e18, dark: 0xffdaba)
    static let lilac = adaptive(light: 0xf0e5f8, dark: 0x503b60)
    static let sage = adaptive(light: 0xe2edda, dark: 0x374e38)
    static let roomText = adaptive(light: 0x80563e, dark: 0xf3ddc6)
    static let title = Font.system(.title2, design: .rounded, weight: .bold)
    static let wood = adaptive(light: 0xf5dab3, dark: 0x594739)
    static let woodEdge = adaptive(light: 0xd8ac83, dark: 0x7f664f)
    static let sky = adaptive(light: 0xffe0bf, dark: 0x414364)
    static let horizon = adaptive(light: 0xffead1, dark: 0x624e60)
    static let spaceLightingKey = NestLocal.key("nest.space.lighting")
    static let filterSelected = leaf
    static let filterSelectedText = actionTint
    static let actionFill = accent

    static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255,
                           blue: Double(hex & 255) / 255, alpha: 1)
        })
    }

    static func isSpaceDusk(_ setting: String, systemScheme: ColorScheme) -> Bool {
        setting == "dusk" || (setting == "system" && systemScheme == .dark)
    }
}

struct NestWarmBackdrop: View {
    var body: some View {
        LinearGradient(colors: [NestStyle.canvas, NestStyle.wash], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The light belongs to the model. Navigation, status and tab bars must
/// always share the user's theme, including daytime in a dark app.
struct SpaceModelLight: View {
    let isDusk: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let tint = isDusk ? Color(red: 0.35, green: 0.34, blue: 0.52) : Color(red: 1, green: 0.78, blue: 0.44)
        GeometryReader { geo in
            RadialGradient(colors: [tint.opacity(isDusk ? 0.22 : 0.13), .clear],
                           center: .center, startRadius: 0,
                           endRadius: max(1, min(geo.size.width, geo.size.height) * 0.50))
                .opacity(isDusk || scheme == .dark ? 1 : 0)
        }
        .accessibilityHidden(true).allowsHitTesting(false)
    }
}

/// Native Liquid Glass when built with a current SDK; old SDK builds only preview layout.
struct NestRoundButton: View {
    let symbol: String
    let label: String
    var prominent = false
    var size: CGFloat = 52
    let action: () -> Void

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            if prominent {
                button.buttonStyle(.glassProminent).buttonBorderShape(.circle).tint(NestStyle.accent)
            } else {
                button.buttonStyle(.glass).buttonBorderShape(.circle)
            }
        } else { previewButton }
        #else
        previewButton
        #endif
    }

    private var button: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size > 60 ? 25 : 19, weight: .bold, design: .rounded))
                .frame(width: size - 20, height: size - 20)
        }.accessibilityLabel(label).controlSize(.large)
    }

    private var previewButton: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size > 60 ? 25 : 19, weight: .bold, design: .rounded))
                .frame(width: size, height: size)
                .foregroundStyle(prominent ? .white : NestStyle.accent)
                .background(prominent ? NestStyle.accent : NestStyle.paper, in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.4), lineWidth: 2))
                .shadow(color: NestStyle.accent.opacity(0.12), radius: 12, y: 5)
        }.buttonStyle(.plain).accessibilityLabel(label)
    }
}

struct NestGlassGroup<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { GlassEffectContainer(spacing: 18) { content() } }
        else { content() }
        #else
        content()
        #endif
    }
}

extension View {
    @ViewBuilder func nestFloatingSurface() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { self.glassEffect(.regular, in: .rect(cornerRadius: 24)) }
        else { self.background(NestStyle.paper.opacity(0.94), in: RoundedRectangle(cornerRadius: 24)) }
        #else
        self.background(NestStyle.paper.opacity(0.94), in: RoundedRectangle(cornerRadius: 24))
        #endif
    }

    func nestPaperSurface(cornerRadius: CGFloat = 22) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return background { shape.fill(NestStyle.paper).shadow(color: NestStyle.ink.opacity(0.035), radius: 7, y: 3) }
    }

    func nestFormBackdrop() -> some View {
        scrollContentBackground(.hidden).background { NestWarmBackdrop() }.tint(NestStyle.actionTint)
    }
}

struct NestFilterPill: ButtonStyle {
    let selected: Bool
    var inset: CGFloat = 14

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.subheadline, design: .rounded, weight: .semibold))
            .padding(.horizontal, inset)
            .frame(minWidth: 44, minHeight: 44)
            .foregroundStyle(selected ? NestStyle.filterSelectedText : NestStyle.ink)
            .background(selected ? NestStyle.filterSelected : NestStyle.paper, in: Capsule())
            .opacity(configuration.isPressed ? 0.76 : 1)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Keep a complete row of short slot names on screen. Larger type and custom
/// names wrap onto new lines without reducing the size of the touch targets.
struct NestSlotLayout: Layout {
    var spacing: CGFloat = 6

    private func frames(in width: CGFloat, for subviews: Subviews) -> [CGRect] {
        var x: CGFloat = 0
        var y: CGFloat = 0
        var bottom: CGFloat = 0
        return subviews.map { view in
            var size = view.sizeThatFits(.unspecified)
            if size.width > width {
                size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            }
            if x > 0 && x + size.width > width {
                x = 0
                y = bottom + spacing
            }
            let frame = CGRect(origin: CGPoint(x: x, y: y), size: size)
            x = frame.maxX + spacing
            bottom = max(bottom, frame.maxY)
            return frame
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = frames(in: proposal.width ?? .infinity, for: subviews)
        return CGSize(width: rows.map(\.maxX).max() ?? 0, height: rows.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, rect) in zip(subviews, frames(in: bounds.width, for: subviews)) {
            view.place(at: CGPoint(x: bounds.minX + rect.minX, y: bounds.minY + rect.minY),
                       anchor: .topLeading, proposal: ProposedViewSize(rect.size))
        }
    }
}

struct NestLibraryEmptyState: View {
    let title: String
    let detail: String
    let symbol: String
    let actionTitle: String
    var embedded = false
    let action: () -> Void

    var body: some View {
        if embedded {
            contents(height: 460).fixedSize(horizontal: false, vertical: true)
        } else {
            GeometryReader { bounds in
                ScrollView { contents(height: bounds.size.height) }.scrollBounceBehavior(.basedOnSize)
            }
        }
    }

    private func contents(height: CGFloat) -> some View {
        VStack(spacing: 16) {
            ModelIllustration(name: symbol == "shippingbox" ? "Item-box" : symbol == "photo" ? "Item-headphones" : "Item-notebook")
                .frame(height: min(225, max(115, height * 0.31))).frame(maxWidth: .infinity)
                .padding(.top, embedded ? 6 : max(16, height * 0.12))
            Text(title).font(NestStyle.title).foregroundStyle(NestStyle.ink)
            Text(detail).font(.subheadline).foregroundStyle(NestStyle.muted)
            Button(actionTitle, action: action).buttonStyle(NestPrimaryButton()).padding(.top, 12)
        }.multilineTextAlignment(.center).padding(embedded ? 6 : 22).frame(maxWidth: 520).frame(maxWidth: .infinity)
    }
}

struct NestAssistantButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline)
            .foregroundStyle(NestStyle.cinnamon)
            .padding(.horizontal, 12).padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(NestStyle.apricot, in: Capsule())
            .opacity(enabled ? (configuration.isPressed ? 0.74 : 1) : 0.5)
    }
}

struct NestPrimaryButton: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .padding(.horizontal, 16).padding(.vertical, 11)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(NestStyle.onAccent)
            .background(NestStyle.actionFill, in: Capsule())
            .opacity(!isEnabled ? 0.45 : configuration.isPressed ? 0.80 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

typealias NestTactileButton = NestPrimaryButton

struct NestSecondaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 15)
            .frame(minHeight: 44)
            .foregroundStyle(NestStyle.ink)
            .background(NestStyle.paper, in: Capsule())
            .overlay { Capsule().strokeBorder(NestStyle.border, lineWidth: 1).allowsHitTesting(false) }
            .opacity(!isEnabled ? 0.46 : configuration.isPressed ? 0.76 : 1)
    }
}

/// Press feedback without a looping animation or a delayed action.
struct NestSpringButton: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.86 : 1)
            .animation(reduceMotion ? nil : .spring(duration: 0.25, bounce: 0.22), value: configuration.isPressed)
    }
}

struct SectionEyebrow: View {
    let text: String
    var body: some View {
        Text(text).font(.caption.weight(.medium)).tracking(2).foregroundStyle(NestStyle.accent)
    }
}

struct EnvironmentIllustration: View {
    let kind: HabitatKind
    @Environment(\.colorScheme) private var colorScheme
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            ZStack {
                RoundedRectangle(cornerRadius: 18).fill(NestStyle.accent.opacity(colorScheme == .dark ? 0.12 : 0.06))
                Path { p in
                    p.move(to: CGPoint(x: w * 0.14, y: h * 0.59))
                    p.addLine(to: CGPoint(x: w * 0.53, y: h * 0.36))
                    p.addLine(to: CGPoint(x: w * 0.89, y: h * 0.59))
                    p.addLine(to: CGPoint(x: w * 0.50, y: h * 0.83))
                    p.closeSubpath()
                }.fill(Color(red: 0.83, green: 0.72, blue: 0.57))
                Path { p in
                    p.move(to: CGPoint(x: w * 0.14, y: h * 0.59))
                    p.addLine(to: CGPoint(x: w * 0.14, y: h * 0.26))
                    p.addLine(to: CGPoint(x: w * 0.53, y: h * 0.05))
                    p.addLine(to: CGPoint(x: w * 0.89, y: h * 0.27))
                    p.addLine(to: CGPoint(x: w * 0.89, y: h * 0.59))
                    p.addLine(to: CGPoint(x: w * 0.53, y: h * 0.36))
                    p.closeSubpath()
                }.fill(Color(red: 0.87, green: 0.83, blue: 0.74))
                Image(systemName: kind.symbol)
                    .font(.system(size: min(w, h) * 0.27, weight: .light))
                    .foregroundStyle(Color(red: 0.51, green: 0.40, blue: 0.28))
                    .position(x: w * 0.52, y: h * 0.49)
                Circle().fill(NestStyle.moss.opacity(0.7)).frame(width: 15, height: 15)
                    .position(x: w * 0.76, y: h * 0.59)
            }
        }.accessibilityHidden(true)
    }
}
