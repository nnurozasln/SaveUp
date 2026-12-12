//
//  SaveUpTests.swift
//  SaveUpTests
//
//  Unit tests for the money, recurring-payment, exchange-rate and backup
//  logic. Every test uses its own UserDefaults suite and backup folder, so
//  running the tests never touches the data in the app.
//

import Testing
import Foundation
import UserNotifications
import SwiftUI
@testable import SaveUp

@MainActor
struct FinanceStoreTests {

    let cal = Calendar.current

    func daysAgo(_ n: Int) -> Date {
        cal.date(byAdding: .day, value: -n, to: cal.startOfDay(for: Date()))!
    }

    /// A store backed by throwaway storage, plus one TRY account.
    func makeStore() -> (FinanceStore, FinanceAccount) {
        let suite = "SaveUpTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent(suite, isDirectory: true)
        let store = FinanceStore(defaults: defaults, backupDirectory: folder)
        let account = FinanceAccount(name: "Test", kind: .savings, currency: "TRY")
        store.addAccount(account)
        return (store, account)
    }

    func dailyPlan(_ account: FinanceAccount, start: Date, automatic: Bool = true) -> RecurringInstruction {
        RecurringInstruction(
            name: "Daily", amount: 10, kind: .expense,
            accountID: account.id, frequency: .daily, startDate: start,
            automatic: automatic)
    }

    func recorded(_ store: FinanceStore, _ id: UUID) -> [Date] {
        store.transactions
            .filter { $0.recurrenceID == id }
            .map { cal.startOfDay(for: $0.date) }
    }

    func plan(_ store: FinanceStore, _ id: UUID) -> RecurringInstruction {
        store.recurringInstructions.first { $0.id == id }!
    }

    // MARK: - Recurring payments

    @Test func pauseAndResumeDoesNotBackfill() {
        let (store, account) = makeStore()
        var ins = dailyPlan(account, start: daysAgo(10))
        ins.isPaused = true
        ins.pausedAt = daysAgo(5)
        store.addRecurringInstruction(ins)
        #expect(recorded(store, ins.id).isEmpty)

        var resumed = plan(store, ins.id)
        resumed.isPaused = false
        store.updateRecurringInstruction(resumed)

        let dates = recorded(store, ins.id)
        #expect(dates.count == 5) // days -10 ... -6, before the pause
        #expect(!dates.contains(daysAgo(3)))
        #expect(plan(store, ins.id).pausedAt == nil)
    }

    @Test func pauseRecordsPauseDateAndResumeKeepsHistory() {
        let (store, account) = makeStore()
        let ins = dailyPlan(account, start: daysAgo(2))
        store.addRecurringInstruction(ins)
        #expect(recorded(store, ins.id).count == 3)

        var paused = plan(store, ins.id)
        paused.isPaused = true
        store.updateRecurringInstruction(paused)
        #expect(plan(store, ins.id).pausedAt != nil)

        var resumed = plan(store, ins.id)
        resumed.isPaused = false
        store.updateRecurringInstruction(resumed)
        #expect(recorded(store, ins.id).count == 3)
    }

    @Test func resumingPlanPausedBeforeUpdateKeepsOlderPendingPayments() {
        let (store, account) = makeStore()
        // Manual plan from an older app version: paused, no pause date.
        var ins = dailyPlan(account, start: daysAgo(6), automatic: false)
        ins.confirmedDates = [daysAgo(6)]
        ins.isPaused = true
        store.addRecurringInstruction(ins)

        var resumed = plan(store, ins.id)
        resumed.isPaused = false
        store.updateRecurringInstruction(resumed)

        let after = plan(store, ins.id)
        // Everything after the last confirmed payment counts as paused time.
        #expect(after.skippedDates.count == 6)
        #expect(recorded(store, ins.id).count == 1)
    }

    @Test func changingStartDateDoesNotDuplicate() {
        let (store, account) = makeStore()
        let ins = dailyPlan(account, start: daysAgo(5))
        store.addRecurringInstruction(ins)
        #expect(recorded(store, ins.id).count == 6)

        var moved = plan(store, ins.id)
        moved.startDate = daysAgo(2)
        store.updateRecurringInstruction(moved)
        let dates = recorded(store, ins.id)
        #expect(dates.count == 3)
        #expect(Set(dates).count == dates.count)

        var weekly = plan(store, ins.id)
        weekly.frequency = .weekly
        weekly.startDate = daysAgo(20)
        store.updateRecurringInstruction(weekly)
        let w = recorded(store, ins.id)
        #expect(Set(w) == Set([daysAgo(20), daysAgo(13), daysAgo(6)]))
        #expect(w.count == 3)
    }

