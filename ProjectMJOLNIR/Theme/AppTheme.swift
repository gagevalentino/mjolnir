import SwiftUI

enum AppTheme {
    static let background = Color(red: 0.02, green: 0.05, blue: 0.04)
    static let panel = Color(red: 0.04, green: 0.12, blue: 0.09)
    static let panelElevated = Color(red: 0.06, green: 0.18, blue: 0.13)
    static let green = Color(red: 0.13, green: 0.82, blue: 0.45)
    static let greenSoft = Color(red: 0.42, green: 0.96, blue: 0.63)
    static let amber = Color(red: 1.0, green: 0.72, blue: 0.22)
    static let red = Color(red: 0.94, green: 0.18, blue: 0.15)
    static let text = Color(red: 0.90, green: 0.98, blue: 0.93)
    static let mutedText = Color(red: 0.55, green: 0.70, blue: 0.62)
    static let line = Color(red: 0.19, green: 0.56, blue: 0.36).opacity(0.45)
}

struct PRBadge: View {
    let kind: ExercisePRKind

    var body: some View {
        Text(kind.shortLabel)
            .font(.caption2.weight(.heavy))
            .foregroundStyle(badgeText)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(badgeFill)
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(borderColor, lineWidth: 1)
                    )
            )
            .accessibilityLabel(kind.accessibilityLabel)
    }

    private var badgeFill: Color {
        switch kind {
        case .weight:
            return AppTheme.amber.opacity(0.2)
        case .volume:
            return AppTheme.green.opacity(0.2)
        }
    }

    private var badgeText: Color {
        switch kind {
        case .weight:
            return AppTheme.amber
        case .volume:
            return AppTheme.green
        }
    }

    private var borderColor: Color {
        switch kind {
        case .weight:
            return AppTheme.amber.opacity(0.55)
        case .volume:
            return AppTheme.green.opacity(0.55)
        }
    }
}

struct HUDPanel: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(AppTheme.panel.opacity(0.92))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(AppTheme.line, lineWidth: 1)
                    )
            )
    }
}

struct HUDButtonStyle: ButtonStyle {
    var isPrimary = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(isPrimary ? Color.black : AppTheme.text)
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isPrimary ? AppTheme.green : AppTheme.panelElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(AppTheme.line, lineWidth: 1)
                    )
            )
            .opacity(configuration.isPressed ? 0.72 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

extension View {
    func hudPanel() -> some View {
        modifier(HUDPanel())
    }
}

extension LinearGradient {
    static func readiness(_ value: Double) -> LinearGradient {
        let clamped = min(max(value, 0), 1)
        let color = Color(
            red: 0.94 * (1 - clamped) + 0.13 * clamped,
            green: 0.18 * (1 - clamped) + 0.82 * clamped,
            blue: 0.15 * (1 - clamped) + 0.45 * clamped
        )

        return LinearGradient(
            colors: [color.opacity(0.72), color],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
