
import Foundation
import SwiftUI
import Combine

// MARK: - Legacy Models

enum LegacyMoneyType: String, Codable {
    case income, expense
}

enum LegacyMoneyAccount: String, Codable {
    case savings, spending
}

enum LegacyMoneyFrequency: String, Codable {
    case once, daily, weekly, biweekly
    case monthly, quarterly, yearly
}

struct MoneyCategory: Identifiable, Codable {
    var id = UUID()
    var name: String
    var icon: String
    var type: LegacyMoneyType
}

struct MoneyTransaction: Identifiable, Codable {
    var id = UUID()
    var name: String
    var amount: Double
    var type: LegacyMoneyType
    var account: LegacyMoneyAccount
    var categoryID: UUID?
    var date: Date
    var frequency: LegacyMoneyFrequency
    var endDate: Date? = nil
    var automatic = false
    var confirmedDates: [Date] = []
}

// MARK: - Finance Store

@MainActor
final class FinanceStore: ObservableObject {

    @Published private(set) var database = FinanceDatabase() {
        didSet { clearConversionCache() }
    }
    @Published private(set) var storageError: String?
    @Published private(set) var lastDeletedTransaction: FinanceTransaction?
    @Published private(set) var isRefreshingRates = false
    @Published private(set) var exchangeRateError: String?

    private let storageKey = "saveup_database_v2"
    private let rateRefreshKey = "saveup_last_rate_refresh"
    private let defaults: UserDefaults
    private let backupDirectory: URL?
    private let calendar = Calendar.current
    private var lastRateRefreshAt: Date?

    /// `defaults` and `backupDirectory` can be replaced (for example in
    /// tests) so the store never touches the app's real data.
    init(
        defaults: UserDefaults = .standard,
        backupDirectory: URL? = nil
    ) {
        self.defaults = defaults
        self.backupDirectory = backupDirectory
        load()
        lastRateRefreshAt = defaults.object(forKey: rateRefreshKey) as? Date
    }

    // MARK: - Database Access

    var accounts: [FinanceAccount] {
        database.accounts
    }

    var categories: [FinanceCategory] {
        database.categories
    }

    var transactions: [FinanceTransaction] {
        database.transactions.sorted {
            $0.date > $1.date
        }
    }

    var goals: [SavingsGoal] {
        database.goals
    }

    var budgets: [FinanceBudget] {
        database.budgets
    }

    var debts: [FinanceDebt] {
        database.debts
    }

    var recurringInstructions: [RecurringInstruction] {
        database.recurringInstructions
    }

    var preferences: FinancePreferences {
        database.preferences
    }

    // MARK: - Storage

    func save() {
        do {
            let data = try JSONEncoder().encode(database)
            defaults.set(data, forKey: storageKey)

            if let backupURL = automaticBackupURL() {
                try FileManager.default.createDirectory(
                    at: backupURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true,
                    attributes: nil
                )
                try data.write(to: backupURL, options: .atomic)
            }
            storageError = nil
        } catch {
            storageError = error.localizedDescription
        }
    }

