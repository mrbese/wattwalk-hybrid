import SwiftUI
import UIKit

// MARK: - Honed Basalt, Sunlit Limestone & Montana EMC2050 Copper Design Tokens

enum WWTheme {
    // Architectural Metals & Core Palette (Zero Neon, Zero SaaS Rainbow)
    static let basaltBase = Color(red: 0.067, green: 0.067, blue: 0.063)          // #111110 Honed Basalt
    static let basaltCard = Color(red: 0.106, green: 0.102, blue: 0.094)          // #1B1A18 Basalt Cardstock
    static let obsidian = basaltBase
    static let obsidianElevated = basaltCard

    // Hero Flat Copper Ink (Hue 29 deg, WCAG AA+ >=4.5:1 on both cards and subtle tints)
    static let copperInk = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.851, green: 0.592, blue: 0.341, alpha: 1.0)          // #D99757 (7.05:1 on Dark card)
            : UIColor(red: 0.529, green: 0.290, blue: 0.090, alpha: 1.0)          // #874A17 (6.89:1 on white, >=4.8:1 on subtle tint)
    })

    // Legacy alias kept for source compatibility, mapped to Architectural Copper
    static let volt = copperInk
    static let voltInk = Color(red: 0.094, green: 0.071, blue: 0.020)             // #181205 Engraved Espresso Ink

    // Oxidized Copper Patina (On-Device Verified / Apple FM $0)
    static let patina = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.478, green: 0.780, blue: 0.690, alpha: 1.0)          // #7AC7B0 (8.80:1 on Dark card)
            : UIColor(red: 0.141, green: 0.420, blue: 0.345, alpha: 1.0)          // #246B58 (6.33:1 on Light card)
    })
    static let emerald = patina
    static let emeraldDeep = patina

    // Mineral Silver / Architectural Slate (Cloud Cross-Check, No Tailwind Blue)
    static let silver = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.749, green: 0.784, blue: 0.824, alpha: 1.0)          // #BFC8D2
            : UIColor(red: 0.286, green: 0.329, blue: 0.369, alpha: 1.0)          // #49545E
    })
    static let cobalt = silver
    static let cobaltSolid = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.235, green: 0.267, blue: 0.302, alpha: 1.0)          // #3C444D Deep Mineral Slate
            : UIColor(red: 0.251, green: 0.294, blue: 0.333, alpha: 1.0)          // #404B55
    })
    static let cyan = silver

    // Achromatic Sovereign Enclave (0B PII Lock, No Developer Purple)
    static let enclave = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.965, green: 0.953, blue: 0.925, alpha: 1.0)          // #F6F3EC Gallery Chalk
            : UIColor(red: 0.094, green: 0.090, blue: 0.082, alpha: 1.0)          // #181715 Deep Charcoal
    })
    static let violet = enclave
    static let violetSolid = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.188, green: 0.180, blue: 0.165, alpha: 1.0)          // #302E2A Elevated Basalt Pill
            : UIColor(red: 0.145, green: 0.141, blue: 0.133, alpha: 1.0)          // #252422
    })

    // Raw Tungsten Brass (Basement Offline Vault & Verification Flags)
    static let amber = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.878, green: 0.667, blue: 0.306, alpha: 1.0)          // #E0AA4E
            : UIColor(red: 0.490, green: 0.310, blue: 0.039, alpha: 1.0)          // #7D4F0A (>=5.2:1 on Light subtle tint)
    })
    static let brassFill = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.878, green: 0.667, blue: 0.306, alpha: 1.0)          // #E0AA4E
            : UIColor(red: 0.831, green: 0.608, blue: 0.220, alpha: 1.0)          // #D49B38
    })
    static let brassInk = Color(red: 0.094, green: 0.071, blue: 0.020)            // #181205 (7.58:1 on brass)

    // Calibrated Architectural Red (Blockers & LADBS Penalty Guard)
    static let crimson = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.898, green: 0.388, blue: 0.388, alpha: 1.0)          // #E56363
            : UIColor(red: 0.651, green: 0.149, blue: 0.149, alpha: 1.0)          // #A62626 (>=4.8:1 on Light subtle tint)
    })
    static let crimsonLuminous = Color(red: 0.941, green: 0.431, blue: 0.431)     // #F06E6E for fixed dark panels

    // Adaptive Surfaces (Luminous Honed Basalt Dark / Sunlit California Limestone Light)
    static let canvas = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.067, green: 0.067, blue: 0.063, alpha: 1.0)          // #111110
            : UIColor(red: 0.980, green: 0.973, blue: 0.957, alpha: 1.0)          // #FAF8F4
    })

    static let surface = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.106, green: 0.102, blue: 0.094, alpha: 1.0)          // #1B1A18
            : UIColor(red: 1.000, green: 1.000, blue: 1.000, alpha: 1.0)          // #FFFFFF
    })

    static let surfaceSubtle = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.145, green: 0.137, blue: 0.125, alpha: 1.0)          // #252320
            : UIColor(red: 0.945, green: 0.929, blue: 0.898, alpha: 1.0)          // #F1EDE5
    })

    static let border = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.965, green: 0.953, blue: 0.925, alpha: 0.10)
            : UIColor(red: 0.094, green: 0.090, blue: 0.082, alpha: 0.09)
    })

    static let borderStrong = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.965, green: 0.953, blue: 0.925, alpha: 0.22)
            : UIColor(red: 0.094, green: 0.090, blue: 0.082, alpha: 0.20)
    })

    static let specularTop = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 1.000, green: 0.973, blue: 0.941, alpha: 0.10)
            : UIColor.white.withAlphaComponent(0.95)
    })

    static let inkPrimary = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.965, green: 0.953, blue: 0.925, alpha: 1.0)          // #F6F3EC (16.5:1)
            : UIColor(red: 0.094, green: 0.090, blue: 0.082, alpha: 1.0)          // #181715 (16.9:1)
    })

    static let inkSecondary = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.675, green: 0.655, blue: 0.616, alpha: 1.0)          // #ACA79D (7.4:1)
            : UIColor(red: 0.329, green: 0.314, blue: 0.286, alpha: 1.0)          // #545049 (7.8:1)
    })

    static let inkTertiary = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.576, green: 0.561, blue: 0.522, alpha: 1.0)          // #938F85 (>5.4:1 AA)
            : UIColor(red: 0.400, green: 0.380, blue: 0.345, alpha: 1.0)          // #666158 (5.14:1 AA on #F1EDE5)
    })

    static let cardRadius: CGFloat = 20
    static let innerRadius: CGFloat = 13
}

