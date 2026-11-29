import SwiftUI
import UIKit

// MARK: - Volt Obsidian & Ceramic Daylight Design Tokens (2026 Tactile Field Instrument)

enum WWTheme {
    // Signature Hardware Accents
    static let volt = Color(red: 0.784, green: 1.000, blue: 0.180)              // #C8FF2E Electric Volt Lime
    static let voltInk = Color(red: 0.035, green: 0.043, blue: 0.055)           // #090B0E Jet Obsidian ink on Volt
    static let obsidian = Color(red: 0.039, green: 0.043, blue: 0.059)          // #0A0B0F Deep Carbon
    static let obsidianElevated = Color(red: 0.075, green: 0.086, blue: 0.114)  // #13161D Machined Titanium

    // Semantic Adaptive Accents (High contrast on both Obsidian Vault and Ceramic Daylight)
    static let emerald = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.784, green: 1.000, blue: 0.180, alpha: 1.0)        // #C8FF2E Electric Volt in Dark
            : UIColor(red: 0.047, green: 0.518, blue: 0.322, alpha: 1.0)        // #0C8452 Crisp Signal Green in Light
    })

    static let emeraldSolid = Color(red: 0.055, green: 0.580, blue: 0.376)      // #0E9460 Solid fill for white-text CTAs
    static let emeraldDeep = emerald

    static let cobalt = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.220, green: 0.741, blue: 0.973, alpha: 1.0)        // #38BDF8 Plasma Cyan
            : UIColor(red: 0.008, green: 0.451, blue: 0.780, alpha: 1.0)        // #0273C7
    })
    static let cobaltSolid = Color(red: 0.055, green: 0.545, blue: 0.898)       // #0E8BE5

    static let violet = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.745, green: 0.518, blue: 0.996, alpha: 1.0)        // #BE84FE Ultraviolet
            : UIColor(red: 0.486, green: 0.227, blue: 0.929, alpha: 1.0)        // #7C3AED
    })
    static let violetSolid = Color(red: 0.545, green: 0.243, blue: 0.953)       // #8B3EF3

    static let amber = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 1.000, green: 0.459, blue: 0.200, alpha: 1.0)        // #FF7533 Signal Tungsten Orange
            : UIColor(red: 0.855, green: 0.345, blue: 0.047, alpha: 1.0)        // #DA580C
    })

    static let crimson = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 1.000, green: 0.267, blue: 0.400, alpha: 1.0)        // #FF4466 Laser Crimson
            : UIColor(red: 0.863, green: 0.149, blue: 0.220, alpha: 1.0)
    })

    static let cyan = cobalt

    static let brandNavy = obsidian

    // Adaptive Surfaces (Obsidian Vault Default / Braun Ceramic Daylight)
    static let canvas = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.024, green: 0.027, blue: 0.039, alpha: 1.0)        // #06070A Pure Carbon Obsidian
            : UIColor(red: 0.945, green: 0.941, blue: 0.922, alpha: 1.0)        // #F1F0EB Braun Ceramic Chalk
    })

    static let surface = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.067, green: 0.075, blue: 0.098, alpha: 0.94)       // #111319 Machined Slate
            : UIColor(red: 1.000, green: 1.000, blue: 1.000, alpha: 0.92)
    })

    static let surfaceSubtle = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.098, green: 0.110, blue: 0.141, alpha: 1.0)        // #191C24
            : UIColor(red: 0.961, green: 0.957, blue: 0.941, alpha: 1.0)        // #F5F4F0
    })

    static let border = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor.white.withAlphaComponent(0.10)
            : UIColor.black.withAlphaComponent(0.08)
    })

    static let specularTop = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor.white.withAlphaComponent(0.20)
            : UIColor.white.withAlphaComponent(0.95)
    })

    static let inkPrimary = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.965, green: 0.973, blue: 0.988, alpha: 1.0)
            : UIColor(red: 0.043, green: 0.047, blue: 0.063, alpha: 1.0)
    })

    static let inkSecondary = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.569, green: 0.604, blue: 0.678, alpha: 1.0)
            : UIColor(red: 0.369, green: 0.388, blue: 0.431, alpha: 1.0)
    })

    static let cardRadius: CGFloat = 22
    static let innerRadius: CGFloat = 14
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

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