    @Test func restoringArchivedAccountDoesNotBackfill() {
        let (store, account) = makeStore()
        let ins = dailyPlan(account, start: daysAgo(10))
        store.addRecurringInstruction(ins)
        // Pretend the account was archived 4 days ago: drop the newest records.
        for t in store.transactions where t.recurrenceID == ins.id && t.date > daysAgo(4) {
            store.deleteTransaction(t.id)
        }
        store.archiveAccount(account.id)
        store.processRecurringTransactions()
        #expect(recorded(store, ins.id).count == 7)

        var restored = store.account(account.id)!
        restored.isArchived = false
        store.updateAccount(restored)
        store.processRecurringTransactions()

        #expect(recorded(store, ins.id).count == 7)
        #expect(plan(store, ins.id).skippedDates.count == 4)
    }

    // MARK: - Exchange rates

    @Test func freshRatesBeatOldManualRate() {
        let (store, _) = makeStore()
        store.addExchangeRate(FinanceExchangeRate(baseCurrency: "XAA", targetCurrency: "XBB", rate: 30, date: daysAgo(60), source: "Manual"))
        store.addExchangeRate(FinanceExchangeRate(baseCurrency: "XCC", targetCurrency: "XAA", rate: Decimal(string: "1.1")!, date: daysAgo(0), source: "Frankfurter"))
        store.addExchangeRate(FinanceExchangeRate(baseCurrency: "XCC", targetCurrency: "XBB", rate: 44, date: daysAgo(0), source: "Frankfurter"))

        let v = store.convert(1, from: "XAA", to: "XBB")!
        #expect(abs(NSDecimalNumber(decimal: v).doubleValue - 40) < 0.0001)
        #expect(store.convert(1, from: "XAA", to: "XBB", asOf: daysAgo(30)) == 30)

        store.addExchangeRate(FinanceExchangeRate(baseCurrency: "XCC", targetCurrency: "XBB", rate: 50, date: daysAgo(0), source: "Manual"))
        #expect(store.convert(1, from: "XCC", to: "XBB") == 50)
    }

    @Test func manualRateCanBeDeleted() {
        let (store, _) = makeStore()
        store.addExchangeRate(FinanceExchangeRate(baseCurrency: "XDD", targetCurrency: "XEE", rate: 7, date: daysAgo(1)))
        #expect(store.convert(1, from: "XDD", to: "XEE") == 7)
        let stored = store.database.exchangeRates.first { $0.baseCurrency == "XDD" }!
        store.deleteExchangeRate(stored.id)
        #expect(store.convert(1, from: "XDD", to: "XEE") == nil)
    }

    // MARK: - Backups

    @Test func invalidBackupIsRejected() throws {
        let (store, account) = makeStore()
        let before = store.accounts.count
        #expect(throws: FinanceStore.BackupError.self) { try store.restoreBackup(Data("{}".utf8)) }
        #expect(throws: (any Error).self) { try store.restoreBackup(Data("[1,2]".utf8)) }
        #expect(throws: (any Error).self) { try store.restoreBackup(Data("not json".utf8)) }
        #expect(store.accounts.count == before)

        let data = try store.exportBackup()
        try store.restoreBackup(data)
        #expect(store.accounts.contains { $0.id == account.id })
    }