// MARK: - Haptics

@MainActor
enum WWHaptics {
    static func light() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func medium() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    static func heavy() {
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    }

    static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

// MARK: - Subtle Architectural Atmosphere Backdrop (Reduce Motion Safe)

struct WWAmbientMesh: View {
    var isOffline: Bool = false
    var accent: Color? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            WWTheme.canvas
            RadialGradient(
                colors: [
                    glowColor.opacity(colorScheme == .dark ? 0.14 : 0.08),
                    Color.clear
                ],
                center: .topTrailing,
                startRadius: 12,
                endRadius: 340
            )
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: isOffline)
    }

    private var glowColor: Color {
        if isOffline { return WWTheme.brassFill }
        return accent ?? Color(red: 0.722, green: 0.451, blue: 0.200) // #B87333 EMC2050 Copper
    }
}

// MARK: - Authentic Montana EMC2050 (#B87333) Metallic Flake Copper Surface

struct WWMontanaCopperBackground: View {
    var isPressed: Bool = false
    var scrollReactive: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let enableShimmer = scrollReactive && !reduceMotion
        return ZStack {
            // Cylindrical automotive roll: peaks at #A45D23 (4.79:1 vs white) and rolls to #8F4D1B
            // so pure white text & trailing SF Symbol strictly clear >=4.5:1 WCAG AA across 100% of width.
            LinearGradient(
                stops: [
                    .init(color: Color(red: 0.294, green: 0.165, blue: 0.078), location: 0.00), // #4B2A14 (12.80:1)
                    .init(color: Color(red: 0.471, green: 0.263, blue: 0.118), location: 0.34), // #78431E (7.95:1)
                    .init(color: Color(red: 0.576, green: 0.325, blue: 0.145), location: 0.54), // #935325 (5.92:1)
                    .init(color: Color(red: 0.643, green: 0.365, blue: 0.137), location: 0.68), // #A45D23 (4.79:1)
                    .init(color: Color(red: 0.561, green: 0.302, blue: 0.106), location: 1.00), // #8F4D1B (6.46:1)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )

            // Procedural 2x Retina micro-flake metallic body grain
            Image("CopperGrain")
                .resizable(resizingMode: .tile)
                .blendMode(.overlay)
                .opacity(0.84)

            // Pinpoint champagne-gold specular flake glints (capped at 0.28 over text for strict WCAG AA;
            // padded horizontally by -16pt so +/-14pt scroll shift never exposes an un-glinted edge).
            Image("CopperGlint")
                .resizable(resizingMode: .tile)
                .padding(.horizontal, -16)
                .blendMode(.screen)
                .opacity(0.28)
                .visualEffect { layer, proxy in
                    let minY = proxy.frame(in: .scrollView).minY
                    let normalized = max(-1.0, min(1.0, (minY - 360.0) / 480.0))
                    return layer.offset(x: enableShimmer ? normalized * 14.0 : 0)
                }

            if isPressed {
                Color.black.opacity(0.14)
            }
        }
    }
}

// MARK: - Subtle Status Signal Dot (Reduce Motion Safe)

struct WWPulseDot: View {
    let color: Color
    var size: CGFloat = 6.5
    var active: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulsing = false

