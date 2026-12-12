//
//  Reminders.swift
//  SaveUp
//
//  Local reminder notifications for recurring income and expenses,
//  e.g. "Bugün Maaş günü" on the morning salary is expected.
//

import Foundation
import UserNotifications
import UIKit
import SwiftUI

/// Picks Turkish or English text from the device language.
enum SaveUpText {

    static var isTurkish: Bool {
        Locale.preferredLanguages.first?.hasPrefix("tr") ?? false
    }

    static func t(_ english: String, _ turkish: String) -> String {
        isTurkish ? turkish : english
    }
}

/// One notification the app wants to have scheduled.
struct PlannedReminder: Equatable {
    let id: String
    let fireDate: Date
    let title: String
    let body: String
}

// MARK: - Planning

extension FinanceStore {

    static let reminderIDPrefix = "saveup.reminder."
    static let reminderHour = 9

    /// Changes whenever something that affects reminders changes, so the
    /// app can reschedule notifications only when needed.
    var reminderSignature: String {
        let plans = recurringInstructions
            .filter { $0.reminderEnabled }
            .map {
                "\($0.id)|\($0.name)|\($0.amount)|\($0.frequency)|\($0.startDate.timeIntervalSince1970)|\($0.endDate?.timeIntervalSince1970 ?? 0)|\($0.isPaused)|\($0.reminderDaysBefore)|\($0.skippedDates.count)"
            }
            .joined(separator: ";")
        return "\(preferences.notificationsEnabled)|\(preferences.hideBalances)|\(plans)"
    }

    /// The reminders to schedule from `now`: each upcoming occurrence of a
    /// plan with reminders on, at 9:00 on the day (or N days before).
    /// iOS keeps at most 64 pending notifications, so the nearest `limit`
    /// are returned.
    func upcomingReminders(
        now: Date = Date(),
        horizonDays: Int = 62,
        limit: Int = 60
    ) -> [PlannedReminder] {

        guard preferences.notificationsEnabled else { return [] }

        let calendar = Calendar.current
        guard let horizon = calendar.date(
            byAdding: .day, value: horizonDays, to: now
        ) else { return [] }

        var result: [PlannedReminder] = []

        for plan in recurringInstructions
        where plan.reminderEnabled && !plan.isPaused {

            if let account = account(plan.accountID), account.isArchived {
                continue
            }

            let daysBefore = max(0, plan.reminderDaysBefore)

            for date in scheduledDates(for: plan, until: horizon) {

                let skipped = plan.skippedDates.contains {
                    calendar.isDate($0, inSameDayAs: date)
                }
                if skipped { continue }

                guard let day = calendar.date(
                        byAdding: .day, value: -daysBefore, to: date
                      ),
                      let fire = calendar.date(
                        bySettingHour: Self.reminderHour,
                        minute: 0, second: 0, of: day
                      ),
                      fire > now
                else { continue }

                let dayKey = Int(calendar.startOfDay(for: date).timeIntervalSince1970)
                result.append(
                    PlannedReminder(
                        id: "\(Self.reminderIDPrefix)\(plan.id.uuidString).\(dayKey)",
                        fireDate: fire,
                        title: reminderTitle(plan, daysBefore: daysBefore),
                        body: reminderBody(plan)
                    )
                )
            }
        }

        return Array(
            result.sorted { $0.fireDate < $1.fireDate }.prefix(limit)
        )
    }

    private func reminderTitle(
        _ plan: RecurringInstruction,
        daysBefore: Int
    ) -> String {

        let name = plan.name
        let isIncome = plan.kind == .income

        if daysBefore == 0 {
            return isIncome
                ? SaveUpText.t("\(name) is due today", "Bugün \(name) günü")
                : SaveUpText.t("\(name) payment is due today", "Bugün \(name) ödeme günü")
        }

        return isIncome
            ? SaveUpText.t(
                "\(name) is due in \(daysBefore) day\(daysBefore == 1 ? "" : "s")",
                "\(daysBefore) gün sonra \(name) günü")
            : SaveUpText.t(
                "\(name) payment is due in \(daysBefore) day\(daysBefore == 1 ? "" : "s")",
                "\(daysBefore) gün sonra \(name) ödeme günü")
    }

