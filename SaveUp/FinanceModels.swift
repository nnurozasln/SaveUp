
import Foundation
import SwiftUI

// MARK: - Transaction Types

enum TransactionKind: String, Codable, CaseIterable {
    case income = "Income"
    case expense = "Expense"
    case transfer = "Transfer"
    case refund = "Refund"
    case adjustment = "Adjustment"
}

// MARK: - Account Types

enum FinanceAccountKind: String, Codable, CaseIterable {
    case savings = "Savings"
    case spending = "Spending"
    case bank = "Bank account"
    case cash = "Cash"
    case creditCard = "Credit card"
    case investment = "Investment"
    case deposit = "Time deposit"
    case debt = "Debt"

    var icon: String {
        switch self {
        case .savings: return "building.columns"
        case .spending: return "wallet.bifold"
        case .bank: return "building.columns.fill"
        case .cash: return "banknote"
        case .creditCard: return "creditcard"
        case .investment: return "chart.line.uptrend.xyaxis"
        case .deposit: return "percent"
        case .debt: return "calendar.badge.clock"
        }
    }

    var isLiability: Bool {
        self == .creditCard || self == .debt
    }
}

// MARK: - Recurrence

enum RecurrenceRule: String, Codable, CaseIterable {
    case once = "One-time"
    case daily = "Daily"
    case weekly = "Weekly"
    case biweekly = "Every two weeks"
    case monthly = "Monthly"
    case quarterly = "Every three months"
    case yearly = "Yearly"
}

// MARK: - Account

struct FinanceAccount: Identifiable, Codable {
    enum CodingKeys: String, CodingKey {
        case id, name, kind, currency, openingBalance, openingDate, institution, notes, color, isArchived, includeInNetWorth, creditLimit, annualInterestRate, withholdingTax, createdAt
    }

    var id = UUID()
    var name: String
    var kind: FinanceAccountKind
    var currency: String = "TRY"
    var openingBalance: Decimal = 0
    var openingDate: Date = Date()
    var institution: String = ""
    var notes: String = ""
    var color: String = "green"
    var isArchived: Bool = false
    var includeInNetWorth: Bool = true
    var creditLimit: Decimal?
    var annualInterestRate: Decimal?
    var withholdingTax: Decimal?
    var createdAt: Date = Date()
}

// MARK: - Category

struct FinanceCategory: Identifiable, Codable {
    enum CodingKeys: String, CodingKey {
        case id, name, icon, kind, color, parentID, isArchived
    }

    var id = UUID()
    var name: String
    var icon: String
    var kind: TransactionKind
    var color: String = "green"
    var parentID: UUID?
    var isArchived: Bool = false
}

// MARK: - Transaction Split

struct FinanceSplit: Identifiable, Codable {
    enum CodingKeys: String, CodingKey {
        case id, categoryID, amount, notes
    }

    var id = UUID()
    var categoryID: UUID
    var amount: Decimal
    var notes: String = ""
}

// MARK: - Transaction

struct FinanceTransaction: Identifiable, Codable {
    enum CodingKeys: String, CodingKey {
        case id, name, amount, kind, currency, accountID, categoryID, destinationAccountID, destinationAmount, exchangeRate, date, notes, tags, splits, receiptFileNames, recurrenceID, relatedTransactionID, createdAt, updatedAt
    }

    var id = UUID()
    var name: String
    var amount: Decimal
    var kind: TransactionKind
    var currency: String = "TRY"

    var accountID: UUID
    var categoryID: UUID?
    var destinationAccountID: UUID?
    var destinationAmount: Decimal?
    // For transfers: received/source ratio. Otherwise: account currency per transaction currency.
    var exchangeRate: Decimal?

    var date: Date = Date()
    var notes: String = ""
    var tags: [String] = []
    var splits: [FinanceSplit] = []
    var receiptFileNames: [String] = []

    var recurrenceID: UUID?
    var relatedTransactionID: UUID?

    var createdAt: Date = Date()
    var updatedAt: Date = Date()
}

// MARK: - Recurring Payments

struct RecurringInstruction: Identifiable, Codable {
    enum CodingKeys: String, CodingKey {
        case id, name, amount, kind, currency, exchangeRate, accountID, categoryID, frequency, startDate, endDate, automatic, isPaused, pausedAt, confirmedDates, skippedDates, reminderEnabled, reminderDaysBefore, isSubscription, notes
    }

    var id = UUID()
    var name: String
    var amount: Decimal
    var kind: TransactionKind
    var currency: String = "TRY"
    // Number of account-currency units represented by one transaction-currency unit.
    // Kept as a fallback for scheduled dates when a historical rate is unavailable.
    var exchangeRate: Decimal?