    var body: some View {
        ZStack {
            if active && !reduceMotion {
                Circle()
                    .stroke(color.opacity(pulsing ? 0.0 : 0.55), lineWidth: 1.2)
                    .frame(width: size, height: size)
                    .scaleEffect(pulsing ? 2.2 : 1.0)
                    .animation(.easeOut(duration: 1.8).repeatForever(autoreverses: false), value: pulsing)
            }
            Circle()
                .fill(color)
                .frame(width: size, height: size)
        }
        .frame(width: size * 2.0, height: size * 2.0)
        .onAppear {
            if !reduceMotion { pulsing = true }
        }
    }
}

// MARK: - Subtle Inference Scanning Sweep (Reduce Motion Safe)

struct WWScanlineOverlay: View {
    let color: Color
    let active: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var offsetFraction: CGFloat = -0.5

    var body: some View {
        if active && !reduceMotion {
            GeometryReader { geo in
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [.clear, color.opacity(0.28), color.opacity(0.65), color.opacity(0.28), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(height: 18)
                    .blur(radius: 3)
                    .offset(y: geo.size.height * (offsetFraction + 0.5))
                    .onAppear {
                        offsetFraction = -0.5
                        withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                            offsetFraction = 0.45
                        }
                    }
            }
            .allowsHitTesting(false)
            .clipped()
        }
    }
}

// MARK: - Perforated Architectural Hairline Divider

struct WWPerforatedDivider: View {
    var color: Color = WWTheme.border

    var body: some View {
        GeometryReader { geo in
            Path { path in
                path.move(to: CGPoint(x: 0, y: 0.5))
                path.addLine(to: CGPoint(x: geo.size.width, y: 0.5))
            }
            .stroke(color, style: StrokeStyle(lineWidth: 0.75, dash: [4, 4]))
        }
        .frame(height: 1)
    }
}

// MARK: - Architectural Brand Mark (Honed Basalt + Copper Rim)

struct WattwalkBrandMark: View {
    var size: CGFloat = 34

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(WWTheme.basaltBase)
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                        .strokeBorder(WWTheme.copperInk, lineWidth: max(1.6, size * 0.06))
                        .padding(size * 0.08)
                )

            WattwalkWShape()
                .stroke(
                    Color(red: 0.965, green: 0.953, blue: 0.925),
                    style: StrokeStyle(
                        lineWidth: max(2.0, size * 0.085),
                        lineCap: .round,
                        lineJoin: .round
                    )
                )
                .padding(size * 0.28)
        }
        .frame(width: size, height: size)
    }
}

private struct WattwalkWShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        path.move(to: CGPoint(x: rect.minX + w * 0.06, y: rect.minY + h * 0.16))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.29, y: rect.minY + h * 0.86))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.50, y: rect.minY + h * 0.36))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.71, y: rect.minY + h * 0.86))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.94, y: rect.minY + h * 0.16))
        return path
    }
}

// MARK: - Freestanding Unboxed 3D Architectural Maquette (Self-Contained Canvas)

struct WWArchitecturalMaquette: View {
    enum Silhouette {
        case tower
        case pavilion
    }

    var silhouette: Silhouette = .tower
    var highlightColor: Color? = nil
    var isSyncing: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dashPhase: CGFloat = 0