// MARK: - Living Kinetic MeshGradient Atmosphere

/// Organic, slowly breathing SwiftUI MeshGradient backdrop that shifts color temperature
/// between Online (Obsidian + Volt + Plasma Cyan) and Basement Offline (Obsidian + Tungsten Amber).
struct WWAmbientMesh: View {
    var isOffline: Bool = false
    var accent: Color? = nil

    @Environment(\.colorScheme) private var colorScheme
    @State private var phase = false

    var body: some View {
        MeshGradient(
            width: 3,
            height: 3,
            points: [
                [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
                [0.0, 0.5], [phase ? 0.66 : 0.34, phase ? 0.42 : 0.58], [1.0, 0.5],
                [0.0, 1.0], [0.5, 1.0], [1.0, 1.0],
            ],
            colors: meshColors
        )
        .opacity(colorScheme == .dark ? 0.92 : 0.42)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.easeInOut(duration: 6.5).repeatForever(autoreverses: true)) {
                phase.toggle()
            }
        }
        .animation(.easeInOut(duration: 0.7), value: isOffline)
    }

    private var meshColors: [Color] {
        if colorScheme == .dark {
            if isOffline {
                return [
                    Color(red: 0.14, green: 0.06, blue: 0.02),
                    Color(red: 0.24, green: 0.10, blue: 0.03),
                    Color(red: 0.06, green: 0.04, blue: 0.05),
                    Color(red: 0.07, green: 0.04, blue: 0.03),
                    Color(red: 0.18, green: 0.08, blue: 0.03),
                    Color(red: 0.03, green: 0.03, blue: 0.04),
                    WWTheme.obsidian, WWTheme.obsidian, WWTheme.obsidian,
                ]
            } else {
                let midHighlight = accent?.opacity(0.28) ?? Color(red: 0.10, green: 0.19, blue: 0.07)
                return [
                    Color(red: 0.04, green: 0.09, blue: 0.06),
                    Color(red: 0.03, green: 0.09, blue: 0.14),
                    Color(red: 0.07, green: 0.04, blue: 0.13),
                    Color(red: 0.03, green: 0.05, blue: 0.07),
                    midHighlight,
                    Color(red: 0.03, green: 0.06, blue: 0.10),
                    WWTheme.obsidian, WWTheme.obsidian, WWTheme.obsidian,
                ]
            }
        } else {
            if isOffline {
                return [
                    Color(red: 1.0, green: 0.90, blue: 0.80),
                    Color(red: 0.99, green: 0.93, blue: 0.86),
                    Color(red: 0.96, green: 0.95, blue: 0.93),
                    Color(red: 0.96, green: 0.95, blue: 0.93),
                    Color(red: 0.99, green: 0.91, blue: 0.82),
                    Color(red: 0.95, green: 0.94, blue: 0.92),
                    WWTheme.canvas, WWTheme.canvas, WWTheme.canvas,
                ]
            } else {
                return [
                    Color(red: 0.89, green: 0.97, blue: 0.84),
                    Color(red: 0.86, green: 0.94, blue: 0.99),
                    Color(red: 0.93, green: 0.90, blue: 0.99),
                    Color(red: 0.95, green: 0.95, blue: 0.93),
                    Color(red: 0.90, green: 0.96, blue: 0.91),
                    Color(red: 0.94, green: 0.94, blue: 0.92),
                    WWTheme.canvas, WWTheme.canvas, WWTheme.canvas,
                ]
            }
        }
    }
}

// MARK: - Radar Breathing Signal Dot

struct WWPulseDot: View {
    let color: Color
    var size: CGFloat = 7
    var active: Bool = true

    @State private var pulsing = false

    var body: some View {
        ZStack {
            if active {
                Circle()
                    .stroke(color.opacity(pulsing ? 0.0 : 0.65), lineWidth: 1.5)
                    .frame(width: size, height: size)
                    .scaleEffect(pulsing ? 2.6 : 1.0)
                    .animation(.easeOut(duration: 1.6).repeatForever(autoreverses: false), value: pulsing)
            }
            Circle()
                .fill(color)
                .frame(width: size, height: size)
                .shadow(color: color.opacity(0.65), radius: 4)
        }
        .frame(width: size * 2.2, height: size * 2.2)
        .onAppear { pulsing = true }
    }
}