    private func reminderBody(_ plan: RecurringInstruction) -> String {

        // With "Hide balances" on, amounts stay off the lock screen.
        if preferences.hideBalances {
            return plan.kind == .income
                ? SaveUpText.t("Open SaveUp to record it.", "Kaydetmek için SaveUp'ı aç.")
                : SaveUpText.t("Open SaveUp to record the payment.", "Ödemeyi kaydetmek için SaveUp'ı aç.")
        }

        let amount = money(plan.amount, currency: plan.currency)
        return plan.kind == .income
            ? SaveUpText.t("Expected: \(amount)", "Beklenen tutar: \(amount)")
            : SaveUpText.t("Amount: \(amount)", "Tutar: \(amount)")
    }

    /// Turns reminders on for the app, asking iOS for permission first.
    /// Returns false when the user has not allowed notifications.
    @discardableResult
    func enableReminders() async -> Bool {
        let allowed = await ReminderScheduler.requestPermission()
        if allowed && !preferences.notificationsEnabled {
            var updated = preferences
            updated.notificationsEnabled = true
            updatePreferences(updated)
        }
        return allowed
    }
}

// MARK: - Scheduling

enum ReminderScheduler {

    static var center: UNUserNotificationCenter { .current() }

    /// Asks for permission if the user has not decided yet.
    static func requestPermission() async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await center.requestAuthorization(
                options: [.alert, .sound, .badge]
            )) ?? false
        default:
            return false
        }
    }

    static func isDenied() async -> Bool {
        await center.notificationSettings().authorizationStatus == .denied
    }

    /// Replaces SaveUp's pending reminders with `reminders`.
    static func sync(_ reminders: [PlannedReminder]) async {

        let pending = await center.pendingNotificationRequests()
        let stale = pending
            .map(\.identifier)
            .filter { $0.hasPrefix(FinanceStore.reminderIDPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: stale)

        guard !reminders.isEmpty else { return }

        let calendar = Calendar.current
        for reminder in reminders {
            let content = UNMutableNotificationContent()
            content.title = reminder.title
            content.body = reminder.body
            content.sound = .default

            let components = calendar.dateComponents(
                [.year, .month, .day, .hour, .minute, .second],
                from: reminder.fireDate
            )
            let request = UNNotificationRequest(
                identifier: reminder.id,
                content: content,
                trigger: UNCalendarNotificationTrigger(
                    dateMatching: components, repeats: false
                )
            )
            try? await center.add(request)
        }
    }

    /// Unit tests run inside the app; the app must not reschedule
    /// (and so remove) the notifications those tests create.
    static let isHostingUnitTests =
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    /// Reschedules from the store when notifications are allowed.
    static func refresh(from store: FinanceStore) async {
        guard !isHostingUnitTests else { return }
        let settings = await center.notificationSettings()
        let allowed = [.authorized, .provisional, .ephemeral]
            .contains(settings.authorizationStatus)
        await sync(allowed ? store.upcomingReminders() : [])
    }

    static func openSystemSettings() {
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}

/// Shows reminders while SaveUp is open, too.
final class ReminderNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {

    static let shared = ReminderNotificationDelegate()

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
}

// MARK: - Form section

/// "Remind me" controls for a recurring income or expense form.
struct ReminderFormSection: View {

    @EnvironmentObject private var store: FinanceStore

    @Binding var isOn: Bool
    @Binding var daysBefore: Int
    var kind: TransactionKind

    @State private var permissionDenied = false

    static let dayOptions = [0, 1, 2, 3, 7]

    var body: some View {

        Section {
            Toggle(isOn: Binding(
                get: { isOn },
                set: { value in
                    // Turning reminders on starts at "On the day".
                    if value && !isOn { daysBefore = 0 }
                    isOn = value
                    guard value else { return }
                    Task {
                        let allowed = await store.enableReminders()
                        permissionDenied = !allowed
                    }
                }
            )) {
                Label("Remind me", systemImage: "bell.badge")
            }
            .accessibilityIdentifier("reminderToggle")

            if isOn {
                Picker("When", selection: $daysBefore) {
                    ForEach(Self.dayOptions, id: \.self) { days in
                        Text(Self.label(for: days)).tag(days)
                    }
                }
            }

            if isOn && permissionDenied {
                Button("Allow notifications in Settings") {
                    ReminderScheduler.openSystemSettings()
                }
                .font(.footnote)
            }
        } header: {
            Text("Reminder")
        } footer: {
            Text(
                kind == .income
                ? "Get a notification at 9:00 when this income is expected, e.g. on salary day."
                : "Get a notification at 9:00 before this payment is due."
            )
        }
        .task {
            if isOn { permissionDenied = await ReminderScheduler.isDenied() }
        }
    }

    static func label(for days: Int) -> String {
        switch days {
        case 0: return "On the day"
        case 1: return "1 day before"
        default: return "\(days) days before"
        }
    }
}