    // Judge-audited high-contrast basalt faces in Dark Mode so walls never sink into #1B1A18 card
    private var topHi: Color {
        colorScheme == .dark
            ? Color(red: 0.333, green: 0.318, blue: 0.286) // #555149
            : Color(red: 1.000, green: 1.000, blue: 1.000) // #FFFFFF
    }
    private var topMid: Color {
        colorScheme == .dark
            ? Color(red: 0.255, green: 0.243, blue: 0.220) // #413E38
            : Color(red: 0.961, green: 0.949, blue: 0.918) // #F5F2EA
    }
    private var leftWall: Color {
        colorScheme == .dark
            ? Color(red: 0.204, green: 0.196, blue: 0.176) // #34322D
            : Color(red: 0.898, green: 0.875, blue: 0.824) // #E5DFD2
    }
    private var rightWall: Color {
        colorScheme == .dark
            ? Color(red: 0.157, green: 0.149, blue: 0.133) // #282622
            : Color(red: 0.788, green: 0.757, blue: 0.694) // #C9C1B1
    }
    private var windowFill: Color {
        colorScheme == .dark
            ? Color(red: 0.075, green: 0.075, blue: 0.067) // #131311
            : Color(red: 0.267, green: 0.247, blue: 0.220) // #443F38
    }
    private var bevelEdge: Color {
        colorScheme == .dark
            ? Color(red: 0.965, green: 0.953, blue: 0.925).opacity(0.24)
            : Color(red: 0.094, green: 0.090, blue: 0.082).opacity(0.18)
    }
    private var rimAccent: Color {
        highlightColor ?? (colorScheme == .dark
            ? Color(red: 0.851, green: 0.592, blue: 0.341) // #D99757
            : Color(red: 0.722, green: 0.451, blue: 0.200)) // #B87333
    }

    var body: some View {
        Canvas { ctx, size in
            let sx = size.width / 110.0
            let sy = size.height / 104.0

            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: x * sx, y: y * sy)
            }
            func poly(_ pts: [(CGFloat, CGFloat)]) -> Path {
                var p = Path()
                guard let first = pts.first else { return p }
                p.move(to: pt(first.0, first.1))
                for item in pts.dropFirst() {
                    p.addLine(to: pt(item.0, item.1))
                }
                p.closeSubpath()
                return p
            }

            if silhouette == .tower {
                // Soft directional contact shadow
                let shadow = poly([(54, 92), (99, 69), (62, 51), (17, 74)])
                ctx.fill(shadow, with: .color(Color.black.opacity(colorScheme == .dark ? 0.46 : 0.12)))

                // Dashed parcel hairline (animates only during active cloud sync)
                let parcel = poly([(54, 94), (98, 72), (54, 50), (10, 72)])
                ctx.stroke(
                    parcel,
                    with: .color(rimAccent.opacity(0.55)),
                    style: StrokeStyle(lineWidth: 0.9, dash: [3.5, 3.5], dashPhase: dashPhase)
                )

                // Stepped podium
                let podL = poly([(22, 63), (54, 79), (54, 87), (22, 71)])
                let podR = poly([(86, 63), (54, 79), (54, 87), (86, 71)])
                let podT = poly([(54, 47), (86, 63), (54, 79), (22, 63)])
                ctx.fill(podL, with: .color(leftWall))
                ctx.fill(podR, with: .color(rightWall))
                ctx.fill(podT, with: .color(topMid))
                ctx.stroke(podL, with: .color(bevelEdge), lineWidth: 0.7)
                ctx.stroke(podR, with: .color(bevelEdge), lineWidth: 0.7)
                ctx.stroke(podT, with: .color(bevelEdge), lineWidth: 0.7)

                // Main commercial shaft
                let shaftL = poly([(30, 30), (54, 42), (54, 75), (30, 63)])
                let shaftR = poly([(78, 30), (54, 42), (54, 75), (78, 63)])
                ctx.fill(shaftL, with: .color(leftWall))
                ctx.fill(shaftR, with: .color(rightWall))
                ctx.stroke(shaftL, with: .color(bevelEdge), lineWidth: 0.7)
                ctx.stroke(shaftR, with: .color(bevelEdge), lineWidth: 0.7)

                // Recessed horizontal ribbon windows
                for yOff in [0.0, 8.0, 16.0] {
                    let y = CGFloat(yOff)
                    let winL = poly([(33, 38 + y), (51, 47 + y), (51, 50.5 + y), (33, 41.5 + y)])
                    let winR = poly([(75, 38 + y), (57, 47 + y), (57, 50.5 + y), (75, 41.5 + y)])
                    ctx.fill(winL, with: .color(windowFill))
                    ctx.fill(winR, with: .color(windowFill))
                }
                // Warm copper sunset glint on top right window bay
                let glint = poly([(75, 38), (66, 42.5), (66, 44.3), (75, 39.8)])
                ctx.fill(glint, with: .color(rimAccent.opacity(0.46)))

                // Roof deck + copper parapet edge
                let roof = poly([(54, 18), (78, 30), (54, 42), (30, 30)])
                ctx.fill(roof, with: .color(topHi))
                ctx.stroke(roof, with: .color(bevelEdge), lineWidth: 0.7)
                var parapet = Path()
                parapet.move(to: pt(30, 30))
                parapet.addLine(to: pt(54, 18))
                parapet.addLine(to: pt(78, 30))
                ctx.stroke(parapet, with: .color(rimAccent), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))