// MARK: - Kinetic Laser Scanline Overlay (Active During AI Inference)

struct WWScanlineOverlay: View {
    let color: Color
    let active: Bool

    @State private var offsetFraction: CGFloat = -0.5

    var body: some View {
        if active {
            GeometryReader { geo in
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [.clear, color.opacity(0.45), color, color.opacity(0.45), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(height: 22)
                    .blur(radius: 3)
                    .offset(y: geo.size.height * (offsetFraction + 0.5))
                    .onAppear {
                        offsetFraction = -0.5
                        withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) {
                            offsetFraction = 0.45
                        }
                    }
            }
            .allowsHitTesting(false)
            .clipped()
        }
    }
}

// MARK: - Perforated Blueprint Divider (Flighty / Instrument Style)

struct WWPerforatedDivider: View {
    var color: Color = WWTheme.border

    var body: some View {
        GeometryReader { geo in
            Path { path in
                path.move(to: CGPoint(x: 0, y: 0.5))
                path.addLine(to: CGPoint(x: geo.size.width, y: 0.5))
            }
            .stroke(color, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
        }
        .frame(height: 1)
    }
}

// MARK: - Geometric Brand Mark (Obsidian + Electric Volt)

struct WattwalkBrandMark: View {
    var size: CGFloat = 34

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(WWTheme.obsidian)
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                        .strokeBorder(WWTheme.volt, lineWidth: max(2, size * 0.08))
                        .padding(size * 0.09)
                )
                .shadow(color: WWTheme.volt.opacity(0.28), radius: 8, x: 0, y: 2)

            WattwalkWShape()
                .stroke(
                    Color.white,
                    style: StrokeStyle(
                        lineWidth: max(2.2, size * 0.095),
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

// MARK: - Machined Specular Instrument Card

struct WWCard<Content: View>: View {
    var accentBorder: Color? = nil
    var tintFill: Color? = nil
    var padding: CGFloat = 16
    var scanningColor: Color? = nil
    @ViewBuilder let content: Content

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
                            (accentBorder ?? WWTheme.border).opacity(0.35),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: accentBorder == nil ? 1 : 1.25
                )
        )
        .shadow(color: Color.black.opacity(0.18), radius: 14, x: 0, y: 6)
    }
}

// MARK: - Staggered Entrance Choreography

struct WWStaggerAppear: ViewModifier {
    let delay: Double
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 12)
            .scaleEffect(shown ? 1 : 0.985)
            .onAppear {
                withAnimation(.spring(response: 0.48, dampingFraction: 0.82).delay(delay)) {
                    shown = true
                }
            }
    }
}

extension View {
    func wwStagger(_ index: Int) -> some View {
        modifier(WWStaggerAppear(delay: Double(index) * 0.055))
    }
}

// MARK: - Section Header with Instrument Policy Tag

struct WWSectionHeader: View {
    let eyebrow: String
    let title: String
    var systemImage: String? = nil
    var policyTag: String? = nil
    var policyColor: Color = WWTheme.emerald

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            if let systemImage {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(policyColor.opacity(0.14))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(policyColor.opacity(0.32), lineWidth: 1)
                        )
                        .frame(width: 36, height: 36)
                    Image(systemName: systemImage)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(policyColor)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(eyebrow.uppercased())
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .tracking(1.0)
                        .foregroundStyle(WWTheme.inkSecondary)

                    if let policyTag {
                        Text(policyTag)
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(policyColor.opacity(0.16), in: Capsule())
                            .overlay(
                                Capsule().strokeBorder(policyColor.opacity(0.30), lineWidth: 0.8)
                            )
                            .foregroundStyle(policyColor)
                    }
                }

                Text(title)
                    .font(.system(size: 16.5, weight: .bold))
                    .tracking(-0.2)
                    .foregroundStyle(WWTheme.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
    }
}

// MARK: - Tactile Machined Action Button

struct WWActionButtonStyle: ButtonStyle {
    enum Variant {
        case volt
        case primary(Color)
        case subtle(Color)
        case outline
    }