    var accountID: UUID
    var categoryID: UUID?

    var frequency: RecurrenceRule
    var startDate: Date
    var endDate: Date?

    var automatic: Bool = false
    var isPaused: Bool = false
    // When the current pause started; used to skip paused occurrences on resume.
    var pausedAt: Date?

    var confirmedDates: [Date] = []
    var skippedDates: [Date] = []

    var reminderEnabled: Bool = false
    var reminderDaysBefore: Int = 0

    var isSubscription: Bool = false
    var notes: String = ""
}

// MARK: - Savings Goals

struct SavingsGoal: Identifiable, Codable {
    enum CodingKeys: String, CodingKey {
        case id, name, icon, color, currency, targetAmount, targetDate, accountID, monthlyContribution, expectedAnnualReturn, imageFileName, notes, createdAt, isArchived
    }

    var id = UUID()
    var name: String
    var icon: String = "target"
    var color: String = "green"
    var currency: String = "TRY"

    var targetAmount: Decimal
    var targetDate: Date?

    var accountID: UUID?
    var monthlyContribution: Decimal = 0
    var expectedAnnualReturn: Decimal = 0

    var imageFileName: String?
    var notes: String = ""

    var createdAt: Date = Date()
    var isArchived: Bool = false
}

// MARK: - Goal Contributions

struct GoalContribution: Identifiable, Codable {
    enum CodingKeys: String, CodingKey {
        case id, goalID, accountID, amount, date, notes
    }

    var id = UUID()
    var goalID: UUID
    var accountID: UUID
    var amount: Decimal
    var date: Date = Date()
    var notes: String = ""
}

// MARK: - Budgets

enum BudgetPeriod: String, Codable, CaseIterable {
    case weekly = "Weekly"
    case monthly = "Monthly"
    case yearly = "Yearly"
    case custom = "Custom"
}

struct FinanceBudget: Identifiable, Codable {
    enum CodingKeys: String, CodingKey {
        case id, name, limit, currency, categoryID, accountID, period, startDate, endDate, rolloverEnabled, alertsEnabled, warningPercentage, isArchived
    }

    var id = UUID()
    var name: String
    var limit: Decimal
    var currency: String = "TRY"

    var categoryID: UUID?
    var accountID: UUID?

    var period: BudgetPeriod = .monthly
    var startDate: Date = Date()
    var endDate: Date?

    var rolloverEnabled: Bool = false
    var alertsEnabled: Bool = true
    var warningPercentage: Int = 80
    var isArchived: Bool = false
}

// MARK: - Debt Management

struct FinanceDebt: Identifiable, Codable {
    enum CodingKeys: String, CodingKey {
        case id, name, accountID, currency, originalAmount, annualInterestRate, monthlyPayment, startDate, dueDate, totalInstallments, reminderEnabled, notes
    }

    var id = UUID()
    var name: String
    var accountID: UUID?
    var currency: String = "TRY"

    var originalAmount: Decimal
    var annualInterestRate: Decimal = 0
    var monthlyPayment: Decimal = 0

    var startDate: Date = Date()
    var dueDate: Date?
    var totalInstallments: Int?
    var reminderEnabled: Bool = true
    var notes: String = ""
}

// MARK: - Interest Simulation

enum CompoundingPeriod: String, Codable, CaseIterable {
    case daily = "Daily"
    case monthly = "Monthly"
    case quarterly = "Quarterly"
    case yearly = "Yearly"

    var periodsPerYear: Int {
        switch self {
        case .daily: return 365
        case .monthly: return 12
        case .quarterly: return 4
        case .yearly: return 1
        }
    }
}

struct InterestScenario: Identifiable, Codable {
    enum CodingKeys: String, CodingKey {
        case id, name, currency, initialAmount, monthlyContribution, annualRate, withholdingTax, inflationRate, durationMonths, compounding
    }

    var id = UUID()
    var name: String
    var currency: String = "TRY"

    var initialAmount: Decimal
    var monthlyContribution: Decimal = 0
    var annualRate: Decimal = 0
    var withholdingTax: Decimal = 0
    var inflationRate: Decimal = 0

    var durationMonths: Int = 12
    var compounding: CompoundingPeriod = .monthly
}

// MARK: - Exchange Rates

struct FinanceExchangeRate: Identifiable, Codable {
    enum CodingKeys: String, CodingKey {
        case id, baseCurrency, targetCurrency, rate, date, source
    }

    var id = UUID()
    var baseCurrency: String
    var targetCurrency: String
    var rate: Decimal
    var date: Date = Date()
    var source: String = "Manual"
}