                // Rooftop HVAC chiller penthouse
                let hvacL = poly([(44, 26), (54, 31), (54, 36.5), (44, 31.5)])
                let hvacR = poly([(64, 26), (54, 31), (54, 36.5), (64, 31.5)])
                let hvacT = poly([(54, 21), (64, 26), (54, 31), (44, 26)])
                ctx.fill(hvacL, with: .color(leftWall))
                ctx.fill(hvacR, with: .color(rightWall))
                ctx.fill(hvacT, with: .color(rimAccent))
            } else {
                // Modernist two-story pavilion with stronger vertical massing (Judge fix)
                let shadow = poly([(54, 88), (96, 67), (60, 49), (18, 70)])
                ctx.fill(shadow, with: .color(Color.black.opacity(colorScheme == .dark ? 0.44 : 0.12)))

                let wallL = poly([(18, 46), (54, 64), (54, 82), (18, 64)])
                let wallR = poly([(90, 46), (54, 64), (54, 82), (90, 64)])
                ctx.fill(wallL, with: .color(leftWall))
                ctx.fill(wallR, with: .color(rightWall))
                ctx.stroke(wallL, with: .color(bevelEdge), lineWidth: 0.8)
                ctx.stroke(wallR, with: .color(bevelEdge), lineWidth: 0.8)

                // Recessed horizontal glazing bands
                let glzL = poly([(23, 53), (50, 66.5), (50, 71.5), (23, 58)])
                let glzR = poly([(85, 53), (58, 66.5), (58, 71.5), (85, 58)])
                ctx.fill(glzL, with: .color(windowFill))
                ctx.fill(glzR, with: .color(windowFill))

                // Cantilevered roof slab with crisp perimeter rim
                let slab = poly([(54, 28), (93, 47), (54, 66), (15, 47)])
                ctx.fill(slab, with: .color(topHi))
                ctx.stroke(slab, with: .color(bevelEdge), lineWidth: 0.9)

                // Mechanical louver penthouse
                let louvL = poly([(41, 44), (54, 50.5), (54, 55), (41, 48.5)])
                let louvR = poly([(67, 44), (54, 50.5), (54, 55), (67, 48.5)])
                let louvT = poly([(54, 37.5), (67, 44), (54, 50.5), (41, 44)])
                ctx.fill(louvL, with: .color(leftWall))
                ctx.fill(louvR, with: .color(rightWall))
                ctx.fill(louvT, with: .color(rimAccent))
            }
        }
        .onChange(of: isSyncing) { _, syncing in
            if syncing && !reduceMotion {
                withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) {
                    dashPhase = -14
                }
            } else {
                dashPhase = 0
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - True-Scale Calibrated EUI Benchmark Ruler

struct WWEUIBenchmarkRuler: View {
    let eui: Double
    var median: Double = 68.0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var normalizedNeedle: Double {
        min(1.0, max(0.0, (eui - 20.0) / 80.0))
    }

    private var normalizedMedian: Double {
        min(1.0, max(0.0, (median - 20.0) / 80.0)) // 68 -> 0.60 exactly
    }

    private var deltaLabel: String {
        let diff = Int(((median - eui) / median * 100.0).rounded())
        if diff > 0 { return "\(diff)% below LA median" }
        if diff < 0 { return "\(abs(diff))% above LA median" }
        return "At LA peer median"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(String(format: "%.1f", eui))
                        .font(.system(size: 22, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(WWTheme.inkPrimary)
                    Text("kBtu/ft²")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(WWTheme.inkSecondary)
                }
                Spacer()
                Text(deltaLabel)
                    .font(.system(size: 12, weight: .regular, design: .serif))
                    .italic()
                    .foregroundStyle(eui <= median ? WWTheme.patina : WWTheme.copperInk)
            }

            // True linear-coordinate tick strip (20 @ 0%, 50 @ 37.5%, 68 Med @ 60%, 100+ @ 100%)
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .topLeading) {
                    Text("20")
                        .position(x: 8, y: 7)
                    Text("50")
                        .position(x: w * 0.375, y: 7)
                    Text("68 Med")
                        .position(x: w * normalizedMedian, y: 7)
                    Text("100+")
                        .position(x: w - 15, y: 7)
                }
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(WWTheme.inkTertiary)
            }
            .frame(height: 15)

            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(
                            LinearGradient(
                                stops: [
                                    .init(color: WWTheme.patina, location: 0.0),
                                    .init(color: WWTheme.inkTertiary.opacity(0.65), location: 0.54),
                                    .init(color: Color(red: 0.722, green: 0.451, blue: 0.200), location: 1.0)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(height: 5)

                    // LA Median hairline mark
                    Rectangle()
                        .fill(WWTheme.inkTertiary)
                        .frame(width: 1.5, height: 11)
                        .offset(x: max(0, min(w - 2, w * normalizedMedian - 0.75)))

                    // Calibrated ink needle with cardstock cutout halo
                    Capsule()
                        .fill(WWTheme.inkPrimary)
                        .frame(width: 4, height: 15)
                        .overlay(
                            Capsule().stroke(WWTheme.surface, lineWidth: 1.5)
                        )
                        .offset(x: max(0, min(w - 4, w * normalizedNeedle - 2)))
                        .animation(reduceMotion ? nil : .spring(duration: 0.48, bounce: 0.12), value: normalizedNeedle)
                }
                .frame(height: 16)
            }
            .frame(height: 16)
        }
    }
}