    @Test func backupCarriesCustomMoneySources() throws {
        let suite = "SaveUpTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let store = FinanceStore(defaults: defaults, backupDirectory: folder)

        let sources = Data(#"[{"name":"Grandma"}]"#.utf8)
        defaults.set(sources, forKey: FinanceStore.customSourcesKey)
        let backup = try store.exportBackup()

        defaults.removeObject(forKey: FinanceStore.customSourcesKey)
        try store.restoreBackup(backup)
        #expect(defaults.data(forKey: FinanceStore.customSourcesKey) == sources)
        // The sources are not duplicated into the everyday database.
        #expect(store.database.customSavingsSources == nil)
    }

    // MARK: - Goals and budgets

    @Test func archivedGoalReleasesMoney() {
        let (store, account) = makeStore()
        var opening = store.account(account.id)!
        opening.openingBalance = 1000
        opening.openingDate = daysAgo(30)
        store.updateAccount(opening)

        let goal = SavingsGoal(name: "Trip", currency: "TRY", targetAmount: 500, accountID: account.id)
        store.addGoal(goal)
        #expect(store.contributeToGoal(goalID: goal.id, accountID: account.id, amount: 300))
        #expect(store.availableSavings(for: account.id) == 700)

        var archived = store.goals.first { $0.id == goal.id }!
        archived.isArchived = true
        store.updateGoal(archived)
        #expect(store.availableSavings(for: account.id) == 1000)
    }

    @Test func budgetEstimateUsesBudgetPeriod() {
        let start = cal.date(from: DateComponents(year: 2026, month: 3, day: 2))!   // a Monday
        let week = DateInterval(start: start, end: cal.date(byAdding: .day, value: 7, to: start)!)
        let thursday = cal.date(byAdding: .day, value: 3, to: start)!

        let e = FinanceCalculator.budgetEstimate(limit: 700, spent: 400, referenceDate: thursday, period: week)
        #expect(e.remainingDays == 4)            // Thu, Fri, Sat, Sun
        #expect(e.dailyAllowance == 75)          // 300 left / 4 days
        #expect(abs(e.projectedSpending - 700) < 0.001)  // 400 / 4 days * 7

        let monthly = FinanceCalculator.budgetEstimate(limit: 3100, spent: 0, referenceDate: cal.date(from: DateComponents(year: 2026, month: 3, day: 1))!)
        #expect(monthly.remainingDays == 31)
    }

    // MARK: - Amount input

    @Test func amountParser() {
        let p = SaveUpAmountParser.parse
        #expect(p("1.500,50") == Decimal(string: "1500.5"))
        #expect(p("1,500.50") == Decimal(string: "1500.5"))
        #expect(p("1.500.000") == 1_500_000)
        #expect(p("12,5") == Decimal(string: "12.5"))
        #expect(p("12.50") == Decimal(string: "12.5"))
        #expect(p(" 250 ") == 250)
        #expect(p("") == 0)
        #expect(p("-3,25") == Decimal(string: "-3.25"))
        let dec = Locale.current.decimalSeparator ?? "."
        #expect(p("1.500") == (dec == "." ? Decimal(string: "1.5") : 1500))
        #expect(p("1,500") == (dec == "," ? Decimal(string: "1.5") : 1500))
    }
}

@MainActor
struct ExchangeRateStorageTests {

    func makeStore() -> FinanceStore {
        let suite = "SaveUpTests.\(UUID().uuidString)"
        return FinanceStore(
            defaults: UserDefaults(suiteName: suite)!,
            backupDirectory: FileManager.default.temporaryDirectory.appendingPathComponent(suite))
    }

    @Test func sameDayQuoteReplacesOldOneAndCacheUpdates() {
        let store = makeStore()
        store.addExchangeRate(FinanceExchangeRate(baseCurrency: "XFF", targetCurrency: "XGG", rate: 2))
        #expect(store.convert(10, from: "XFF", to: "XGG") == 20)
        store.addExchangeRate(FinanceExchangeRate(baseCurrency: "XFF", targetCurrency: "XGG", rate: 3))
        #expect(store.database.exchangeRates.filter { $0.baseCurrency == "XFF" }.count == 1)
        #expect(store.convert(10, from: "XFF", to: "XGG") == 30)
        let back = NSDecimalNumber(decimal: store.convert(30, from: "XGG", to: "XFF")!).doubleValue
        #expect(abs(back - 10) < 0.000001)
    }
}

// Serialized: the scheduler tests share the system notification queue.
@MainActor @Suite(.serialized)
struct ReminderTests {

    let cal = Calendar.current

    func makeStore(notifications: Bool = true) -> (FinanceStore, FinanceAccount) {
        let suite = "SaveUpTests.\(UUID().uuidString)"
        let store = FinanceStore(
            defaults: UserDefaults(suiteName: suite)!,
            backupDirectory: FileManager.default.temporaryDirectory.appendingPathComponent(suite))
        var prefs = store.preferences
        prefs.notificationsEnabled = notifications
        store.updatePreferences(prefs)
        let account = FinanceAccount(name: "Bank", kind: .spending, currency: "TRY")
        store.addAccount(account)
        return (store, account)
    }