// MARK: - Appearance

enum FinanceTheme: String, Codable, CaseIterable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"
}

extension FinanceTheme {
    /// nil follows the iPhone's own setting.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

extension Date {
    /// This date moved forward (0–6 days) to the given weekday
    /// (1 = Sunday … 7 = Saturday), keeping the time of day.
    func snapped(toWeekday weekday: Int, calendar: Calendar = .current) -> Date {
        let current = calendar.component(.weekday, from: self)
        let offset = (weekday - current + 7) % 7
        return calendar.date(byAdding: .day, value: offset, to: self) ?? self
    }
}

// MARK: - User Preferences

struct FinancePreferences: Codable {
    enum CodingKeys: String, CodingKey {
        case baseCurrency, language, theme, hideBalances, biometricLock, notificationsEnabled, onboardingCompleted, firstWeekday, dashboardSections
    }

    var baseCurrency: String = "TRY"
    var language: String = "en"
    var theme: FinanceTheme = .system

    var hideBalances: Bool = false
    var biometricLock: Bool = false
    var notificationsEnabled: Bool = false

    var onboardingCompleted: Bool = false
    var firstWeekday: Int = 2

    var dashboardSections: [String] = [
        "balance",
        "cashflow",
        "budget",
        "goals",
        "accounts",
        "upcoming"
    ]
}

// MARK: - Complete Financial Database

struct FinanceDatabase: Codable {
    enum CodingKeys: String, CodingKey {
        case schemaVersion, accounts, categories, transactions, recurringInstructions, goals, goalContributions, budgets, debts, interestScenarios, exchangeRates, preferences, customSavingsSources
    }

    var schemaVersion: Int = 2

    var accounts: [FinanceAccount] = []
    var categories: [FinanceCategory] = []
    var transactions: [FinanceTransaction] = []

    var recurringInstructions: [RecurringInstruction] = []
    var goals: [SavingsGoal] = []
    var goalContributions: [GoalContribution] = []
    var budgets: [FinanceBudget] = []
    var debts: [FinanceDebt] = []

    var interestScenarios: [InterestScenario] = []
    var exchangeRates: [FinanceExchangeRate] = []

    var preferences = FinancePreferences()

    // Custom money sources (Plan → Add savings). They live in their own
    // UserDefaults key and are only carried here inside backup files.
    var customSavingsSources: Data?
}

extension TransactionKind: Identifiable {
    var id: String { rawValue }
}

// MARK: - Monthly Financial Summary

struct FinanceMonthlySummary: Identifiable {
    var month: Date
    var income: Decimal
    var expenses: Decimal

    var id: Date { month }

    var netCashFlow: Decimal {
        income - expenses
    }

    var savingsRate: Decimal {
        guard income > 0 else { return 0 }
        return (netCashFlow / income) * 100
    }
}

// MARK: - Tolerant Decoding
// Missing keys fall back to defaults so older saved data and backups
// keep loading when new fields are added to a model.

extension FinanceAccount {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        kind = try c.decode(FinanceAccountKind.self, forKey: .kind)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? "TRY"
        openingBalance = try c.decodeIfPresent(Decimal.self, forKey: .openingBalance) ?? 0
        openingDate = try c.decodeIfPresent(Date.self, forKey: .openingDate) ?? Date()
        institution = try c.decodeIfPresent(String.self, forKey: .institution) ?? ""
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        color = try c.decodeIfPresent(String.self, forKey: .color) ?? "green"
        isArchived = try c.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
        includeInNetWorth = try c.decodeIfPresent(Bool.self, forKey: .includeInNetWorth) ?? true
        creditLimit = try c.decodeIfPresent(Decimal.self, forKey: .creditLimit)
        annualInterestRate = try c.decodeIfPresent(Decimal.self, forKey: .annualInterestRate)
        withholdingTax = try c.decodeIfPresent(Decimal.self, forKey: .withholdingTax)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }
}

extension FinanceCategory {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        icon = try c.decode(String.self, forKey: .icon)
        kind = try c.decode(TransactionKind.self, forKey: .kind)
        color = try c.decodeIfPresent(String.self, forKey: .color) ?? "green"
        parentID = try c.decodeIfPresent(UUID.self, forKey: .parentID)
        isArchived = try c.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
    }
}

extension FinanceSplit {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        categoryID = try c.decode(UUID.self, forKey: .categoryID)
        amount = try c.decode(Decimal.self, forKey: .amount)
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
    }
}