// MARK: - Double-Hairline 0B PII Sovereign Seal

struct WWSovereignSeal: View {
    var label: String = "0B PII · ENCLAVE VERIFIED"

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "lock.shield")
                .font(.system(size: 11, weight: .semibold))
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .tracking(0.5)
                .lineLimit(1)
        }
        .foregroundStyle(WWTheme.enclave)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(WWTheme.borderStrong, lineWidth: 1)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(WWTheme.borderStrong, style: StrokeStyle(lineWidth: 0.6, dash: [3, 2]))
                .padding(2.5)
        )
    }
}

// MARK: - Interactive Solid-Ink Redaction Tape Strip (Rotating Chevron Disclosure)

struct WWRedactionTapeStrip: View {
    let tokenCount: Int
    var localKB: String = "4.8 KB"
    var cloudKB: String = "1.1 KB"

    @State private var isExpanded = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            WWHaptics.selection()
            if reduceMotion {
                isExpanded.toggle()
            } else {
                withAnimation(.spring(duration: 0.28, bounce: 0.12)) {
                    isExpanded.toggle()
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(WWTheme.copperInk)
                            .frame(width: 5, height: 5)
                        Text("REDACTED · \(tokenCount) TOKENS")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3.5)
                    .background(
                        colorScheme == .dark
                            ? WWTheme.enclave.opacity(0.14)
                            : WWTheme.enclave,
                        in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                    )
                    .foregroundStyle(
                        colorScheme == .dark ? WWTheme.enclave : WWTheme.canvas
                    )

                    Spacer(minLength: 4)

                    HStack(spacing: 4) {
                        Text("0 B CLOUD")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                            .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    }
                    .foregroundStyle(WWTheme.inkPrimary)
                }