    /// The app's store. UI tests launch with `-UITestFreshData` to start
    /// from empty, separate storage instead of the user's data, and with
    /// `-UITestKeepData` to reopen that same test storage.
    static func forLaunch() -> FinanceStore {
        let arguments = ProcessInfo.processInfo.arguments
        let fresh = arguments.contains("-UITestFreshData")
        guard fresh || arguments.contains("-UITestKeepData")
        else { return FinanceStore() }

        let suite = "SaveUpUITestData"
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent(suite, isDirectory: true)
        if fresh {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: folder)
        }
        return FinanceStore(defaults: defaults, backupDirectory: folder)
    }

    func clearStorageError() {
        storageError = nil
    }

    func load() {

        if let data = defaults.data(forKey: storageKey) {

            do {
                database = try JSONDecoder().decode(
                    FinanceDatabase.self,
                    from: data
                )
                storageError = nil

            } catch {
                // Keep a copy of the unreadable data so a later save()
                // of an empty database can never destroy it.
                defaults.set(data, forKey: storageKey + "_unreadable_copy")
                if !loadAutomaticBackup() {
                    storageError = error.localizedDescription
                }
            }

        } else {
            if !loadAutomaticBackup() {
                migrateLegacyData()
                save()
            }
        }
    }

    private func automaticBackupURL() -> URL? {
        if let backupDirectory {
            return backupDirectory.appendingPathComponent("automatic-backup.json")
        }
        guard let supportDirectory = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first else { return nil }
        return supportDirectory
            .appendingPathComponent("SaveUp", isDirectory: true)
            .appendingPathComponent("automatic-backup.json")
    }

    @discardableResult
    private func loadAutomaticBackup() -> Bool {
        guard let url = automaticBackupURL(),
              let data = try? Data(contentsOf: url),
              let recovered = try? JSONDecoder().decode(
                FinanceDatabase.self,
                from: data
              ) else { return false }
        database = recovered
        storageError = nil
        save()
        return true
    }

    // MARK: - Legacy Migration

    private func migrateLegacyData() {

        let currency = defaults.string(
            forKey: "saveup_currency"
        ) ?? "TRY"

        database.preferences.baseCurrency = currency

        let savings = FinanceAccount(
            name: "Savings",
            kind: .savings,
            currency: currency,
            openingBalance: legacyDecimal(
                defaults.double(
                    forKey: "saveup_opening_savings"
                )
            ),
            openingDate: .distantPast
        )

        let spending = FinanceAccount(
            name: "Spending",
            kind: .spending,
            currency: currency,
            openingBalance: legacyDecimal(
                defaults.double(
                    forKey: "saveup_opening_spending"
                )
            ),
            openingDate: .distantPast
        )

        database.accounts = [savings, spending]

        if let data = defaults.data(
            forKey: "saveup_categories_v1"
        ),
        let oldCategories = try? JSONDecoder().decode(
            [MoneyCategory].self,
            from: data
        ) {

            database.categories = oldCategories.map {

                let kind: TransactionKind =
                    $0.type == LegacyMoneyType.income
                    ? .income : .expense

                return FinanceCategory(
                    id: $0.id,
                    name: $0.name,
                    icon: $0.icon,
                    kind: kind
                )
            }

        } else {
            createDefaultCategories()
        }

        if let data = defaults.data(
            forKey: "saveup_transactions_v1"
        ),
        let oldTransactions = try? JSONDecoder().decode(
            [MoneyTransaction].self,
            from: data
        ) {

            for old in oldTransactions {

                let accountID =
                    old.account == LegacyMoneyAccount.savings
                    ? savings.id : spending.id

                let kind: TransactionKind =
                    old.type == LegacyMoneyType.income
                    ? .income : .expense

                if old.frequency == LegacyMoneyFrequency.once {

                    database.transactions.append(
                        FinanceTransaction(
                            id: old.id,
                            name: old.name,
                            amount: legacyDecimal(old.amount),
                            kind: kind,
                            currency: currency,
                            accountID: accountID,
                            categoryID: old.categoryID,
                            date: old.date
                        )
                    )

                } else {

                    let frequency = RecurrenceRule(
                        rawValue: old.frequency.rawValue
                    ) ?? .monthly

                    database.recurringInstructions.append(
                        RecurringInstruction(
                            id: old.id,
                            name: old.name,
                            amount: legacyDecimal(old.amount),
                            kind: kind,
                            currency: currency,
                            accountID: accountID,
                            categoryID: old.categoryID,
                            frequency: frequency,
                            startDate: old.date,
                            endDate: old.endDate,
                            automatic: old.automatic,
                            confirmedDates: old.confirmedDates
                        )
                    )
                }
            }
        }

        processRecurringTransactions()
    }

    // Decimal(Double) keeps binary noise (0.1 -> 0.10000000000000000555).
    private func legacyDecimal(_ value: Double) -> Decimal {
        Decimal(
            string: String(value),
            locale: Locale(identifier: "en_US_POSIX")
        ) ?? Decimal(value)
    }

    private func createDefaultCategories() {

        database.categories = [
            FinanceCategory(name: "Salary", icon: "briefcase", kind: .income),
            FinanceCategory(name: "Scholarships", icon: "graduationcap", kind: .income),
            FinanceCategory(name: "Freelance", icon: "laptopcomputer", kind: .income),
            FinanceCategory(name: "Interest", icon: "percent", kind: .income),
            FinanceCategory(name: "Other income", icon: "banknote", kind: .income),
            FinanceCategory(name: "Food", icon: "fork.knife", kind: .expense),
            FinanceCategory(name: "Shopping", icon: "bag", kind: .expense),
            FinanceCategory(name: "Transport", icon: "tram", kind: .expense),
            FinanceCategory(name: "Housing", icon: "house", kind: .expense),
            FinanceCategory(name: "Health", icon: "heart", kind: .expense),
            FinanceCategory(name: "Education", icon: "book", kind: .expense),
            FinanceCategory(name: "Entertainment", icon: "film", kind: .expense),
            FinanceCategory(name: "Subscriptions", icon: "repeat", kind: .expense),
            FinanceCategory(name: "Travel", icon: "airplane", kind: .expense)
        ]
    }

    // MARK: - Accounts

    func addAccount(_ account: FinanceAccount) {
        database.accounts.append(account)
        save()
    }

    func updateAccount(_ account: FinanceAccount) {

        guard let index = database.accounts.firstIndex(
            where: { $0.id == account.id }
        ) else { return }

        let wasArchived = database.accounts[index].isArchived
        database.accounts[index] = account

        if wasArchived && !account.isArchived {
            skipMissedOccurrences(forAccount: account.id)
        }

        save()
    }

    /// After an account comes back from the archive, automatic plans on it
    /// would otherwise record every payment that fell due while it was
    /// archived. Those dates are marked as skipped instead.
    private func skipMissedOccurrences(forAccount accountID: UUID) {

        for index in database.recurringInstructions.indices
        where database.recurringInstructions[index].accountID == accountID {

            var instruction = database.recurringInstructions[index]
            guard instruction.automatic else { continue }

            for date in unhandledDatesAfterLastActivity(instruction) {
                instruction.skippedDates.append(date)
            }
            database.recurringInstructions[index] = instruction
        }
    }

    /// Scheduled dates after the latest recorded, confirmed or skipped
    /// occurrence of the plan, i.e. the ones that would be backfilled.
    private func unhandledDatesAfterLastActivity(
        _ instruction: RecurringInstruction
    ) -> [Date] {

        let recorded = database.transactions
            .filter { $0.recurrenceID == instruction.id }
            .map(\.date)
        let lastActivity = (recorded
            + instruction.confirmedDates
            + instruction.skippedDates)
            .max()
            .map { calendar.startOfDay(for: $0) }

        return scheduledDates(for: instruction).filter { date in
            guard let lastActivity else { return true }
            return date > lastActivity
        }
    }

    func archiveAccount(_ id: UUID) {

        guard let index = database.accounts.firstIndex(
            where: { $0.id == id }
        ) else { return }

        database.accounts[index].isArchived = true
        save()
    }

    func account(_ id: UUID) -> FinanceAccount? {
        database.accounts.first { $0.id == id }
    }

    // MARK: - Categories

    func addCategory(_ category: FinanceCategory) {
        database.categories.append(category)
        save()
    }

    func updateCategory(_ category: FinanceCategory) {

        guard let index = database.categories.firstIndex(
            where: { $0.id == category.id }
        ) else { return }

        database.categories[index] = category
        save()
    }

    func archiveCategory(_ id: UUID) {

        guard let index = database.categories.firstIndex(
            where: { $0.id == id }
        ) else { return }

        database.categories[index].isArchived = true
        save()
    }

    func category(_ id: UUID?) -> FinanceCategory? {
        database.categories.first { $0.id == id }
    }

    // MARK: - Transactions

    @discardableResult
    func addTransaction(
        _ transaction: FinanceTransaction
    ) -> Bool {

        guard transaction.amount > 0,
              let source = account(transaction.accountID),
              !source.isArchived
        else { return false }

        var transaction = transaction

        if transaction.kind != .transfer {
            if source.currency == transaction.currency {
                transaction.exchangeRate = 1
            } else if (transaction.exchangeRate ?? 0) <= 0 {
                return false
            }
        } else if source.currency != transaction.currency {
            return false
        }

        if transaction.kind == .transfer {

            guard let destinationID = transaction.destinationAccountID,
                  destinationID != source.id,
                  let destination = account(destinationID),
                  !destination.isArchived
            else { return false }

            if destination.currency != source.currency {

                guard let received = transaction.destinationAmount,
                      received > 0
                else { return false }
            }
        }

        guard !database.transactions.contains(
            where: { $0.id == transaction.id }
        ) else { return false }

        database.transactions.append(transaction)
        save()

        return true
    }

    @discardableResult
    func updateTransaction(
        _ transaction: FinanceTransaction
    ) -> Bool {

        guard let index = database.transactions.firstIndex(
            where: { $0.id == transaction.id }
        ),
        transaction.amount > 0,
        let source = account(transaction.accountID),
        !source.isArchived
        else { return false }

        var transaction = transaction

        if transaction.kind != .transfer {
            if source.currency == transaction.currency {
                transaction.exchangeRate = 1
            } else if (transaction.exchangeRate ?? 0) <= 0 {
                return false
            }
        } else if source.currency != transaction.currency {
            return false
        }

        if transaction.kind == .transfer {

            guard let destinationID = transaction.destinationAccountID,
                  destinationID != source.id,
                  let destination = account(destinationID)
            else { return false }

            if destination.currency != source.currency {

                guard let received = transaction.destinationAmount,
                      received > 0
                else { return false }
            }
        }

        var updated = transaction
        updated.updatedAt = Date()

        database.transactions[index] = updated
        save()

        return true
    }

    func deleteTransaction(_ id: UUID) {

        guard let transaction = database.transactions.first(
            where: { $0.id == id }
        ) else { return }

        lastDeletedTransaction = transaction

        if let recurrenceID = transaction.recurrenceID,
           let index = database.recurringInstructions.firstIndex(
               where: { $0.id == recurrenceID }
           ) {

            database.recurringInstructions[index]
                .skippedDates.append(transaction.date)
        }

        database.transactions.removeAll {
            $0.id == id
        }

        save()
    }

    func undoDelete() {

        guard let transaction = lastDeletedTransaction
        else { return }

        guard !database.transactions.contains(
            where: { $0.id == transaction.id }
        ) else { return }

        if let recurrenceID = transaction.recurrenceID,
           let index = database.recurringInstructions.firstIndex(
               where: { $0.id == recurrenceID }
           ) {

            database.recurringInstructions[index]
                .skippedDates.removeAll {
                    calendar.isDate(
                        $0,
                        inSameDayAs: transaction.date
                    )
                }
        }

        database.transactions.append(transaction)
        lastDeletedTransaction = nil

        save()
    }

    func duplicateTransaction(_ id: UUID) {

        guard var copy = database.transactions.first(
            where: { $0.id == id }
        ) else { return }

        copy.id = UUID()
        copy.date = Date()
        copy.createdAt = Date()
        copy.updatedAt = Date()
        copy.recurrenceID = nil
        copy.relatedTransactionID = nil

        addTransaction(copy)
    }

    // MARK: - Account Balances

    func balance(
        for accountID: UUID,
        asOf date: Date = Date()
    ) -> Decimal {

        guard let account = account(accountID)
        else { return 0 }

        var result = account.openingDate <= date
            ? account.openingBalance : 0

        for transaction in database.transactions
        where transaction.date <= date {

            if transaction.accountID == accountID {

                switch transaction.kind {

                case .income, .refund, .adjustment:
                    result += transaction.amount
                        * (transaction.exchangeRate ?? 1)

                case .expense, .transfer:
                    result -= transaction.amount
                        * (transaction.kind == .transfer
                           ? 1
                           : (transaction.exchangeRate ?? 1))
                }
            }

            if transaction.kind == .transfer,
               transaction.destinationAccountID == accountID {

                result += transaction.destinationAmount
                    ?? transaction.amount
            }
        }

        return result
    }

    // MARK: - Currency Conversion

    // Screens convert the same pairs many times while drawing. Results are
    // cached until the data changes; conversions dated after the newest
    // stored rate all share one entry.
    private var conversionCache: [String: Decimal?] = [:]
    private var newestRateDate: Date??

    private func clearConversionCache() {
        conversionCache.removeAll(keepingCapacity: true)
        newestRateDate = nil
    }

    func convert(
        _ amount: Decimal,
        from: String,
        to: String,
        asOf date: Date = Date()
    ) -> Decimal? {

        if from == to || amount == 0 {
            return amount
        }

        if newestRateDate == nil {
            newestRateDate = .some(database.exchangeRates.map(\.date).max())
        }
        let newest = newestRateDate ?? nil
        let dateKey = newest.map { date >= $0 } == true
            ? "latest"
            : String(date.timeIntervalSinceReferenceDate)
        let key = "\(from)>\(to)@\(dateKey)"

        if let cached = conversionCache[key] {
            return cached.map { amount * $0 }
        }

        let factor = conversionFactor(from: from, to: to, asOf: date)
        conversionCache[key] = factor
        return factor.map { amount * $0 }
    }

    private func conversionFactor(
        from: String,
        to: String,
        asOf date: Date
    ) -> Decimal? {

        let amount: Decimal = 1

        // Keep the most recent effective quote for each pair, preferring a
        // manual correction when it shares the same effective date.
        var latest: [String: FinanceExchangeRate] = [:]
        for rate in database.exchangeRates
        where rate.date <= date && rate.rate > 0 {
            let key = rate.baseCurrency + "|" + rate.targetCurrency
            if let existing = latest[key] {
                let isNewer = rate.date > existing.date
                let isSameDateManual = rate.date == existing.date
                    && rate.source == "Manual"
                    && existing.source != "Manual"
                if isNewer || isSameDateManual {
                    latest[key] = rate
                }
            } else {
                latest[key] = rate
            }
        }

        var graph: [String: [(currency: String, rate: Decimal, day: Date)]] = [:]
        for rate in latest.values {
            let day = calendar.startOfDay(for: rate.date)
            graph[rate.baseCurrency, default: []].append(
                (rate.targetCurrency, rate.rate, day)
            )
            graph[rate.targetCurrency, default: []].append(
                (rate.baseCurrency, 1 / rate.rate, day)
            )
        }

        // Choose the path whose oldest quote is the most recent, so an old
        // direct (e.g. manual) quote never beats fresher quotes through
        // another currency. Among equally fresh paths, fewer steps win.
        struct PathState {
            var oldestDay: Date
            var steps: Int
            var rate: Decimal
        }

        var best: [String: PathState] = [
            from: PathState(oldestDay: .distantFuture, steps: 0, rate: 1)
        ]

        var changed = true
        var iterations = 0
        while changed && iterations <= graph.count {
            changed = false
            iterations += 1
            for (currency, state) in best {
                for edge in graph[currency] ?? [] where edge.currency != from {
                    let candidate = PathState(
                        oldestDay: min(state.oldestDay, edge.day),
                        steps: state.steps + 1,
                        rate: state.rate * edge.rate
                    )
                    if let existing = best[edge.currency] {
                        let fresher = candidate.oldestDay > existing.oldestDay
                        let shorter = candidate.oldestDay == existing.oldestDay
                            && candidate.steps < existing.steps
                        guard fresher || shorter else { continue }
                    }
                    best[edge.currency] = candidate
                    changed = true
                }
            }
        }

        if let result = best[to] {
            return amount * result.rate
        }

        return nil
    }

    func addExchangeRate(_ rate: FinanceExchangeRate) {

        guard rate.rate > 0 else { return }

        storeExchangeRates([rate])
    }

    private func storeExchangeRates(_ rates: [FinanceExchangeRate]) {
        // A new quote replaces the one for the same pair, source and day.
        // One pass over the stored rates keeps refreshes fast as the
        // history grows.
        func key(_ rate: FinanceExchangeRate) -> String {
            let day = calendar.startOfDay(for: rate.date).timeIntervalSinceReferenceDate
            return "\(rate.baseCurrency)>\(rate.targetCurrency)|\(rate.source)|\(day)"
        }

        // Last quote wins when the same key arrives twice.
        var byKey: [String: FinanceExchangeRate] = [:]
        var order: [String] = []
        for rate in rates where rate.rate > 0 {
            let k = key(rate)
            if byKey[k] == nil { order.append(k) }
            byKey[k] = rate
        }
        guard !order.isEmpty else { return }
        let incoming = order.compactMap { byKey[$0] }
        let replaced = Set(order)

        var updated = database.exchangeRates.filter {
            !replaced.contains(key($0))
        }
        updated.append(contentsOf: incoming)
        database.exchangeRates = updated
        save()
    }

    func deleteExchangeRate(_ id: UUID) {
        database.exchangeRates.removeAll { $0.id == id }
        save()
    }

    /// Refreshes reference rates. Automatic refreshes run at most every
    /// 8 hours; `force` (the manual refresh button) skips that limit.
    func refreshExchangeRates(force: Bool = false) async {
        guard !isRefreshingRates else { return }
        let hasAutomaticRates = database.exchangeRates.contains {
            $0.source == "Frankfurter"
        }
        if !force,
           hasAutomaticRates,
           let lastRateRefreshAt,
           Date().timeIntervalSince(lastRateRefreshAt) < 8 * 60 * 60 {
            return
        }
        isRefreshingRates = true
        defer { isRefreshingRates = false }

        do {
            let table = try await CurrencyRateService.fetchRates(base: "EUR")
            let rates = table.values.map { currency, value in
                FinanceExchangeRate(
                    baseCurrency: table.base,
                    targetCurrency: currency,
                    rate: value.rate,
                    date: value.date,
                    source: "Frankfurter"
                )
            }
            storeExchangeRates(rates)
            lastRateRefreshAt = Date()
            defaults.set(Date(), forKey: rateRefreshKey)
            exchangeRateError = nil
        } catch {
            exchangeRateError = error.localizedDescription
        }
    }

    func exchangeRate(
        from: String,
        to: String,
        asOf date: Date
    ) async -> Decimal? {
        guard from != to else { return 1 }
        if let cached = convert(1, from: from, to: to, asOf: date) {
            return cached
        }

        do {
            // A single EUR-based historical table lets reports convert any
            // supported transaction currency into any selected display currency.
            let table = try await CurrencyRateService.fetchRates(
                base: "EUR",
                on: date
            )
            let rates = table.values.map { currency, value in
                FinanceExchangeRate(
                    baseCurrency: table.base,
                    targetCurrency: currency,
                    rate: value.rate,
                    date: value.date,
                    source: "Frankfurter"
                )
            }
            storeExchangeRates(rates)
            return convert(1, from: from, to: to, asOf: date)
        } catch {
            exchangeRateError = error.localizedDescription
            return nil
        }
    }

    // MARK: - Net Worth

    func netWorth(
        asOf date: Date = Date()
    ) -> Decimal? {

        var total: Decimal = 0

        for account in database.accounts
        where account.includeInNetWorth {

            guard let converted = convert(
                balance(for: account.id, asOf: date),
                from: account.currency,
                to: preferences.baseCurrency,
                asOf: date
            ) else { return nil }

            total += converted
        }

        return total
    }

    // MARK: - Transfers

    @discardableResult
    func transfer(
        from sourceID: UUID,
        to destinationID: UUID,
        amount: Decimal,
        receivedAmount: Decimal? = nil,
        date: Date = Date()
    ) -> Bool {

        guard let source = account(sourceID),
              let destination = account(destinationID),
              sourceID != destinationID,
              amount > 0
        else { return false }

        let received: Decimal

        if source.currency == destination.currency {

            received = amount

        } else {

            guard let receivedAmount,
                  receivedAmount > 0
            else { return false }

            received = receivedAmount
        }

        return addTransaction(
            FinanceTransaction(
                name: "Transfer",
                amount: amount,
                kind: .transfer,
                currency: source.currency,
                accountID: sourceID,
                destinationAccountID: destinationID,
                destinationAmount: received,
                exchangeRate: received / amount,
                date: date
            )
        )
    }

    // MARK: - Filtering

    func filteredTransactions(
        search: String = "",
        kind: TransactionKind? = nil,
        accountID: UUID? = nil,
        categoryID: UUID? = nil,
        startDate: Date? = nil,
        endDate: Date? = nil
    ) -> [FinanceTransaction] {

        transactions.filter { transaction in

            let matchesSearch =
                search.isEmpty
                || transaction.name.localizedCaseInsensitiveContains(search)
                || transaction.notes.localizedCaseInsensitiveContains(search)
                || transaction.tags.contains {
                    $0.localizedCaseInsensitiveContains(search)
                }

            let matchesKind =
                kind == nil || transaction.kind == kind

            let matchesAccount =
                accountID == nil
                || transaction.accountID == accountID
                || transaction.destinationAccountID == accountID

            let matchesCategory =
                categoryID == nil
                || transaction.categoryID == categoryID

            let matchesStart = startDate.map {
                transaction.date >= calendar.startOfDay(for: $0)
            } ?? true

            let matchesEnd = endDate.map {
                calendar.startOfDay(for: transaction.date)
                    <= calendar.startOfDay(for: $0)
            } ?? true

            return matchesSearch
                && matchesKind
                && matchesAccount
                && matchesCategory
                && matchesStart
                && matchesEnd
        }
    }

    // MARK: - Monthly Reports

    func monthlySummary(
        for month: Date
    ) -> FinanceMonthlySummary? {

        var income: Decimal = 0
        var expenses: Decimal = 0

        let items = database.transactions.filter {

            calendar.isDate(
                $0.date,
                equalTo: month,
                toGranularity: .month
            )
            && $0.date <= Date()
        }

        for transaction in items {

            guard transaction.kind == .income
                || transaction.kind == .expense
                || transaction.kind == .refund
            else { continue }

            guard let amount = convert(
                transaction.amount,
                from: transaction.currency,
                to: preferences.baseCurrency,
                asOf: transaction.date
            ) else { return nil }

            switch transaction.kind {

            case .income:
                income += amount

            case .expense:
                expenses += amount

            case .refund:
                expenses -= amount

            default:
                break
            }
        }

        return FinanceMonthlySummary(
            month: month,
            income: income,
            expenses: expenses
        )
    }

    // MARK: - Savings Goals

    func addGoal(_ goal: SavingsGoal) {

        guard goal.targetAmount > 0 else { return }

        database.goals.append(goal)
        save()
    }

    func updateGoal(_ goal: SavingsGoal) {

        guard goal.targetAmount > 0,
              let index = database.goals.firstIndex(
                  where: { $0.id == goal.id }
              )
        else { return }

        database.goals[index] = goal
        save()
    }

    func goalBalance(_ goalID: UUID) -> Decimal {

        database.goalContributions
            .filter { $0.goalID == goalID }
            .reduce(Decimal.zero) {
                $0 + $1.amount
            }
    }

    func goalHistory(_ goalID: UUID) -> [GoalContribution] {

        database.goalContributions
            .filter { $0.goalID == goalID }
            .sorted { $0.date > $1.date }
    }

    func allocatedBalance(for accountID: UUID) -> Decimal {

        // Money set aside for archived goals is released back to the account.
        let archivedGoals = Set(
            database.goals.filter(\.isArchived).map(\.id)
        )

        return database.goalContributions
            .filter {
                $0.accountID == accountID
                    && !archivedGoals.contains($0.goalID)
            }
            .reduce(Decimal.zero) {
                $0 + $1.amount
            }
    }

    func availableSavings(for accountID: UUID) -> Decimal {

        max(
            Decimal.zero,
            balance(for: accountID)
                - allocatedBalance(for: accountID)
        )
    }

    func goalAccountBalance(
        goalID: UUID,
        accountID: UUID
    ) -> Decimal {

        database.goalContributions
            .filter {
                $0.goalID == goalID
                && $0.accountID == accountID
            }
            .reduce(Decimal.zero) {
                $0 + $1.amount
            }
    }

    // Allocate existing money or record new money.

    @discardableResult
    func contributeToGoal(
        goalID: UUID,
        accountID: UUID,
        amount: Decimal,
        newMoney: Bool = false,
        date: Date = Date(),
        notes: String = ""
    ) -> Bool {

        guard amount > 0,
              date <= Date(),
              let goal = database.goals.first(
                  where: { $0.id == goalID }
              ),
              !goal.isArchived,
              let account = account(accountID),
              account.currency == goal.currency,
              !account.kind.isLiability,
              !account.isArchived
        else { return false }

        if newMoney {

            // New money increases the account balance.
            // Adjustment avoids treating old savings as salary.

            let transaction = FinanceTransaction(
                name: "Savings deposit: \(goal.name)",
                amount: amount,
                kind: .adjustment,
                currency: account.currency,
                accountID: accountID,
                date: date,
                notes: notes
            )

            database.transactions.append(transaction)

        } else {

            guard availableSavings(for: accountID) >= amount
            else { return false }
        }

        database.goalContributions.append(
            GoalContribution(
                goalID: goalID,
                accountID: accountID,
                amount: amount,
                date: date,
                notes: notes
            )
        )

        save()
        return true
    }

    // Release allocated savings without spending money.

    @discardableResult
    func withdrawFromGoal(
        goalID: UUID,
        accountID: UUID,
        amount: Decimal,
        notes: String = ""
    ) -> Bool {

        guard amount > 0,
              database.goals.contains(
                  where: { $0.id == goalID }
              ),
              account(accountID) != nil,
              goalAccountBalance(
                  goalID: goalID,
                  accountID: accountID
              ) >= amount
        else { return false }

        database.goalContributions.append(
            GoalContribution(
                goalID: goalID,
                accountID: accountID,
                amount: -amount,
                date: Date(),
                notes: notes
            )
        )

        save()
        return true
    }

    func goalProgress(_ goal: SavingsGoal) -> Double {

        guard goal.targetAmount > 0 else { return 0 }

        let progress = goalBalance(goal.id)
            / goal.targetAmount

        return min(
            1,
            max(
                0,
                NSDecimalNumber(decimal: progress)
                    .doubleValue
            )
        )
    }

    // MARK: - Debt Payoff

    func addDebt(_ debt: FinanceDebt) {
        guard debt.originalAmount > 0,
              debt.monthlyPayment >= 0,
              let accountID = debt.accountID,
              let account = account(accountID),
              account.kind.isLiability,
              account.currency == debt.currency,
              !database.debts.contains(where: { $0.accountID == accountID })
        else { return }

        database.debts.append(debt)
        save()
    }

    func updateDebt(_ debt: FinanceDebt) {
        guard debt.originalAmount > 0,
              debt.monthlyPayment >= 0,
              let index = database.debts.firstIndex(where: { $0.id == debt.id })
        else { return }

        database.debts[index] = debt
        save()
    }

    func deleteDebt(_ id: UUID) {
        database.debts.removeAll { $0.id == id }
        save()
    }

    func debtRemainingAmount(_ debt: FinanceDebt) -> Decimal {
        guard let accountID = debt.accountID else {
            return debt.originalAmount
        }
        return max(Decimal.zero, -balance(for: accountID))
    }

    func debtPayments(_ debt: FinanceDebt, during month: Date = Date()) -> Decimal {
        guard let accountID = debt.accountID,
              let interval = Calendar.current.dateInterval(of: .month, for: month)
        else { return 0 }

        return database.transactions
            .filter {
                $0.kind == .transfer
                && $0.destinationAccountID == accountID
                && $0.date >= interval.start
                && $0.date < interval.end
            }
            .reduce(Decimal.zero) {
                $0 + ($1.destinationAmount ?? $1.amount)
            }
    }

    func debtProgress(_ debt: FinanceDebt) -> Double {
        guard debt.originalAmount > 0 else { return 0 }
        let paidDown = debt.originalAmount - debtRemainingAmount(debt)
        let progress = paidDown / debt.originalAmount
        return min(1, max(0, NSDecimalNumber(decimal: progress).doubleValue))
    }

    // MARK: - Budgets

    func addBudget(_ budget: FinanceBudget) {

        guard budget.limit > 0 else { return }

        database.budgets.append(budget)
        save()
    }

    func updateBudget(_ budget: FinanceBudget) {

        guard budget.limit > 0,
              let index = database.budgets.firstIndex(
                  where: { $0.id == budget.id }
              )
        else { return }

        database.budgets[index] = budget
        save()
    }

    func deleteBudget(_ id: UUID) {

        database.budgets.removeAll {
            $0.id == id
        }

        save()
    }

    /// The period a budget covers around `referenceDate`.
    func budgetInterval(
        _ budget: FinanceBudget,
        referenceDate: Date = Date()
    ) -> DateInterval? {

        let interval: DateInterval?

        switch budget.period {

        case .weekly:
            interval = calendar.dateInterval(
                of: .weekOfYear,
                for: referenceDate
            )

        case .monthly:
            interval = calendar.dateInterval(
                of: .month,
                for: referenceDate
            )

        case .yearly:
            interval = calendar.dateInterval(
                of: .year,
                for: referenceDate
            )

        case .custom:

            if let end = budget.endDate,
               let nextDay = calendar.date(
                   byAdding: .day,
                   value: 1,
                   to: calendar.startOfDay(for: end)
               ),
               nextDay > budget.startDate {

                interval = DateInterval(
                    start: budget.startDate,
                    end: nextDay
                )

            } else {
                interval = nil
            }
        }

        return interval
    }

    func budgetSpent(
        _ budget: FinanceBudget,
        referenceDate: Date = Date()
    ) -> Decimal? {

        guard let interval = budgetInterval(
            budget,
            referenceDate: referenceDate
        ) else { return nil }

        var total: Decimal = 0

        for transaction in database.transactions {

            guard transaction.date >= interval.start,
                  transaction.date < interval.end,
                  transaction.date <= referenceDate,
                  transaction.date >= calendar.startOfDay(
                      for: budget.startDate
                  ),
                  transaction.kind == .expense
                    || transaction.kind == .refund
            else { continue }

            if let accountID = budget.accountID,
               transaction.accountID != accountID {
                continue
            }

            if let categoryID = budget.categoryID,
               transaction.categoryID != categoryID {
                continue
            }

            guard let converted = convert(
                transaction.amount,
                from: transaction.currency,
                to: budget.currency,
                asOf: transaction.date
            ) else { return nil }

            total += transaction.kind == .refund
                ? -converted : converted
        }

        return total
    }

    // MARK: - Recurring Transactions

    func addRecurringInstruction(
        _ instruction: RecurringInstruction
    ) {

        guard instruction.amount > 0,
              let account = account(instruction.accountID),
              !account.isArchived,
              account.currency == instruction.currency
                || (instruction.exchangeRate ?? 0) > 0
        else { return }

        database.recurringInstructions.append(instruction)
        processRecurringTransactions()
        save()
    }

    func updateRecurringInstruction(_ instruction: RecurringInstruction) {
        guard instruction.amount > 0,
              let index = database.recurringInstructions.firstIndex(
                where: { $0.id == instruction.id }
              ) else { return }

        let previous = database.recurringInstructions[index]
        var updated = instruction

        // Pausing remembers when the pause started.
        if !previous.isPaused && updated.isPaused {
            updated.pausedAt = Date()
        }

        // Resuming: occurrences that fell due while paused are skipped
        // instead of being recorded all at once.
        if previous.isPaused && !updated.isPaused {
            // Plans paused before `pausedAt` existed have no pause date:
            // treat everything after their last activity as paused time.
            let pauseStart = updated.pausedAt.map {
                calendar.startOfDay(for: $0)
            }
            let pausedDates = pauseStart == nil
                ? unhandledDatesAfterLastActivity(updated)
                : scheduledDates(for: updated).filter { $0 >= pauseStart! }
            for date in pausedDates {
                let handled =
                    updated.skippedDates.contains {
                        calendar.isDate($0, inSameDayAs: date)
                    }
                    || database.transactions.contains {
                        $0.recurrenceID == updated.id
                        && calendar.isDate($0.date, inSameDayAs: date)
                    }
                if !handled {
                    updated.skippedDates.append(date)
                }
            }
            updated.pausedAt = nil
        }

        // Schedule changed: remove generated transactions that are no
        // longer on the new schedule, so they are not duplicated.
        let scheduleChanged =
            !calendar.isDate(previous.startDate, inSameDayAs: updated.startDate)
            || previous.frequency != updated.frequency
            || previous.endDate != updated.endDate

        if scheduleChanged {
            let newDates = scheduledDates(for: updated)
            func onSchedule(_ date: Date) -> Bool {
                newDates.contains { calendar.isDate($0, inSameDayAs: date) }
            }
            database.transactions.removeAll {
                $0.recurrenceID == updated.id && !onSchedule($0.date)
            }
            updated.confirmedDates.removeAll { !onSchedule($0) }
            updated.skippedDates.removeAll { !onSchedule($0) }
        }

        database.recurringInstructions[index] = updated
        processRecurringTransactions()
        save()
    }

    func skipRecurringOccurrence(instructionID: UUID, date: Date) {
        guard let index = database.recurringInstructions.firstIndex(
            where: { $0.id == instructionID }
        ) else { return }
        let normalized = calendar.startOfDay(for: date)
        if !database.recurringInstructions[index].skippedDates.contains(
            where: { calendar.isDate($0, inSameDayAs: normalized) }
        ) {
            database.recurringInstructions[index].skippedDates.append(normalized)
        }
        database.recurringInstructions[index].confirmedDates.removeAll {
            calendar.isDate($0, inSameDayAs: normalized)
        }
        database.transactions.removeAll {
            $0.recurrenceID == instructionID
            && calendar.isDate($0.date, inSameDayAs: normalized)
        }
        save()
    }

    func deleteRecurringInstruction(_ id: UUID) {
        database.recurringInstructions.removeAll { $0.id == id }
        save()
    }

    func scheduledDates(
        for instruction: RecurringInstruction,
        until date: Date = Date()
    ) -> [Date] {

        let start = calendar.startOfDay(
            for: instruction.startDate
        )

        let end = min(
            calendar.startOfDay(for: date),
            instruction.endDate.map {
                calendar.startOfDay(for: $0)
            } ?? date
        )

        guard start <= end else { return [] }

        var dates: [Date] = []
        var index = 0

        while true {

            let next: Date?

            switch instruction.frequency {

            case .once:
                next = index == 0 ? start : nil

            case .daily:
                next = calendar.date(
                    byAdding: .day,
                    value: index,
                    to: start
                )

            case .weekly:
                next = calendar.date(
                    byAdding: .day,
                    value: index * 7,
                    to: start
                )

            case .biweekly:
                next = calendar.date(
                    byAdding: .day,
                    value: index * 14,
                    to: start
                )

            case .monthly:
                next = calendar.date(
                    byAdding: .month,
                    value: index,
                    to: start
                )

            case .quarterly:
                next = calendar.date(
                    byAdding: .month,
                    value: index * 3,
                    to: start
                )

            case .yearly:
                next = calendar.date(
                    byAdding: .year,
                    value: index,
                    to: start
                )
            }

            guard let next, next <= end
            else { break }

            dates.append(next)
            index += 1
        }

        return dates
    }

    func processRecurringTransactions() {

        var changed = false

        for instruction in database.recurringInstructions
        where !instruction.isPaused {

            guard let sourceAccount = account(instruction.accountID),
                  !sourceAccount.isArchived
            else { continue }

            for date in scheduledDates(for: instruction) {

                let skipped = instruction.skippedDates.contains {
                    calendar.isDate($0, inSameDayAs: date)
                }

                if skipped { continue }

                let confirmed =
                    instruction.confirmedDates.contains {
                        calendar.isDate($0, inSameDayAs: date)
                    }

                guard instruction.automatic || confirmed
                else { continue }

                let alreadyExists =
                    database.transactions.contains {
                        $0.recurrenceID == instruction.id
                        && calendar.isDate(
                            $0.date,
                            inSameDayAs: date
                        )
                    }

                if alreadyExists { continue }

                let accountRate: Decimal
                if sourceAccount.currency == instruction.currency {
                    accountRate = 1
                } else if let historicalRate = convert(
                    1,
                    from: instruction.currency,
                    to: sourceAccount.currency,
                    asOf: date
                ) {
                    accountRate = historicalRate
                } else if let savedRate = instruction.exchangeRate,
                          savedRate > 0 {
                    accountRate = savedRate
                } else {
                    continue
                }

                database.transactions.append(
                    FinanceTransaction(
                        name: instruction.name,
                        amount: instruction.amount,
                        kind: instruction.kind,
                        currency: instruction.currency,
                        accountID: instruction.accountID,
                        categoryID: instruction.categoryID,
                        exchangeRate: accountRate,
                        date: date,
                        notes: instruction.notes,
                        recurrenceID: instruction.id
                    )
                )

                changed = true
            }
        }

        if changed {
            save()
        }
    }

    func confirmRecurringPayment(
        instructionID: UUID,
        date: Date
    ) {

        guard let index =
            database.recurringInstructions.firstIndex(
                where: { $0.id == instructionID }
            )
        else { return }

        let instruction =
            database.recurringInstructions[index]

        guard scheduledDates(for: instruction).contains(
            where: {
                calendar.isDate($0, inSameDayAs: date)
            }
        ) else { return }

        if !instruction.confirmedDates.contains(
            where: {
                calendar.isDate($0, inSameDayAs: date)
            }
        ) {

            database.recurringInstructions[index]
                .confirmedDates.append(date)
        }

        processRecurringTransactions()
        save()
    }

    func ensureRateTable(for currency: String, date: Date) async {
        _ = await exchangeRate(
            from: currency,
            to: preferences.baseCurrency,
            asOf: date
        )
    }

    // MARK: - Preferences

    func updatePreferences(
        _ preferences: FinancePreferences
    ) {

        database.preferences = preferences
        save()
    }

    // MARK: - Formatting

    func money(
        _ amount: Decimal,
        currency: String? = nil
    ) -> String {

        if preferences.hideBalances {
            return "••••••"
        }

        return amount.formatted(
            .currency(
                code: currency
                    ?? preferences.baseCurrency
            )
        )
    }

    // MARK: - Backup

    static let customSourcesKey = "saveup_custom_sources_v1"

    func exportBackup() throws -> Data {

        var snapshot = database
        if let sources = defaults.data(forKey: Self.customSourcesKey),
           !sources.isEmpty {
            snapshot.customSavingsSources = sources
        }
        return try JSONEncoder().encode(snapshot)
    }

    enum BackupError: LocalizedError {
        case notSaveUpBackup

        var errorDescription: String? {
            "This file is not a SaveUp backup. Your current data was not changed."
        }
    }

    func restoreBackup(_ data: Data) throws {

        // Decoding is tolerant of missing keys, so any JSON object (even "{}")
        // would decode to an empty database. Require the keys a real
        // SaveUp backup always contains before replacing anything.
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let dictionary = object as? [String: Any],
              dictionary["schemaVersion"] != nil,
              dictionary["accounts"] is [Any],
              dictionary["transactions"] is [Any]
        else {
            throw BackupError.notSaveUpBackup
        }

        var restored = try JSONDecoder().decode(
            FinanceDatabase.self,
            from: data
        )

        if let sources = restored.customSavingsSources {
            defaults.set(sources, forKey: Self.customSourcesKey)
        }
        restored.customSavingsSources = nil

        database = restored
        lastDeletedTransaction = nil
        processRecurringTransactions()
        save()
    }
}

