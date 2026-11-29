import SwiftUI
import UIKit

// MARK: - Wattwalk Brand & Adaptive Palette

enum WWTheme {
    // Primary Brand Anchors (matched to Wattwalk AppIcon)
    static let brandNavy = Color(red: 0.051, green: 0.133, blue: 0.251)        // #0D2240
    static let brandNavyDeep = Color(red: 0.031, green: 0.082, blue: 0.161)    // #081529
    static let brandNavySurface = Color(red: 0.082, green: 0.192, blue: 0.341) // #153157
    static let emerald = Color(red: 0.078, green: 0.722, blue: 0.541)          // #14B88A
    static let emeraldSolid = Color(red: 0.039, green: 0.545, blue: 0.412)     // #0A8B69 (for white-text buttons)
    static let emeraldDeep = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.204, green: 0.859, blue: 0.678, alpha: 1.0)         // #34DBAD luminous dark mode ink
            : UIColor(red: 0.031, green: 0.502, blue: 0.376, alpha: 1.0)         // #088060 crisp light mode ink
    })
    static let cobalt = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.376, green: 0.647, blue: 0.980, alpha: 1.0)         // #60A5FA
            : UIColor(red: 0.145, green: 0.388, blue: 0.922, alpha: 1.0)         // #2563EB
    })
    static let cobaltSolid = Color(red: 0.145, green: 0.388, blue: 0.922)      // #2563EB
    static let violet = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.655, green: 0.545, blue: 0.980, alpha: 1.0)         // #A78BFA
            : UIColor(red: 0.486, green: 0.227, blue: 0.929, alpha: 1.0)         // #7C3AED
    })
    static let violetSolid = Color(red: 0.486, green: 0.227, blue: 0.929)      // #7C3AED
    static let amber = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.984, green: 0.749, blue: 0.141, alpha: 1.0)         // #FBBF24
            : UIColor(red: 0.804, green: 0.427, blue: 0.020, alpha: 1.0)         // #CD6D05
    })
    static let crimson = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.973, green: 0.443, blue: 0.443, alpha: 1.0)         // #F87171
            : UIColor(red: 0.863, green: 0.149, blue: 0.149, alpha: 1.0)         // #DC2626
    })
    static let cyan = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.220, green: 0.741, blue: 0.973, alpha: 1.0)         // #38BDF8
            : UIColor(red: 0.031, green: 0.569, blue: 0.698, alpha: 1.0)         // #0891B2
    })
    static let stepSelectedFill = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.133, green: 0.275, blue: 0.455, alpha: 1.0)         // #224674 elevated navy
            : UIColor(red: 0.051, green: 0.133, blue: 0.251, alpha: 1.0)         // #0D2240
    })

    // Adaptive Surfaces (Light daytime field readability / Dark electrical vault)
    static let canvas = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.035, green: 0.067, blue: 0.114, alpha: 1.0) // #09111D
            : UIColor(red: 0.953, green: 0.961, blue: 0.973, alpha: 1.0) // #F3F5F8
    })

    static let surface = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.067, green: 0.114, blue: 0.184, alpha: 1.0) // #111D2F
            : UIColor.white
    })

    static let surfaceSubtle = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.098, green: 0.157, blue: 0.243, alpha: 1.0) // #19283E
            : UIColor(red: 0.965, green: 0.973, blue: 0.984, alpha: 1.0) // #F6F8FB
    })

    static let border = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor.white.withAlphaComponent(0.10)
            : UIColor(red: 0.051, green: 0.133, blue: 0.251, alpha: 0.09)
    })

    static let inkPrimary = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.953, green: 0.969, blue: 0.988, alpha: 1.0)
            : UIColor(red: 0.051, green: 0.133, blue: 0.251, alpha: 1.0)
    })

    static let inkSecondary = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.608, green: 0.686, blue: 0.784, alpha: 1.0)
            : UIColor(red: 0.341, green: 0.408, blue: 0.494, alpha: 1.0)
    })

    static let heroGradient = LinearGradient(
        colors: [brandNavy, brandNavySurface],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let cardRadius: CGFloat = 18
    static let innerRadius: CGFloat = 12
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

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

// MARK: - Brand Mark

struct WattwalkBrandMark: View {
    var size: CGFloat = 32

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .fill(WWTheme.brandNavy)
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                        .strokeBorder(WWTheme.emerald, lineWidth: max(2, size * 0.085))
                        .padding(size * 0.10)
                )

            Image(systemName: "bolt.horizontal.fill")
                .font(.system(size: size * 0.34, weight: .bold))
                .foregroundStyle(.white)
                .opacity(0.0)

            // Custom crisp geometric W matching AppIcon
            WattwalkWShape()
                .stroke(
                    Color.white,
                    style: StrokeStyle(
                        lineWidth: max(2.2, size * 0.095),
                        lineCap: .round,
                        lineJoin: .round
                    )
                )
                .padding(size * 0.27)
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

// MARK: - Surface Card

struct WWCard<Content: View>: View {
    var accentBorder: Color? = nil
    var tintFill: Color? = nil
    var padding: CGFloat = 16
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
        .overlay(
            RoundedRectangle(cornerRadius: WWTheme.cardRadius, style: .continuous)
                .strokeBorder(accentBorder ?? WWTheme.border, lineWidth: accentBorder == nil ? 1 : 1.25)
        )
        .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 2)
    }
}