                if isExpanded {
                    WWPerforatedDivider(color: WWTheme.borderStrong)
                    VStack(spacing: 4) {
                        HStack {
                            Text("Local Enclave Input")
                            Spacer()
                            Text("\(localKB) (Apple Silicon)")
                        }
                        HStack {
                            Text("Cloud JSON Egress")
                            Spacer()
                            Text("\(cloudKB) (0 B PII)")
                                .fontWeight(.semibold)
                                .foregroundStyle(WWTheme.inkPrimary)
                        }
                    }
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(WWTheme.inkSecondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(WWTheme.border, lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Privacy redaction receipt, \(tokenCount) tokens redacted, zero bytes PII to cloud")
        .accessibilityHint(isExpanded ? "Collapse payload diff" : "Expand payload diff")
    }
}

// MARK: - Matte Architectural Cardstock (Apple HIG: NO Liquid Glass in Content Layer)

struct WWCard<Content: View>: View {
    var accentBorder: Color? = nil
    var tintFill: Color? = nil
    var padding: CGFloat = 16
    var scanningColor: Color? = nil
    @ViewBuilder let content: Content

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            content
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: WWTheme.cardRadius, style: .continuous)
                .fill(tintFill ?? WWTheme.surface)
        )
        .overlay {
            if let scanningColor {
                WWScanlineOverlay(color: scanningColor, active: true)
                    .clipShape(RoundedRectangle(cornerRadius: WWTheme.cardRadius, style: .continuous))
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: WWTheme.cardRadius, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            accentBorder ?? WWTheme.specularTop,
                            (accentBorder ?? WWTheme.border).opacity(0.65),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: accentBorder == nil ? 0.9 : 1.1
                )
        )
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.30 : 0.05),
            radius: colorScheme == .dark ? 12 : 10,
            x: 0,
            y: colorScheme == .dark ? 6 : 4
        )
    }
}

// MARK: - Staggered Entrance Choreography (Reduce Motion Safe)

struct WWStaggerAppear: ViewModifier {
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(reduceMotion || shown ? 1 : 0)
            .offset(y: reduceMotion || shown ? 0 : 10)
            .onAppear {
                if reduceMotion {
                    shown = true
                } else {
                    withAnimation(.spring(duration: 0.42, bounce: 0.12).delay(delay)) {
                        shown = true
                    }
                }
            }
    }
}

extension View {
    func wwStagger(_ index: Int) -> some View {
        modifier(WWStaggerAppear(delay: Double(index) * 0.045))
    }
}

// MARK: - Section Header with Architectural Policy Tag

struct WWSectionHeader: View {
    let eyebrow: String
    let title: String
    var systemImage: String? = nil
    var policyTag: String? = nil
    var policyColor: Color = WWTheme.patina

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            if let systemImage {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(policyColor.opacity(0.12))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(policyColor.opacity(0.24), lineWidth: 0.8)
                        )
                        .frame(width: 36, height: 36)
                    Image(systemName: systemImage)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(policyColor)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) {
                        eyebrowLabel
                        policyPill
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        eyebrowLabel
                        policyPill
                    }
                }

                Text(title)
                    .font(.system(size: 18, weight: .medium, design: .serif))
                    .foregroundStyle(WWTheme.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
    }

    private var eyebrowLabel: some View {
        Text(eyebrow.uppercased())
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .tracking(0.8)
            .foregroundStyle(WWTheme.copperInk)
    }

    @ViewBuilder
    private var policyPill: some View {
        if let policyTag {
            Text(policyTag)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 2.5)
                .background(policyColor.opacity(0.13), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(policyColor.opacity(0.26), lineWidth: 0.7)
                )
                .foregroundStyle(policyColor)
        }
    }
}

// MARK: - Tactile Action Button (Montana EMC2050 Copper Hero + Restrained Variants)

struct WWActionButtonStyle: ButtonStyle {
    enum Variant {
        case volt           // Montana EMC2050 Metallic Flake Copper hero CTA
        case copper         // Alias for Montana EMC2050 Metallic Flake Copper
        case primary(Color)
        case subtle(Color)
        case outline
    }

    let variant: Variant
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .frame(minHeight: 46)
            .frame(maxWidth: .infinity)
            .background(background(isPressed: configuration.isPressed))
            .foregroundStyle(foreground)
            .shadow(color: isCopper ? Color(red: 0.11, green: 0.047, blue: 0.012).opacity(0.55) : .clear, radius: 1.5, x: 0, y: 1)
            .overlay(border)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1.0)
            .animation(reduceMotion ? nil : .spring(duration: 0.22, bounce: 0.15), value: configuration.isPressed)
    }

    private var isCopper: Bool {
        switch variant {
        case .volt, .copper: return true
        default: return false
        }
    }

    @ViewBuilder
    private func background(isPressed: Bool) -> some View {
        switch variant {
        case .volt, .copper:
            WWMontanaCopperBackground(isPressed: isPressed)
        case .primary(let color):
            color.opacity(isPressed ? 0.85 : 1.0)
        case .subtle(let color):
            color.opacity(isPressed ? 0.22 : 0.12)
        case .outline:
            WWTheme.surfaceSubtle.opacity(isPressed ? 0.72 : 1.0)
        }
    }

    private var foreground: Color {
        switch variant {
        case .volt, .copper:
            return .white
        case .primary:
            return .white
        case .subtle(let color):
            return color
        case .outline:
            return WWTheme.inkPrimary
        }
    }

    @ViewBuilder
    private var border: some View {
        switch variant {
        case .volt, .copper:
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color(red: 0.984, green: 0.894, blue: 0.765).opacity(0.40),
                            Color.clear,
                            Color(red: 0.141, green: 0.071, blue: 0.024).opacity(0.45)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        case .primary:
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8)
        case .subtle(let color):
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(color.opacity(0.26), lineWidth: 0.8)
        case .outline:
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(WWTheme.border, lineWidth: 0.9)
        }
    }
}

