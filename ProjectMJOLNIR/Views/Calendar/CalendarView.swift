import SwiftData
import SwiftUI

enum CalendarDisplayMode: String, CaseIterable, Identifiable {
    case month = "Month"
    case week = "Week"

    var id: String { rawValue }
}

struct CalendarView: View {
    @Query(sort: \WorkoutSession.startedAt, order: .reverse)
    private var sessions: [WorkoutSession]

    @State private var selectedDate = Date()
    @State private var displayedMonth = Date()
    @State private var mode: CalendarDisplayMode = .month

    private let calendar = Foundation.Calendar.current

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 16) {
                        Picker("Calendar mode", selection: $mode) {
                            ForEach(CalendarDisplayMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)

                        if mode == .month {
                            monthHeader
                            MonthGrid(
                                displayedMonth: displayedMonth,
                                selectedDate: $selectedDate,
                                sessions: sessions
                            )
                            .hudPanel()
                        } else {
                            WeekStrip(
                                selectedDate: $selectedDate,
                                sessions: sessions
                            )
                            .hudPanel()
                        }

                        WeeklySummaryCard(date: selectedDate, sessions: sessions)
                            .hudPanel()

                        DayDetail(date: selectedDate, sessions: sessions)
                            .hudPanel()
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 12)
                    .padding(.bottom, 20)
                }
                .scrollIndicators(.hidden)
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var monthHeader: some View {
        HStack {
            Button {
                displayedMonth = calendar.date(byAdding: .month, value: -1, to: displayedMonth) ?? displayedMonth
            } label: {
                Image(systemName: "chevron.left")
            }

            Spacer()

            Text(displayedMonth.formatted(.dateTime.month(.wide).year()))
                .font(.headline)
                .foregroundStyle(AppTheme.text)

            Spacer()

            Button {
                displayedMonth = calendar.date(byAdding: .month, value: 1, to: displayedMonth) ?? displayedMonth
            } label: {
                Image(systemName: "chevron.right")
            }
        }
        .foregroundStyle(AppTheme.green)
    }
}

private struct MonthGrid: View {
    let displayedMonth: Date
    @Binding var selectedDate: Date
    let sessions: [WorkoutSession]

    private let calendar = Foundation.Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 7)

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                ForEach(calendar.shortWeekdaySymbols, id: \.self) { day in
                    Text(day)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppTheme.mutedText)
                        .frame(maxWidth: .infinity)
                }
            }

            let days = daysForDisplayedMonth()
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(days.indices, id: \.self) { index in
                    let date = days[index]
                    if let date {
                        CalendarDayCell(
                            date: date,
                            isSelected: calendar.isDate(date, inSameDayAs: selectedDate),
                            exerciseCount: exerciseCount(on: date)
                        )
                        .onTapGesture {
                            selectedDate = date
                        }
                    } else {
                        Color.clear
                            .aspectRatio(1, contentMode: .fit)
                    }
                }
            }
        }
    }

    private func daysForDisplayedMonth() -> [Date?] {
        guard let monthInterval = calendar.dateInterval(of: .month, for: displayedMonth),
              let dayRange = calendar.range(of: .day, in: .month, for: displayedMonth) else {
            return []
        }

        let firstWeekday = calendar.component(.weekday, from: monthInterval.start)
        let prefixCount = firstWeekday - calendar.firstWeekday
        let normalizedPrefix = prefixCount < 0 ? prefixCount + 7 : prefixCount

        let dates = dayRange.compactMap { day -> Date? in
            calendar.date(byAdding: .day, value: day - 1, to: monthInterval.start)
        }

        return Array(repeating: nil, count: normalizedPrefix) + dates
    }

    private func exerciseCount(on date: Date) -> Int {
        completedSessions(sessions, on: date, calendar: calendar)
            .reduce(0) { total, session in
                total + session.exercises.count
            }
    }
}

private struct WeekStrip: View {
    @Binding var selectedDate: Date
    let sessions: [WorkoutSession]

    private let calendar = Foundation.Calendar.current

    var body: some View {
        HStack(spacing: 8) {
            ForEach(weekDates(), id: \.self) { date in
                CalendarDayCell(
                    date: date,
                    isSelected: calendar.isDate(date, inSameDayAs: selectedDate),
                    exerciseCount: exerciseCount(on: date),
                    showsWeekday: true
                )
                .onTapGesture {
                    selectedDate = date
                }
            }
        }
    }

