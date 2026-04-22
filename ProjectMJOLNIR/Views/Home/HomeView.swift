import SwiftData
import SwiftUI

struct HomeView: View {
    @Query(sort: \WorkoutSession.startedAt, order: .reverse)
    private var sessions: [WorkoutSession]

    private var volumeGroups: [MuscleGroup] {
        MuscleGroup.allCases.filter { $0 != .heart }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        header
                        VitruvianReadinessView(sessions: sessions)
                            .frame(maxWidth: .infinity)
                            .frame(height: 390)
                            .hudPanel()
                        muscleVolumePanel
                        cardiovascularPanel
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 12)
                    .padding(.bottom, 20)
                }
                .scrollIndicators(.hidden)
                .toolbar(.hidden, for: .navigationBar)
            }
        }
        .tint(AppTheme.green)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("MJOLNIR")
                .font(.system(size: 12, weight: .bold))
                .tracking(3)
                .foregroundStyle(AppTheme.green)
            Text("Readiness")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(AppTheme.text)
        }
    }

    private var muscleVolumePanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("7-Day Muscle Volume")
                .font(.headline)
                .foregroundStyle(AppTheme.text)

            VStack(spacing: 10) {
                ForEach(volumeGroups.indices, id: \.self) { index in
                    let group = volumeGroups[index]
                    NavigationLink {
                        MuscleGroupAnalyticsView(group: group, sessions: sessions)
                    } label: {
                        HStack(spacing: 10) {
                            Text(group.label)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppTheme.text)

                            Spacer()

                            Text(formatVolume(sevenDayVolume(for: group)))
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(AppTheme.greenSoft)

                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(AppTheme.mutedText)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < volumeGroups.count - 1 {
                        Divider()
                            .overlay(AppTheme.line)
                    }
                }
            }
        }
        .hudPanel()
    }

    private var cardiovascularPanel: some View {
        let value = ReadinessCalculator.cardiovascularReadiness(sessions: sessions)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Cardiovascular")
                    .font(.headline)
                    .foregroundStyle(AppTheme.text)

                Spacer()

                Text("\(Int(value * 100))%")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(readinessColor(value))
            }

            ProgressView(value: value)
                .tint(readinessColor(value))
                .accessibilityLabel("Cardiovascular readiness")
                .accessibilityValue("\(Int(value * 100)) percent")
        }
        .hudPanel()
    }

    private func sevenDayVolume(for group: MuscleGroup) -> Double {
        ReadinessCalculator.muscleGroupVolume(for: group, sessions: sessions, withinDays: 7)
    }

    private func formatVolume(_ value: Double) -> String {
        "\(Int(value.rounded()).formatted(.number))"
    }

    private func readinessColor(_ value: Double) -> Color {
        Color(
            red: 0.94 * (1 - value) + 0.13 * value,
            green: 0.18 * (1 - value) + 0.82 * value,
            blue: 0.15 * (1 - value) + 0.45 * value
        )
    }
}

private struct VitruvianReadinessView: View {
    let sessions: [WorkoutSession]

    private let imageAspectRatio: CGFloat = 1132 / 1390

    // Coordinates are percentages of the full anatomy image, not hard-coded pixels.
    // Example: x 0.50 is the horizontal center, y 0.24 is 24% from the top.
    private let markers: [ReadinessMarker] = [
        ReadinessMarker(group: .traps, x: 0.50, y: 0.24),
        ReadinessMarker(group: .delts, x: 0.39, y: 0.27),
        ReadinessMarker(group: .biceps, x: 0.30, y: 0.27),
        ReadinessMarker(group: .triceps, x: 0.70, y: 0.28),
        ReadinessMarker(group: .forearms, x: 0.77, y: 0.28),
        ReadinessMarker(group: .chest, x: 0.48, y: 0.31),
        ReadinessMarker(group: .abs, x: 0.50, y: 0.40),
        ReadinessMarker(group: .quads, x: 0.43, y: 0.54),
        ReadinessMarker(group: .hamstrings, x: 0.58, y: 0.57),
        ReadinessMarker(group: .glutes, x: 0.50, y: 0.48),
        ReadinessMarker(group: .calves, x: 0.40, y: 0.71),
        ReadinessMarker(group: .heart, x: 0.54, y: 0.32)
    ]

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let imageFrame = fittedImageFrame(in: size)

            ZStack {
                Image("AnatomyReadiness")
                    .resizable()
                    .scaledToFit()
                    .frame(width: imageFrame.width, height: imageFrame.height)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(AppTheme.line.opacity(0.7), lineWidth: 1)
                    )
                    .shadow(color: AppTheme.green.opacity(0.18), radius: 12)
                    .position(x: imageFrame.midX, y: imageFrame.midY)

