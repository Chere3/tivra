import SwiftUI

enum FFSpacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 20
    static let xl: CGFloat = 28
}

enum FFRadius {
    static let card: CGFloat = 16
    static let pill: CGFloat = 12
}

struct GlassCard<Content: View>: View {
    var padding: CGFloat = FFSpacing.md
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: FFRadius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: FFRadius.card, style: .continuous)
                    .stroke(.white.opacity(0.14), lineWidth: 1)
            )
    }
}

struct PhaseBadge: View {
    let phase: PomodoroPhase

    var body: some View {
        Label(phase.title, systemImage: phase.symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(phase.tint)
            .padding(.horizontal, FFSpacing.sm)
            .padding(.vertical, FFSpacing.xs)
            .background(phase.tint.opacity(0.12), in: Capsule())
    }
}

struct TimerRingView: View {
    let progress: Double
    let timeString: String
    let tint: Color
    var size: CGFloat = 250

    var body: some View {
        ZStack {
            Circle()
                .stroke(.tertiary.opacity(0.35), lineWidth: 12)

            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    AngularGradient(colors: [tint.opacity(0.6), tint], center: .center),
                    style: StrokeStyle(lineWidth: 12, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            VStack(spacing: FFSpacing.xs) {
                Text(timeString)
                    .font(.system(size: size * 0.2, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text("remaining")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .animation(.easeInOut(duration: 0.2), value: progress)
    }
}