    private func weekDates() -> [Date] {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: selectedDate) else {
            return []
        }

        return (0..<7).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: week.start)
        }
    }

    private func exerciseCount(on date: Date) -> Int {
        completedSessions(sessions, on: date, calendar: calendar)
            .reduce(0) { total, session in
                total + session.exercises.count
            }
    }
}

private struct CalendarDayCell: View {
    let date: Date
    let isSelected: Bool
    let exerciseCount: Int
    var showsWeekday = false

    var body: some View {
        VStack(spacing: 5) {
            if showsWeekday {
                Text(date.formatted(.dateTime.weekday(.abbreviated)))
                    .font(.caption2.weight(.bold))
                    .lineLimit(1)
            }

            Text(date.formatted(.dateTime.day()))
                .font(.callout.weight(.bold))
                .monospacedDigit()

            ExerciseCountBadge(count: exerciseCount, isSelected: isSelected)
        }
        .foregroundStyle(isSelected ? Color.black : AppTheme.text)
        .frame(maxWidth: .infinity)
        .aspectRatio(1, contentMode: .fit)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? AppTheme.green : AppTheme.panelElevated.opacity(0.7))
        )
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        let exerciseWord = exerciseCount == 1 ? "exercise" : "exercises"
        return "\(date.formatted(.dateTime.weekday(.wide).month(.wide).day())), \(exerciseCount) \(exerciseWord)"
    }
}

private struct ExerciseCountBadge: View {
    let count: Int
    let isSelected: Bool

    var body: some View {
        Text("\(count)")
            .font(.caption2.weight(.heavy))
            .monospacedDigit()
            .foregroundStyle(badgeText)
            .frame(minWidth: 24, minHeight: 18)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(badgeFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(isSelected ? Color.black.opacity(0.45) : AppTheme.line, lineWidth: 1)
                    )
            )
    }

    private var badgeFill: Color {
        if count > 0 {
            return isSelected ? Color.black : AppTheme.green
        }
        return AppTheme.red
    }

    private var badgeText: Color {
        if count > 0 {
            return isSelected ? AppTheme.green : Color.black
        }
        return Color.white
    }
}

private struct WeeklySummaryCard: View {
    let date: Date
    let sessions: [WorkoutSession]

    private let calendar = Foundation.Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 2)

    var body: some View {
        let weekSessions = sessionsForWeek()

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Weekly summary")
                        .font(.headline)
                        .foregroundStyle(AppTheme.text)
                    Text(weekRangeLabel)
                        .font(.caption)
                        .foregroundStyle(AppTheme.mutedText)
                }

                Spacer()
            }

            LazyVGrid(columns: columns, spacing: 10) {
                SummaryMetricTile(value: "\(weekSessions.count)", label: "Workouts")
                SummaryMetricTile(value: "\(exerciseCount(in: weekSessions))", label: "Exercises")
                SummaryMetricTile(value: "\(setCount(in: weekSessions))", label: "Sets")
                SummaryMetricTile(value: "\(minuteCount(in: weekSessions))", label: "Minutes")
            }

            Text(topMuscleGroups(in: weekSessions))
                .font(.caption)
                .foregroundStyle(AppTheme.mutedText)
        }
    }

    private func sessionsForWeek() -> [WorkoutSession] {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: date) else { return [] }

        return sessions.filter { session in
            session.status == .completed && week.contains(session.startedAt)
        }
    }

    private var weekRangeLabel: String {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: date) else {
            return date.formatted(.dateTime.month(.abbreviated).day())
        }

        let end = calendar.date(byAdding: .day, value: -1, to: week.end) ?? week.end
        return "\(week.start.formatted(.dateTime.month(.abbreviated).day())) - \(end.formatted(.dateTime.month(.abbreviated).day()))"
    }

    private func exerciseCount(in sessions: [WorkoutSession]) -> Int {
        sessions.reduce(0) { $0 + $1.exercises.count }
    }

    private func setCount(in sessions: [WorkoutSession]) -> Int {
        sessions.reduce(0) { total, session in
            total + session.exercises.reduce(0) { $0 + $1.sets.count }
        }
    }

    private func minuteCount(in sessions: [WorkoutSession]) -> Int {
        sessions.reduce(0) { $0 + workoutMinutes(for: $1) }
    }

    private func topMuscleGroups(in sessions: [WorkoutSession]) -> String {
        var counts: [String: Int] = [:]

        for session in sessions {
            for exercise in session.exercises {
                for group in exercise.muscleGroups {
                    counts[group.capitalized, default: 0] += max(exercise.sets.count, 1)
                }
            }
        }

        let leaders = counts
            .sorted {
                if $0.value == $1.value {
                    return $0.key < $1.key
                }
                return $0.value > $1.value
            }
            .prefix(3)
            .map { "\($0.key) \($0.value)" }

        return leaders.isEmpty ? "No muscle group data for this week yet." : "Most trained: \(leaders.joined(separator: " | "))"
    }
}

