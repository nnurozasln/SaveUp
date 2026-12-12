
import SwiftUI
import UserNotifications

struct ContentView: View {

    @StateObject private var store = FinanceStore.forLaunch()

    @Environment(\.scenePhase) private var scenePhase

    @State private var selectedTab = 0
    @State private var showSettings = false
    @StateObject private var tour = TourController()

    var body: some View {

        TabView(selection: $selectedTab) {

            // MARK: - Home

            NavigationStack {

                // HomeView hides the navigation bar, so a toolbar
                // button would never be visible. Use a top inset instead.
                HomeView()
                    .safeAreaInset(edge: .top, spacing: 0) {

                        HStack {

                            Spacer()

                            Button {

                                showSettings = true

                            } label: {

                                Image(systemName: "gearshape")
                                    .font(.title3)
                                    .frame(width: 44, height: 36)
                            }
                            .accessibilityLabel("Settings")
                            .tourAnchor("home.settings")
                        }
                        .padding(.horizontal, 12)
                        .background(SaveUpStyle.pageBackground)
                    }
            }
            .tabItem {
                Label("Home", systemImage: "house.fill")
            }
            .tag(0)

            // MARK: - Activity

            NavigationStack {

                ActivityView()
            }
            .tabItem {
                Label(
                    "Activity",
                    systemImage: "list.bullet.rectangle"
                )
            }
            .tag(1)

            // MARK: - Plan

            NavigationStack {

                PlanView()
            }
            .tabItem {
                Label("Plan", systemImage: "target")
            }
            .tag(2)

            // MARK: - Insights

            NavigationStack {

                InsightsView()
            }
            .tabItem {
                Label(
                    "Insights",
                    systemImage: "chart.bar.xaxis"
                )
            }
            .tag(3)
        }
        .environmentObject(store)
        .environmentObject(tour)
        .tint(SaveUpStyle.accent)
        .preferredColorScheme(store.preferences.theme.colorScheme)

        // MARK: - Guided Tour

        .overlayPreferenceValue(TourAnchorKey.self) { anchors in
            TourOverlay(tour: tour, anchors: anchors)
                .environmentObject(store)
        }
        .onChange(of: tour.index) { _, _ in
            if let step = tour.current, selectedTab != step.tab {
                selectedTab = step.tab
            }
        }
        .onChange(of: tour.isActive) { _, active in
            if active, let step = tour.current { selectedTab = step.tab }
        }

        // MARK: - Settings

        .sheet(isPresented: $showSettings) {

            NavigationStack {

                SettingsView()
                    .toolbar {

                        ToolbarItem(
                            placement: .confirmationAction
                        ) {

                            Button("Done") {
                                showSettings = false
                            }
                        }
                    }
            }
            .environmentObject(store)
            .environmentObject(tour)
            .tint(SaveUpStyle.accent)
            .preferredColorScheme(store.preferences.theme.colorScheme)
        }
        // "How to use SaveUp" in Settings closes Settings, then starts the tour.
        .onChange(of: showSettings) { _, isShowing in
            if !isShowing && tour.replayRequested {
                tour.replayRequested = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    tour.start()
                }
            }
        }

        // MARK: - Storage Errors

        .alert(
            "Storage problem",
            isPresented: Binding(
                get: { store.storageError != nil },
                set: { if !$0 { store.clearStorageError() } }
            )
        ) {
            Button("OK", role: .cancel) {
                store.clearStorageError()
            }
        } message: {
            Text(store.storageError ?? "")
        }

        // MARK: - Automatic Transactions

        .onAppear {

            UNUserNotificationCenter.current().delegate =
                ReminderNotificationDelegate.shared

            // The guided tour runs once, on first launch.
            tour.onFinish = { [store] in
                if !store.preferences.onboardingCompleted {
                    var preferences = store.preferences
                    preferences.onboardingCompleted = true
                    store.updatePreferences(preferences)
                }
            }
            let skipGuide = ProcessInfo.processInfo.arguments
                .contains("-UITestSkipOnboarding")
            if !store.preferences.onboardingCompleted && !skipGuide && !tour.isActive {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    tour.start()
                }
            }

            store.processRecurringTransactions()
            Task { await store.refreshExchangeRates() }
            Task { await ReminderScheduler.refresh(from: store) }
        }

        .onChange(of: scenePhase) { _, newPhase in

            if newPhase == .active {

                store.processRecurringTransactions()
                Task { await store.refreshExchangeRates() }
                Task { await ReminderScheduler.refresh(from: store) }
            }
        }

        // MARK: - Reminders

        .onChange(of: store.reminderSignature) { _, _ in
            Task { await ReminderScheduler.refresh(from: store) }
        }
    }
}