    let variant: Variant

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .bold))
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(background(isPressed: configuration.isPressed))
            .foregroundStyle(foreground)
            .overlay(border)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.965 : 1.0)
            .animation(.spring(response: 0.24, dampingFraction: 0.65), value: configuration.isPressed)
    }

    @ViewBuilder
    private func background(isPressed: Bool) -> some View {
        switch variant {
        case .volt:
            WWTheme.volt.opacity(isPressed ? 0.86 : 1.0)
        case .primary(let color):
            color.opacity(isPressed ? 0.85 : 1.0)
        case .subtle(let color):
            color.opacity(isPressed ? 0.24 : 0.14)
        case .outline:
            WWTheme.surfaceSubtle.opacity(isPressed ? 0.72 : 1.0)
        }
    }

    private var foreground: Color {
        switch variant {
        case .volt:
            return WWTheme.voltInk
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
        case .volt:
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
        case .primary:
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
        case .subtle(let color):
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(color.opacity(0.30), lineWidth: 1)
        case .outline:
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(WWTheme.border, lineWidth: 1)
        }
    }
}

// MARK: - Precision Stat Tile with Odometer Numeric Transition

struct WWStatTile: View {
    let label: String
    let value: String
    var accent: Color = WWTheme.inkPrimary
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label.uppercased())
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(0.9)
                .foregroundStyle(WWTheme.inkSecondary)
                .lineLimit(1)

            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(WWTheme.inkSecondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WWTheme.surface, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [WWTheme.specularTop, WWTheme.border],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
    }
}

// MARK: - Glowing Radial Compliance Gauge

struct ComplianceRingView: View {
    let passed: Int
    let total: Int
    var size: CGFloat = 50
    var lineWidth: CGFloat = 5

    private var progress: Double {
        guard total > 0 else { return 0 }
        return min(1.0, max(0.0, Double(passed) / Double(total)))
    }

    private var ringColor: Color {
        if passed >= total { return WWTheme.emerald }
        if progress >= 0.75 { return WWTheme.cobalt }
        return WWTheme.amber
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(ringColor.opacity(0.16), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: progress)
                .stroke(ringColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: ringColor.opacity(0.45), radius: 5)
                .animation(.spring(response: 0.55, dampingFraction: 0.78), value: progress)

            VStack(spacing: -2) {
                Text("\(passed)")
                    .font(.system(size: size * 0.30, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(WWTheme.inkPrimary)
                Text("/\(total)")
                    .font(.system(size: size * 0.18, weight: .bold, design: .monospaced))
                    .foregroundStyle(WWTheme.inkSecondary)
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Styled Input Container

struct WWFieldContainer<Content: View>: View {
    let label: String
    var hint: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(label.uppercased())
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(0.6)
                    .foregroundStyle(WWTheme.inkSecondary)
                Spacer()
                if let hint {
                    Text(hint)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(WWTheme.inkSecondary.opacity(0.85))
                }
            }

            content
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(WWTheme.border, lineWidth: 1)
                )
        }
    }
}

// MARK: - Pill Chip

struct WWStatusPill: View {
    let text: String
    var systemImage: String? = nil
    let color: Color
    var filled: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 9.5, weight: .bold))
            }
            Text(text)
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .monospacedDigit()
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4.5)
        .background(
            filled ? color : color.opacity(0.14),
            in: Capsule()
        )
        .overlay(
            Capsule()
                .strokeBorder(filled ? Color.clear : color.opacity(0.28), lineWidth: 0.8)
        )
        .foregroundStyle(filled ? WWTheme.voltInk : color)
    }
}

// MARK: - Floating Liquid Glass Toast Banner

struct WWToastBanner: View {
    let message: String
    var systemImage: String = "checkmark.circle.fill"
    var tint: Color = WWTheme.emerald

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(tint)
                .symbolEffect(.bounce, value: message)
            Text(message)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(WWTheme.inkPrimary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(tint.opacity(0.38), lineWidth: 1.1)
        )
    }
}

// MARK: - Utility Provider Visual Helpers

extension MeterUtilityProvider {
    var accentColor: Color {
        switch self {
        case .ladwpElectric: return WWTheme.cobalt
        case .ladwpWater: return Color(red: 0.133, green: 0.827, blue: 0.933)
        case .socalGas: return WWTheme.amber
        case .solarPV: return WWTheme.emerald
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