    func salary(_ account: FinanceAccount, day: Date, daysBefore: Int = 0) -> RecurringInstruction {
        var plan = RecurringInstruction(
            name: "Maaş", amount: 50_000, kind: .income,
            accountID: account.id, frequency: .monthly, startDate: day)
        plan.reminderEnabled = true
        plan.reminderDaysBefore = daysBefore
        return plan
    }

    /// The 1st of next month at noon.
    var firstOfNextMonth: Date {
        let start = cal.dateInterval(of: .month, for: Date())!.end
        return cal.date(byAdding: .hour, value: 12, to: start)!
    }

    @Test func salaryReminderFiresAt9OnPayday() {
        let (store, account) = makeStore()
        store.addRecurringInstruction(salary(account, day: firstOfNextMonth))

        let reminders = store.upcomingReminders()
        #expect(!reminders.isEmpty)
        let first = reminders[0]
        let parts = cal.dateComponents([.day, .hour, .minute], from: first.fireDate)
        #expect(parts.day == 1 && parts.hour == 9 && parts.minute == 0)
        #expect(first.title.contains("Maaş"))
        #expect(first.body.contains("50"))
        // About two months ahead are planned (monthly → 2 or 3 reminders).
        #expect((1...3).contains(reminders.count))
    }

    @Test func reminderDaysBeforeMovesTheDate() {
        let (store, account) = makeStore()
        store.addRecurringInstruction(salary(account, day: firstOfNextMonth, daysBefore: 1))
        let fire = store.upcomingReminders()[0].fireDate
        let expected = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: firstOfNextMonth))!
        #expect(cal.isDate(fire, inSameDayAs: expected))
    }

    @Test func noRemindersWhenOffPausedOrDisabled() {
        let (store, account) = makeStore(notifications: false)
        store.addRecurringInstruction(salary(account, day: firstOfNextMonth))
        #expect(store.upcomingReminders().isEmpty)        // app-wide switch off

        var prefs = store.preferences
        prefs.notificationsEnabled = true
        store.updatePreferences(prefs)
        #expect(!store.upcomingReminders().isEmpty)

        var plan = store.recurringInstructions[0]
        plan.isPaused = true
        store.updateRecurringInstruction(plan)
        #expect(store.upcomingReminders().isEmpty)        // paused plan

        plan = store.recurringInstructions[0]
        plan.isPaused = false
        plan.reminderEnabled = false
        store.updateRecurringInstruction(plan)
        #expect(store.upcomingReminders().isEmpty)        // reminder off
    }

    @Test func pastTimesAndSkippedDaysAreLeftOut() {
        let (store, account) = makeStore()
        // Daily plan that started a week ago: nothing in the past is planned.
        var daily = salary(account, day: cal.date(byAdding: .day, value: -7, to: Date())!)
        daily.frequency = .daily
        let tomorrow = cal.startOfDay(for: cal.date(byAdding: .day, value: 1, to: Date())!)
        daily.skippedDates = [tomorrow]
        store.addRecurringInstruction(daily)

        let reminders = store.upcomingReminders()
        #expect(reminders.allSatisfy { $0.fireDate > Date() })
        #expect(!reminders.contains { cal.isDate($0.fireDate, inSameDayAs: tomorrow) })
        #expect(reminders.count <= 60)                    // iOS limit is 64
        #expect(Set(reminders.map(\.id)).count == reminders.count)
    }

    @Test func hiddenBalancesKeepAmountOffLockScreen() {
        let (store, account) = makeStore()
        var prefs = store.preferences
        prefs.hideBalances = true
        store.updatePreferences(prefs)
        store.addRecurringInstruction(salary(account, day: firstOfNextMonth))
        #expect(!store.upcomingReminders()[0].body.contains("50"))
    }

    @Test func signatureChangesWhenReminderSettingsChange() {
        let (store, account) = makeStore()
        let before = store.reminderSignature
        store.addRecurringInstruction(salary(account, day: firstOfNextMonth))
        #expect(store.reminderSignature != before)
    }

    @Test func schedulerRegistersNotifications() async {
        let (store, account) = makeStore()
        store.addRecurringInstruction(salary(account, day: firstOfNextMonth))
        let planned = store.upcomingReminders()

        await ReminderScheduler.sync(planned)
        let pending = await ReminderScheduler.center.pendingNotificationRequests()
            .filter { $0.identifier.hasPrefix(FinanceStore.reminderIDPrefix) }
        #expect(Set(pending.map(\.identifier)) == Set(planned.map(\.id)))

        await ReminderScheduler.sync([])
        let cleared = await ReminderScheduler.center.pendingNotificationRequests()
            .filter { $0.identifier.hasPrefix(FinanceStore.reminderIDPrefix) }
        #expect(cleared.isEmpty)
    }

    /// Needs notification permission on the simulator (the onboarding UI
    /// test grants it). A reminder due in 3 seconds must be delivered.
    @Test func reminderIsActuallyDelivered() async throws {
        let center = ReminderScheduler.center
        let status = await center.notificationSettings().authorizationStatus
        try #require(status == .authorized, "Allow notifications for SaveUp on the simulator first")

        let id = FinanceStore.reminderIDPrefix + "delivery-test.\(UUID().uuidString)"
        await ReminderScheduler.sync([
            PlannedReminder(id: id, fireDate: Date().addingTimeInterval(3),
                            title: "Bugün Maaş günü", body: "Beklenen tutar: ₺50.000,00")
        ])
        var delivered = false
        for _ in 0..<20 where !delivered {
            try await Task.sleep(for: .seconds(1))
            delivered = await center.deliveredNotifications().contains { $0.request.identifier == id }
        }
        #expect(delivered)
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }
}