extension FinanceTransaction {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        amount = try c.decode(Decimal.self, forKey: .amount)
        kind = try c.decode(TransactionKind.self, forKey: .kind)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? "TRY"
        accountID = try c.decode(UUID.self, forKey: .accountID)
        categoryID = try c.decodeIfPresent(UUID.self, forKey: .categoryID)
        destinationAccountID = try c.decodeIfPresent(UUID.self, forKey: .destinationAccountID)
        destinationAmount = try c.decodeIfPresent(Decimal.self, forKey: .destinationAmount)
        exchangeRate = try c.decodeIfPresent(Decimal.self, forKey: .exchangeRate)
        date = try c.decodeIfPresent(Date.self, forKey: .date) ?? Date()
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        splits = try c.decodeIfPresent([FinanceSplit].self, forKey: .splits) ?? []
        receiptFileNames = try c.decodeIfPresent([String].self, forKey: .receiptFileNames) ?? []
        recurrenceID = try c.decodeIfPresent(UUID.self, forKey: .recurrenceID)
        relatedTransactionID = try c.decodeIfPresent(UUID.self, forKey: .relatedTransactionID)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }
}

extension RecurringInstruction {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        amount = try c.decode(Decimal.self, forKey: .amount)
        kind = try c.decode(TransactionKind.self, forKey: .kind)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? "TRY"
        exchangeRate = try c.decodeIfPresent(Decimal.self, forKey: .exchangeRate)
        accountID = try c.decode(UUID.self, forKey: .accountID)
        categoryID = try c.decodeIfPresent(UUID.self, forKey: .categoryID)
        frequency = try c.decode(RecurrenceRule.self, forKey: .frequency)
        startDate = try c.decode(Date.self, forKey: .startDate)
        endDate = try c.decodeIfPresent(Date.self, forKey: .endDate)
        automatic = try c.decodeIfPresent(Bool.self, forKey: .automatic) ?? false
        isPaused = try c.decodeIfPresent(Bool.self, forKey: .isPaused) ?? false
        pausedAt = try c.decodeIfPresent(Date.self, forKey: .pausedAt)
        confirmedDates = try c.decodeIfPresent([Date].self, forKey: .confirmedDates) ?? []
        skippedDates = try c.decodeIfPresent([Date].self, forKey: .skippedDates) ?? []
        reminderEnabled = try c.decodeIfPresent(Bool.self, forKey: .reminderEnabled) ?? false
        reminderDaysBefore = try c.decodeIfPresent(Int.self, forKey: .reminderDaysBefore) ?? 0
        isSubscription = try c.decodeIfPresent(Bool.self, forKey: .isSubscription) ?? false
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
    }
}

extension SavingsGoal {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        icon = try c.decodeIfPresent(String.self, forKey: .icon) ?? "target"
        color = try c.decodeIfPresent(String.self, forKey: .color) ?? "green"
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? "TRY"
        targetAmount = try c.decode(Decimal.self, forKey: .targetAmount)
        targetDate = try c.decodeIfPresent(Date.self, forKey: .targetDate)
        accountID = try c.decodeIfPresent(UUID.self, forKey: .accountID)
        monthlyContribution = try c.decodeIfPresent(Decimal.self, forKey: .monthlyContribution) ?? 0
        expectedAnnualReturn = try c.decodeIfPresent(Decimal.self, forKey: .expectedAnnualReturn) ?? 0
        imageFileName = try c.decodeIfPresent(String.self, forKey: .imageFileName)
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        isArchived = try c.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
    }
}

extension GoalContribution {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        goalID = try c.decode(UUID.self, forKey: .goalID)
        accountID = try c.decode(UUID.self, forKey: .accountID)
        amount = try c.decode(Decimal.self, forKey: .amount)
        date = try c.decodeIfPresent(Date.self, forKey: .date) ?? Date()
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
    }
}

extension FinanceBudget {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        limit = try c.decode(Decimal.self, forKey: .limit)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? "TRY"
        categoryID = try c.decodeIfPresent(UUID.self, forKey: .categoryID)
        accountID = try c.decodeIfPresent(UUID.self, forKey: .accountID)
        period = try c.decodeIfPresent(BudgetPeriod.self, forKey: .period) ?? .monthly
        startDate = try c.decodeIfPresent(Date.self, forKey: .startDate) ?? Date()
        endDate = try c.decodeIfPresent(Date.self, forKey: .endDate)
        rolloverEnabled = try c.decodeIfPresent(Bool.self, forKey: .rolloverEnabled) ?? false
        alertsEnabled = try c.decodeIfPresent(Bool.self, forKey: .alertsEnabled) ?? true
        warningPercentage = try c.decodeIfPresent(Int.self, forKey: .warningPercentage) ?? 80
        isArchived = try c.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
    }
}

