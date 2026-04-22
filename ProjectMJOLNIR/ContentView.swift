import SwiftUI

struct ContentView: View {
    @State private var selectedTab: AppTab = .home

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()

            VStack(spacing: 0) {
                selectedTabView
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()

                MjolnirTabBar(selectedTab: $selectedTab)
            }
        }
    }

    @ViewBuilder
    private var selectedTabView: some View {
        switch selectedTab {
        case .home:
            HomeView()
        case .calendar:
            CalendarView()
        case .gymMode:
            GymModeView()
        }
    }
}

private enum AppTab: String, CaseIterable, Identifiable {
    case home
    case calendar
    case gymMode

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home:
            "Home"
        case .calendar:
            "Calendar"
        case .gymMode:
            "Gym Mode"
        }
    }

    var icon: String {
        switch self {
        case .home:
            "figure.strengthtraining.traditional"
        case .calendar:
            "calendar"
        case .gymMode:
            "mic.circle.fill"
        }
    }
}

private struct MjolnirTabBar: View {
    @Binding var selectedTab: AppTab

    var body: some View {
        HStack(spacing: 8) {
            ForEach(AppTab.allCases) { tab in
                Button {
                    selectedTab = tab
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 20, weight: .semibold))
                        Text(tab.title)
                            .font(.system(size: 12, weight: .bold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(selectedTab == tab ? AppTheme.green : AppTheme.mutedText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(selectedTab == tab ? AppTheme.panelElevated : Color.clear)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .background(
            Rectangle()
                .fill(AppTheme.background.opacity(0.98))
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(AppTheme.line)
                        .frame(height: 1)
                }
        )
    }
}

#Preview {
    ContentView()
}