@MainActor
struct WeekdayAndThemeTests {

    let cal = Calendar.current

    @Test func snappingMovesForwardToChosenWeekday() {
        // Wednesday 3 March 2027, 12:00
        let wednesday = cal.date(from: DateComponents(year: 2027, month: 3, day: 3, hour: 12))!
        #expect(cal.component(.weekday, from: wednesday) == 4)

        let friday = wednesday.snapped(toWeekday: 6)
        #expect(cal.component(.day, from: friday) == 5)
        #expect(cal.component(.hour, from: friday) == 12)

        let monday = wednesday.snapped(toWeekday: 2)       // next Monday, never back
        #expect(cal.component(.day, from: monday) == 8)

        #expect(wednesday.snapped(toWeekday: 4) == wednesday) // same day stays
    }

    @Test func everyFridayIncomeRecordsAndRemindsOnFridays() {
        let suite = "SaveUpTests.\(UUID().uuidString)"
        let store = FinanceStore(
            defaults: UserDefaults(suiteName: suite)!,
            backupDirectory: FileManager.default.temporaryDirectory.appendingPathComponent(suite))
        var prefs = store.preferences
        prefs.notificationsEnabled = true
        store.updatePreferences(prefs)
        let account = FinanceAccount(name: "Bank", kind: .spending, currency: "TRY")
        store.addAccount(account)

        // Started four weeks ago, moved to a Friday.
        let start = cal.date(byAdding: .day, value: -28, to: Date())!.snapped(toWeekday: 6)
        var plan = RecurringInstruction(
            name: "Özel ders", amount: 1500, kind: .income,
            accountID: account.id, frequency: .weekly, startDate: start, automatic: true)
        plan.reminderEnabled = true
        plan.reminderDaysBefore = 0
        store.addRecurringInstruction(plan)

        let recorded = store.transactions.filter { $0.recurrenceID == plan.id }
        #expect(!recorded.isEmpty)
        #expect(recorded.allSatisfy { cal.component(.weekday, from: $0.date) == 6 })

        let reminders = store.upcomingReminders()
        #expect(!reminders.isEmpty)
        #expect(reminders.allSatisfy {
            cal.component(.weekday, from: $0.fireDate) == 6
                && cal.component(.hour, from: $0.fireDate) == 9
        })
    }

    @Test func themeMapsToColorScheme() {
        #expect(FinanceTheme.system.colorScheme == nil)
        #expect(FinanceTheme.light.colorScheme == .light)
        #expect(FinanceTheme.dark.colorScheme == .dark)
    }
}