private struct SummaryMetricTile: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.title3.weight(.heavy))
                .monospacedDigit()
                .foregroundStyle(AppTheme.green)
            Text(label)
                .font(.caption)
                .foregroundStyle(AppTheme.mutedText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(AppTheme.panelElevated)
        )
    }
}

private struct DayDetail: View {
    let date: Date
    let sessions: [WorkoutSession]

    private let calendar = Foundation.Calendar.current

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(date.formatted(.dateTime.weekday(.wide).month(.wide).day().year()))
                    .font(.headline)
                    .foregroundStyle(AppTheme.text)

                Spacer()

                let count = sessionsForDate().count
                Text("\(count)")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(count > 0 ? AppTheme.green : AppTheme.mutedText)
            }

            let daySessions = sessionsForDate()
            if daySessions.isEmpty {
                Text("No completed workout logged for this day.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.mutedText)
            } else {
                Text("Tap a workout for full detail and edits.")
                    .font(.caption)
                    .foregroundStyle(AppTheme.mutedText)

                ForEach(daySessions) { session in
                    NavigationLink {
                        WorkoutDetailView(session: session)
                    } label: {
                        WorkoutSummaryCard(session: session, sessions: sessions)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func sessionsForDate() -> [WorkoutSession] {
        completedSessions(sessions, on: date, calendar: calendar)
    }
}

private struct WorkoutSummaryCard: View {
    let session: WorkoutSession
    let sessions: [WorkoutSession]

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text(session.title.isEmpty ? "Workout" : session.title)
                    .font(.headline)
                    .foregroundStyle(AppTheme.text)

                Text(workoutSummary(for: session))
                    .font(.caption)
                    .foregroundStyle(AppTheme.mutedText)

                let exercises = session.exercises.sorted(by: { $0.orderIndex < $1.orderIndex })
                if exercises.isEmpty {
                    Text("No exercises logged.")
                        .font(.caption)
                        .foregroundStyle(AppTheme.mutedText)
                } else {
                    ForEach(Array(exercises.prefix(3))) { exercise in
                        let prKinds = ReadinessCalculator.prKindsForCompletedExercise(exercise, session: session, sessions: sessions)
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(exercise.name)
                                    .font(.subheadline)
                                    .foregroundStyle(AppTheme.text)
                                    .lineLimit(1)

                                if !prKinds.isEmpty {
                                    HStack(spacing: 6) {
                                        ForEach(ExercisePRKind.allCases, id: \.self) { kind in
                                            if prKinds.contains(kind) {
                                                PRBadge(kind: kind)
                                            }
                                        }
                                    }
                                }
                            }
                            Spacer()
                            Text("\(exercise.sets.count) sets")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(AppTheme.mutedText)
                        }
                    }
                }
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(AppTheme.green)
                .padding(.top, 4)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(AppTheme.panelElevated)
        )
    }
}

private func completedSessions(_ sessions: [WorkoutSession], on date: Date, calendar: Foundation.Calendar) -> [WorkoutSession] {
    sessions.filter { session in
        session.status == .completed && calendar.isDate(session.startedAt, inSameDayAs: date)
    }
}

private func workoutSummary(for session: WorkoutSession) -> String {
    let setCount = session.exercises.reduce(0) { $0 + $1.sets.count }
    return "\(session.exercises.count) exercises - \(setCount) sets - \(workoutMinutes(for: session)) min"
}

private func workoutMinutes(for session: WorkoutSession) -> Int {
    let end = session.endedAt ?? session.startedAt
    return max(Int(end.timeIntervalSince(session.startedAt) / 60), 1)
}