                ForEach(markers) { marker in
                    let readiness = ReadinessCalculator.readiness(for: marker.group, sessions: sessions)
                    MuscleReadinessNode(group: marker.group, readiness: readiness)
                        .position(marker.point(in: imageFrame))
                }
            }
        }
    }

    private func fittedImageFrame(in size: CGSize) -> CGRect {
        let widthByHeight = size.height * imageAspectRatio
        let imageWidth = min(size.width, widthByHeight)
        let imageHeight = imageWidth / imageAspectRatio
        return CGRect(
            x: (size.width - imageWidth) / 2,
            y: (size.height - imageHeight) / 2,
            width: imageWidth,
            height: imageHeight
        )
    }
}

private struct ReadinessMarker: Identifiable {
    let group: MuscleGroup
    let x: CGFloat
    let y: CGFloat

    var id: MuscleGroup { group }

    func point(in frame: CGRect) -> CGPoint {
        CGPoint(
            x: frame.minX + frame.width * x,
            y: frame.minY + frame.height * y
        )
    }
}

private struct MuscleReadinessNode: View {
    let group: MuscleGroup
    let readiness: Double

    var body: some View {
        Circle()
            .fill(LinearGradient.readiness(readiness))
            .overlay(Circle().stroke(AppTheme.background, lineWidth: 2))
            .shadow(color: AppTheme.green.opacity(0.35), radius: 7)
            .frame(width: group == .heart ? 16 : 12, height: group == .heart ? 16 : 12)
            .accessibilityLabel("\(group.label) readiness \(Int(readiness * 100)) percent")
    }
}

private struct MuscleGroupAnalyticsView: View {
    let group: MuscleGroup
    let sessions: [WorkoutSession]

    private var sevenDayVolume: Double {
        ReadinessCalculator.muscleGroupVolume(for: group, sessions: sessions, withinDays: 7)
    }

    private var thirtyDayVolume: Double {
        ReadinessCalculator.muscleGroupVolume(for: group, sessions: sessions, withinDays: 30)
    }

    private var allTimeVolume: Double {
        ReadinessCalculator.muscleGroupVolume(for: group, sessions: sessions)
    }

    private var perExerciseAnalytics: [ExerciseVolumeAnalytics] {
        ReadinessCalculator.exerciseAnalytics(for: group, sessions: sessions)
    }

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    summaryPanel
                    exercisePanel
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle("\(group.label) Analytics")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private var summaryPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Volume")
                .font(.headline)
                .foregroundStyle(AppTheme.text)

            VolumeMetricRow(label: "7-Day", value: sevenDayVolume)
            VolumeMetricRow(label: "30-Day", value: thirtyDayVolume)
            VolumeMetricRow(label: "All-Time", value: allTimeVolume)
        }
        .hudPanel()
    }

    private var exercisePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Per-Exercise PRs")
                .font(.headline)
                .foregroundStyle(AppTheme.text)

            if perExerciseAnalytics.isEmpty {
                Text("No completed workout volume recorded for this muscle group yet.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.mutedText)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ForEach(perExerciseAnalytics) { analytics in
                    MuscleExerciseAnalyticsCard(analytics: analytics)
                }
            }
        }
    }
}

private struct VolumeMetricRow: View {
    let label: String
    let value: Double

    var body: some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(AppTheme.mutedText)

            Spacer()

            Text(formatVolume(value))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(AppTheme.greenSoft)
        }
    }

    private func formatVolume(_ value: Double) -> String {
        "\(Int(value.rounded()).formatted(.number))"
    }
}

private struct MuscleExerciseAnalyticsCard: View {
    let analytics: ExerciseVolumeAnalytics

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(analytics.exerciseName)
                .font(.headline)
                .foregroundStyle(AppTheme.text)

            HStack(spacing: 12) {
                exerciseVolumeMetric(label: "7D", value: analytics.sevenDayVolume)
                exerciseVolumeMetric(label: "30D", value: analytics.thirtyDayVolume)
                exerciseVolumeMetric(label: "ALL", value: analytics.allTimeVolume)
            }

            Text("Weight PR: \(formatWeight(analytics.weightPR))")
                .font(.caption)
                .foregroundStyle(AppTheme.mutedText)

            Text("Set Volume PR: \(formatVolume(analytics.setVolumePR))")
                .font(.caption)
                .foregroundStyle(AppTheme.mutedText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .hudPanel()
    }

    private func exerciseVolumeMetric(label: String, value: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2.weight(.bold))
                .foregroundStyle(AppTheme.mutedText)
            Text(formatVolume(value))
                .font(.caption.monospacedDigit())
                .foregroundStyle(AppTheme.greenSoft)
        }
    }

    private func formatWeight(_ value: Double?) -> String {
        guard let value, value > 0 else { return "--" }

        if value.rounded() == value {
            return "\(Int(value))"
        }

        return value.formatted(.number.precision(.fractionLength(1)))
    }

    private func formatVolume(_ value: Double) -> String {
        "\(Int(value.rounded()).formatted(.number))"
    }
}