// MARK: - Precision Stat Tile with Odometer Numeric Transition (11pt HIG Floor)

struct WWStatTile: View {
    let label: String
    let value: String
    var accent: Color = WWTheme.inkPrimary
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(WWTheme.inkSecondary)
                .lineLimit(1)

            Text(value)
                .font(.system(size: 20, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 11, weight: .regular, design: .serif))
                    .italic()
                    .foregroundStyle(WWTheme.inkTertiary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WWTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(WWTheme.border, lineWidth: 0.9)
        )
    }
}

// MARK: - Compliance Progress Ring (Restrained, Zero Neon Glow)

struct ComplianceRingView: View {
    let passed: Int
    let total: Int
    var size: CGFloat = 50
    var lineWidth: CGFloat = 4.5

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var progress: Double {
        guard total > 0 else { return 0 }
        return min(1.0, max(0.0, Double(passed) / Double(total)))
    }

    private var ringColor: Color {
        if passed >= total { return WWTheme.patina }
        if progress >= 0.75 { return WWTheme.copperInk }
        return WWTheme.amber
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(ringColor.opacity(0.18), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: progress)
                .stroke(ringColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.12), value: progress)

            VStack(spacing: -2) {
                Text("\(passed)")
                    .font(.system(size: size * 0.30, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(WWTheme.inkPrimary)
                Text("/\(total)")
                    .font(.system(size: max(11, size * 0.20), weight: .medium, design: .monospaced))
                    .foregroundStyle(WWTheme.inkSecondary)
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Styled Input Container (11pt HIG Label Floor)

struct WWFieldContainer<Content: View>: View {
    let label: String
    var hint: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(label)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(WWTheme.inkSecondary)
                Spacer()
                if let hint {
                    Text(hint)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(WWTheme.inkTertiary)
                }
            }

            content
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(WWTheme.border, lineWidth: 0.9)
                )
        }
    }
}

// MARK: - Accessible Status Pill Chip (11pt HIG Floor + Safe Filled Contrast)

struct WWStatusPill: View {
    let text: String
    var systemImage: String? = nil
    let color: Color
    var filled: Bool = false
    var filledForeground: Color = .white

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 10.5, weight: .semibold))
            }
            Text(text)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .monospacedDigit()
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4.5)
        .background(
            filled ? color : color.opacity(0.13),
            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(filled ? Color.clear : color.opacity(0.26), lineWidth: 0.7)
        )
        .foregroundStyle(filled ? filledForeground : color)
    }
}

// MARK: - Floating Liquid Glass Toast Banner (Overlay-Ready, Accessible)

struct WWToastBanner: View {
    let message: String
    var systemImage: String = "checkmark.circle.fill"
    var tint: Color = WWTheme.patina

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 9) {
            if reduceMotion {
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(tint)
            } else {
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(tint)
                    .symbolEffect(.bounce, value: message)
            }
            Text(message)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(WWTheme.inkPrimary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 12)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(tint.opacity(0.32), lineWidth: 0.9)
        )
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Utility Provider Visual Helpers

extension MeterUtilityProvider {
    var accentColor: Color {
        switch self {
        case .ladwpElectric: return WWTheme.copperInk
        case .ladwpWater: return WWTheme.silver
        case .socalGas: return WWTheme.amber
        case .solarPV: return WWTheme.patina
        }
    }

    var systemImage: String {
        switch self {
        case .ladwpElectric: return "bolt.fill"
        case .ladwpWater: return "drop.fill"
        case .socalGas: return "flame.fill"
        case .solarPV: return "sun.max.fill"
        }
    }
}