// MARK: - Section Header with Optional Routing Policy Tag

struct WWSectionHeader: View {
    let eyebrow: String
    let title: String
    var systemImage: String? = nil
    var policyTag: String? = nil
    var policyColor: Color = WWTheme.emerald

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if let systemImage {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(policyColor.opacity(0.12))
                        .frame(width: 34, height: 34)
                    Image(systemName: systemImage)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(policyColor)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(eyebrow.uppercased())
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .tracking(0.8)
                        .foregroundStyle(WWTheme.inkSecondary)

                    if let policyTag {
                        Text(policyTag)
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(policyColor.opacity(0.14), in: Capsule())
                            .foregroundStyle(policyColor)
                    }
                }

                Text(title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(WWTheme.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
    }
}

// MARK: - Tactile Action Buttons

struct WWActionButtonStyle: ButtonStyle {
    enum Variant {
        case primary(Color)
        case subtle(Color)
        case outline
    }

    let variant: Variant

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity)
            .background(background(isPressed: configuration.isPressed))
            .foregroundStyle(foreground)
            .overlay(border)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }

    @ViewBuilder
    private func background(isPressed: Bool) -> some View {
        switch variant {
        case .primary(let color):
            color.opacity(isPressed ? 0.85 : 1.0)
        case .subtle(let color):
            color.opacity(isPressed ? 0.22 : 0.13)
        case .outline:
            WWTheme.surfaceSubtle.opacity(isPressed ? 0.7 : 1.0)
        }
    }

    private var foreground: Color {
        switch variant {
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
        case .primary:
            EmptyView()
        case .subtle(let color):
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(color.opacity(0.24), lineWidth: 1)
        case .outline:
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(WWTheme.border, lineWidth: 1)
        }
    }
}

// MARK: - Precision Stat Tile

struct WWStatTile: View {
    let label: String
    let value: String
    var accent: Color = WWTheme.inkPrimary
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased())
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .tracking(0.6)
                .foregroundStyle(WWTheme.inkSecondary)
                .lineLimit(1)

            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .monospacedDigit()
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
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(WWTheme.border, lineWidth: 1)
        )
    }
}

// MARK: - Circular Compliance Readiness Ring

struct ComplianceRingView: View {
    let passed: Int
    let total: Int
    var size: CGFloat = 46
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
                .animation(.spring(response: 0.45, dampingFraction: 0.8), value: progress)

            VStack(spacing: -1) {
                Text("\(passed)")
                    .font(.system(size: size * 0.29, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(WWTheme.inkPrimary)
                Text("/\(total)")
                    .font(.system(size: size * 0.19, weight: .semibold, design: .monospaced))
                    .foregroundStyle(WWTheme.inkSecondary)
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Styled Input Row Helpers

struct WWFieldContainer<Content: View>: View {
    let label: String
    var hint: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(label)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(WWTheme.inkSecondary)
                Spacer()
                if let hint {
                    Text(hint)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(WWTheme.inkSecondary.opacity(0.85))
                }
            }

            content
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(WWTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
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
                    .font(.system(size: 10, weight: .bold))
            }
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4.5)
        .background(
            filled ? color : color.opacity(0.13),
            in: Capsule()
        )
        .foregroundStyle(filled ? Color.white : color)
    }
}

// MARK: - Floating Toast Banner

struct WWToastBanner: View {
    let message: String
    var systemImage: String = "checkmark.circle.fill"
    var tint: Color = WWTheme.emerald

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(tint)
            Text(message)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(WWTheme.inkPrimary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(WWTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(tint.opacity(0.35), lineWidth: 1.2)
        )
        .shadow(color: Color.black.opacity(0.12), radius: 12, x: 0, y: 4)
    }
}

// MARK: - Utility Provider Visual Helpers

extension MeterUtilityProvider {
    var accentColor: Color {
        switch self {
        case .ladwpElectric: return WWTheme.cobalt
        case .ladwpWater: return WWTheme.cyan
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