extension FinanceDebt {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        accountID = try c.decodeIfPresent(UUID.self, forKey: .accountID)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? "TRY"
        originalAmount = try c.decode(Decimal.self, forKey: .originalAmount)
        annualInterestRate = try c.decodeIfPresent(Decimal.self, forKey: .annualInterestRate) ?? 0
        monthlyPayment = try c.decodeIfPresent(Decimal.self, forKey: .monthlyPayment) ?? 0
        startDate = try c.decodeIfPresent(Date.self, forKey: .startDate) ?? Date()
        dueDate = try c.decodeIfPresent(Date.self, forKey: .dueDate)
        totalInstallments = try c.decodeIfPresent(Int.self, forKey: .totalInstallments)
        reminderEnabled = try c.decodeIfPresent(Bool.self, forKey: .reminderEnabled) ?? true
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
    }
}

extension InterestScenario {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? "TRY"
        initialAmount = try c.decode(Decimal.self, forKey: .initialAmount)
        monthlyContribution = try c.decodeIfPresent(Decimal.self, forKey: .monthlyContribution) ?? 0
        annualRate = try c.decodeIfPresent(Decimal.self, forKey: .annualRate) ?? 0
        withholdingTax = try c.decodeIfPresent(Decimal.self, forKey: .withholdingTax) ?? 0
        inflationRate = try c.decodeIfPresent(Decimal.self, forKey: .inflationRate) ?? 0
        durationMonths = try c.decodeIfPresent(Int.self, forKey: .durationMonths) ?? 12
        compounding = try c.decodeIfPresent(CompoundingPeriod.self, forKey: .compounding) ?? .monthly
    }
}

extension FinanceExchangeRate {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        baseCurrency = try c.decode(String.self, forKey: .baseCurrency)
        targetCurrency = try c.decode(String.self, forKey: .targetCurrency)
        rate = try c.decode(Decimal.self, forKey: .rate)
        date = try c.decodeIfPresent(Date.self, forKey: .date) ?? Date()
        source = try c.decodeIfPresent(String.self, forKey: .source) ?? "Manual"
    }
}

extension FinancePreferences {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        baseCurrency = try c.decodeIfPresent(String.self, forKey: .baseCurrency) ?? "TRY"
        language = try c.decodeIfPresent(String.self, forKey: .language) ?? "en"
        theme = try c.decodeIfPresent(FinanceTheme.self, forKey: .theme) ?? .system
        hideBalances = try c.decodeIfPresent(Bool.self, forKey: .hideBalances) ?? false
        biometricLock = try c.decodeIfPresent(Bool.self, forKey: .biometricLock) ?? false
        notificationsEnabled = try c.decodeIfPresent(Bool.self, forKey: .notificationsEnabled) ?? false
        onboardingCompleted = try c.decodeIfPresent(Bool.self, forKey: .onboardingCompleted) ?? false
        firstWeekday = try c.decodeIfPresent(Int.self, forKey: .firstWeekday) ?? 2
        dashboardSections = try c.decodeIfPresent([String].self, forKey: .dashboardSections) ?? [ "balance", "cashflow", "budget", "goals", "accounts", "upcoming" ]
    }
}

extension FinanceDatabase {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 2
        accounts = try c.decodeIfPresent([FinanceAccount].self, forKey: .accounts) ?? []
        categories = try c.decodeIfPresent([FinanceCategory].self, forKey: .categories) ?? []
        transactions = try c.decodeIfPresent([FinanceTransaction].self, forKey: .transactions) ?? []
        recurringInstructions = try c.decodeIfPresent([RecurringInstruction].self, forKey: .recurringInstructions) ?? []
        goals = try c.decodeIfPresent([SavingsGoal].self, forKey: .goals) ?? []
        goalContributions = try c.decodeIfPresent([GoalContribution].self, forKey: .goalContributions) ?? []
        budgets = try c.decodeIfPresent([FinanceBudget].self, forKey: .budgets) ?? []
        debts = try c.decodeIfPresent([FinanceDebt].self, forKey: .debts) ?? []
        interestScenarios = try c.decodeIfPresent([InterestScenario].self, forKey: .interestScenarios) ?? []
        exchangeRates = try c.decodeIfPresent([FinanceExchangeRate].self, forKey: .exchangeRates) ?? []
        preferences = try c.decodeIfPresent(FinancePreferences.self, forKey: .preferences) ?? FinancePreferences()
        customSavingsSources = try c.decodeIfPresent(Data.self, forKey: .customSavingsSources)
    }
}
