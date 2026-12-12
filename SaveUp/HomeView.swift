

import SwiftUI

struct HomeView: View {

    @EnvironmentObject private var store: FinanceStore
    @EnvironmentObject private var tour: TourController

    @State private var selectedMonth = Date()
    @State private var selectedAction: TransactionKind?
    @State private var editingUpcomingInstruction: RecurringInstruction?
    @State private var showingMonthlyIncome = false

    private let calendar = Calendar.current

    private var summary: FinanceMonthlySummary? {
        store.monthlySummary(for: selectedMonth)
    }

    private var previousSummary: FinanceMonthlySummary? {

        guard let previousMonth = calendar.date(
            byAdding: .month,
            value: -1,
            to: selectedMonth
        ) else { return nil }

        return store.monthlySummary(for: previousMonth)
    }

    private var activeAccounts: [FinanceAccount] {
        store.accounts.filter { !$0.isArchived }
    }

    private var activeGoals: [SavingsGoal] {
        store.goals.filter { !$0.isArchived }
    }

    private var activeBudgets: [FinanceBudget] {
        store.budgets.filter { !$0.isArchived }
    }

    private var recentTransactions: [FinanceTransaction] {
        Array(
            store.transactions
                .filter { $0.date <= Date() }
                .prefix(5)
        )
    }

    // MARK: - Main Screen

    var body: some View {

        ScrollViewReader { scrollProxy in
        ScrollView {

            VStack(alignment: .leading, spacing: 24) {

                header

                balanceSection
                    .tourAnchor("home.netWorth")

                quickActions

                monthSelector
                    .tourAnchor("home.month")

                monthlyOverview

                upcomingSection

                recentActivity
            }
            .padding(20)
        }
        .tourScrolls(scrollProxy, tour: tour, tab: 0)
        }
        .background(SaveUpStyle.pageBackground)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            store.processRecurringTransactions()
        }
        // Presenting by item guarantees the form gets the tapped kind
        // (an `if let` inside `isPresented` could show an empty sheet).
        .sheet(item: $selectedAction) { kind in

            HomeQuickEntryForm(
                kind: kind
            )
            .environmentObject(store)
        }
        .sheet(item: $editingUpcomingInstruction) { instruction in
            RecurringInstructionEditor(instruction: instruction)
                .environmentObject(store)
        }
        .sheet(isPresented: $showingMonthlyIncome) {
            HomeMonthlyIncomeView(initialMonth: selectedMonth)
                .environmentObject(store)
        }
    }

    // MARK: - Header

    private var header: some View {

        HStack(alignment: .center) {

            VStack(alignment: .leading, spacing: 5) {

                Text("saveup.")
                    .font(
                        .system(
                            size: 34,
                            weight: .heavy
                        )
                    )
                    .tracking(-2)

                Text("Make your money work for you.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            FinanceCurrencyPicker()

            Button {

                var preferences = store.preferences

                preferences.hideBalances.toggle()

                store.updatePreferences(preferences)

            } label: {

                Image(
                    systemName:
                        store.preferences.hideBalances
                        ? "eye.slash"
                        : "eye"
                )
                .font(.title3)
                .frame(width: 44, height: 44)
                .background(
                    SaveUpStyle.cardBackground
                )
                .clipShape(Circle())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Net Worth

    private var balanceSection: some View {

        FinanceBalanceCard(
            title: "Total net worth",
            amount: store.netWorth().map {
                store.money($0)
            } ?? "Exchange rate required",
            subtitle: Date().formatted(
                .dateTime.day().month(.wide).year()
            ),
            hidden: store.preferences.hideBalances
        )
    }

    // MARK: - Quick Actions

    private var quickActions: some View {

        HStack(spacing: 8) {

            FinanceQuickAction(
                title: "Income",
                icon: "arrow.down.left",
                color: SaveUpStyle.income
            ) {
                openEntry(.income)
            }
            .tourAnchor("home.income")

            FinanceQuickAction(
                title: "Expense",
                icon: "arrow.up.right",
                color: SaveUpStyle.expense
            ) {
                openEntry(.expense)
            }
            .tourAnchor("home.expense")

            Menu {
                Button {
                    openEntry(.transfer)
                } label: {
                    Label("Transfer", systemImage: "arrow.left.arrow.right")
                }

                Button {
                    openEntry(.refund)
                } label: {
                    Label("Refund", systemImage: "arrow.uturn.backward")
                }
            } label: {
                VStack(spacing: 10) {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 22))
                        .frame(width: 50, height: 50)
                        .foregroundStyle(SaveUpStyle.accent)
                        .background(SaveUpStyle.accent.opacity(0.10))
                        .clipShape(RoundedRectangle(cornerRadius: 16))

                    Text("More")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.primary)
                }
                .frame(maxWidth: .infinity)
            }
            .tourAnchor("home.more")
        }
    }

    private func openEntry(
        _ kind: TransactionKind
    ) {

        selectedAction = kind
    }

    // MARK: - Month Selector

    private var monthSelector: some View {

        HStack {

            Button {

                changeMonth(-1)

            } label: {

                Image(systemName: "chevron.left")
                    .frame(width: 40, height: 40)
            }

            Spacer()

            VStack(spacing: 4) {

                Text(
                    selectedMonth.formatted(
                        .dateTime.month(.wide).year()
                    )
                )
                .font(.headline)

                if calendar.isDate(
                    selectedMonth,
                    equalTo: Date(),
                    toGranularity: .month
                ) {

                    Text("Current month")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Button {

                changeMonth(1)

            } label: {

                Image(systemName: "chevron.right")
                    .frame(width: 40, height: 40)
            }
            .disabled(
                calendar.isDate(
                    selectedMonth,
                    equalTo: Date(),
                    toGranularity: .month
                )
            )
        }
        .foregroundStyle(.primary)
        .financeCard()
    }

    private func changeMonth(_ value: Int) {

        guard let date = calendar.date(
            byAdding: .month,
            value: value,
            to: selectedMonth
        ) else { return }

        selectedMonth = date
    }

    // MARK: - Monthly Overview

    private var monthlyOverview: some View {

        VStack(alignment: .leading, spacing: 14) {

            FinanceSectionHeader(
                title: "Monthly overview",
                subtitle: "Your recorded cash flow"
            )

            if let summary {

                HStack(spacing: 12) {

                    Button {
                        showingMonthlyIncome = true
                    } label: {
                        FinanceMetricCard(
                            title: "Income",
                            value: store.money(summary.income),
                            icon: "arrow.down.left",
                            color: SaveUpStyle.income,
                            detail: "Tap to view this month's income"
                        )
                    }
                    .buttonStyle(.plain)

                    FinanceMetricCard(
                        title: "Expenses",
                        value: store.money(summary.expenses),
                        icon: "arrow.up.right",
                        color: SaveUpStyle.expense
                    )
                }

                VStack(alignment: .leading, spacing: 14) {

                    Text("Net cash flow")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Text(store.money(summary.netCashFlow))
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(
                            summary.netCashFlow >= 0
                            ? SaveUpStyle.income
                            : SaveUpStyle.expense
                        )

                    if !store.preferences.hideBalances {

                        if summary.income > 0 {

                            HStack {

                                Text("Savings rate")
                                    .font(.subheadline)

                                Spacer()

                                Text(
                                    (
                                        FinanceCalculator.number(
                                            summary.savingsRate
                                        ) / 100
                                    ).formatted(
                                        .percent.precision(
                                            .fractionLength(1)
                                        )
                                    )
                                )
                                .font(.headline)
                            }

                            FinanceProgressBar(
                                progress: min(
                                    max(
                                        FinanceCalculator.number(
                                            summary.savingsRate
                                        ) / 100,
                                        0
                                    ),
                                    1
                                )
                            )
                        }

                        if let previousSummary {

                            Divider()

                            comparisonRow(
                                title: "Income vs. previous month",
                                current: summary.income,
                                previous: previousSummary.income
                            )

                            comparisonRow(
                                title: "Expenses vs. previous month",
                                current: summary.expenses,
                                previous: previousSummary.expenses,
                                lowerIsBetter: true
                            )
                        }
                    }
                }
                .financeCard()

            } else {

                FinanceInsightCard(
                    icon: "arrow.left.arrow.right",
                    title: "Exchange rates required",
                    message: "Add missing currency exchange rates to calculate your monthly totals."
                )
            }
        }
    }

    private func comparisonRow(
        title: String,
        current: Decimal,
        previous: Decimal,
        lowerIsBetter: Bool = false
    ) -> some View {

        let comparison = FinanceCalculator.compare(
            current: FinanceCalculator.number(current),
            previous: FinanceCalculator.number(previous)
        )

        return HStack {

            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer()

            FinanceComparisonLabel(
                percentage: comparison.percentageChange,
                lowerIsBetter: lowerIsBetter
            )
        }
    }

    // MARK: - Budgets

    private var budgetSection: some View {

        VStack(alignment: .leading, spacing: 14) {

            FinanceSectionHeader(
                title: "Budgets",
                subtitle: "Stay in control of your spending"
            )

            ForEach(activeBudgets.prefix(3)) { budget in

                if let spent = store.budgetSpent(budget) {

                    let remaining = budget.limit - spent

                    let limitValue = FinanceCalculator.number(budget.limit)

                    let progress =
                        limitValue > 0
                        ? FinanceCalculator.number(spent) / limitValue
                        : 0

                    FinanceBudgetCard(
                        title: budget.name,
                        spent: store.money(
                            spent,
                            currency: budget.currency
                        ),
                        limit: store.money(
                            budget.limit,
                            currency: budget.currency
                        ),
                        remaining: store.money(
                            abs(remaining),
                            currency: budget.currency
                        ) + (
                            remaining >= 0
                            ? " remaining"
                            : " over budget"
                        ),
                        progress:
                            store.preferences.hideBalances
                            ? 0 : progress,
                        warningPercentage:
                            Double(budget.warningPercentage) / 100
                    )

                    if budget.period == .monthly
                        && !store.preferences.hideBalances {

                        dailyAllowanceCard(
                            budget: budget,
                            spent: spent
                        )
                    }

                } else {

                    FinanceInsightCard(
                        icon: "exclamationmark.circle",
                        title: budget.name,
                        message: "Budget total unavailable. Check dates and exchange rates."
                    )
                }
            }
        }
    }

    private func dailyAllowanceCard(
        budget: FinanceBudget,
        spent: Decimal
    ) -> some View {

        let estimate = FinanceCalculator.budgetEstimate(
            limit: FinanceCalculator.number(budget.limit),
            spent: FinanceCalculator.number(spent),
            period: store.budgetInterval(budget)
        )

        return HStack {

            VStack(alignment: .leading, spacing: 6) {

                Text("Daily spending allowance")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Text(
                    store.money(
                        Decimal(estimate.dailyAllowance),
                        currency: budget.currency
                    )
                )
                .font(.title2.bold())
            }

            Spacer()

            Text(
                "\(estimate.remainingDays) days left"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .financeCard()
    }

    // MARK: - Savings Goals

    private var goalsSection: some View {

        VStack(alignment: .leading, spacing: 14) {

            FinanceSectionHeader(
                title: "Savings goals",
                subtitle: "Small steps, big achievements"
            )

            ForEach(activeGoals.prefix(3)) { goal in

                let saved = store.goalBalance(goal.id)

                let estimate = FinanceCalculator.estimateGoal(
                    target: FinanceCalculator.number(
                        goal.targetAmount
                    ),
                    currentSavings: FinanceCalculator.number(
                        saved
                    ),
                    monthlyContribution: FinanceCalculator.number(
                        goal.monthlyContribution
                    ),
                    annualReturn: FinanceCalculator.number(
                        goal.expectedAnnualReturn
                    ),
                    targetDate: goal.targetDate
                )

                FinanceGoalCard(
                    goal: goal,
                    savedAmount: store.money(
                        saved,
                        currency: goal.currency
                    ),
                    targetAmount: store.money(
                        goal.targetAmount,
                        currency: goal.currency
                    ),
                    progress:
                        store.preferences.hideBalances
                        ? 0 : store.goalProgress(goal),
                    estimatedDate:
                        store.preferences.hideBalances
                        ? nil : estimate.estimatedCompletionDate
                )
            }
        }
    }

    // MARK: - Accounts

    private var accountsSection: some View {

        VStack(alignment: .leading, spacing: 14) {

            FinanceSectionHeader(
                title: "Your accounts",
                subtitle: "All your money in one place"
            )

            ForEach(activeAccounts.prefix(4)) { account in

                FinanceAccountCard(
                    account: account,
                    formattedBalance: store.money(
                        store.balance(for: account.id),
                        currency: account.currency
                    )
                )
            }
        }
    }

    // MARK: - Upcoming Payments

    private var upcomingSection: some View {

        let upcoming = upcomingPayments()

        return VStack(alignment: .leading, spacing: 14) {

            FinanceSectionHeader(
                title: "Upcoming",
                subtitle: "Next 30 days"
            )

            if upcoming.isEmpty {

                FinanceInsightCard(
                    icon: "calendar.badge.checkmark",
                    title: "No upcoming payments",
                    message: "Scheduled income and expenses will appear here."
                )

            } else {

                ForEach(upcoming.prefix(5)) { item in

                    Button {
                        editingUpcomingInstruction = item.instruction
                    } label: {
                        HStack(spacing: 14) {

                            Image(
                                systemName: SaveUpStyle.icon(
                                    for: item.instruction.kind
                                )
                            )
                            .font(.title3)
                            .foregroundStyle(
                                SaveUpStyle.color(
                                    for: item.instruction.kind
                                )
                            )
                            .frame(width: 42, height: 42)
                            .background(
                                Color.primary.opacity(0.05)
                            )
                            .clipShape(
                                RoundedRectangle(cornerRadius: 12)
                            )

                            VStack(alignment: .leading, spacing: 5) {

                                Text(item.instruction.name)
                                    .font(.subheadline.weight(.medium))

                                Text(
                                    item.date.formatted(
                                        .dateTime.day().month().year()
                                    )
                                )
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Text(
                                store.money(
                                    item.instruction.amount,
                                    currency: item.instruction.currency
                                )
                            )
                            .font(.subheadline.weight(.semibold))
                        }
                        .contentShape(Rectangle())
                        .financeCard()
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Edit this recurring schedule")
                }
            }
        }
    }

    private func upcomingPayments() -> [HomeUpcomingPayment] {

        let today = calendar.startOfDay(for: Date())

        let end = calendar.date(
            byAdding: .day,
            value: 30,
            to: today
        ) ?? today

        var result: [HomeUpcomingPayment] = []

        for instruction in store.recurringInstructions
        where !instruction.isPaused {

            let dates = store.scheduledDates(
                for: instruction,
                until: end
            )

            for date in dates where date > today {

                let skipped = instruction.skippedDates.contains {
                    calendar.isDate(
                        $0,
                        inSameDayAs: date
                    )
                }

                let recorded = store.transactions.contains {
                    $0.recurrenceID == instruction.id
                    && calendar.isDate(
                        $0.date,
                        inSameDayAs: date
                    )
                }

                if !skipped && !recorded {

                    result.append(
                        HomeUpcomingPayment(
                            instruction: instruction,
                            date: date
                        )
                    )
                }
            }
        }

        return result.sorted {
            $0.date < $1.date
        }
    }

    // MARK: - Smart Insights

    private var smartInsights: some View {

        VStack(alignment: .leading, spacing: 14) {

            if !store.preferences.hideBalances,
               let summary {

                FinanceSectionHeader(
                    title: "Financial insights"
                )

                if summary.income == 0
                    && summary.expenses == 0 {

                    FinanceInsightCard(
                        icon: "chart.line.uptrend.xyaxis",
                        title: "Start tracking",
                        message: "Record your income and expenses to unlock personalized financial insights."
                    )

                } else if summary.netCashFlow < 0 {

                    FinanceInsightCard(
                        icon: "exclamationmark.triangle",
                        title: "Negative cash flow",
                        message: "Your recorded expenses exceed your income for this month.",
                        color: SaveUpStyle.warning
                    )

                } else if summary.income > 0 {

                    FinanceInsightCard(
                        icon: "leaf",
                        title: "Positive cash flow",
                        message: "You have kept "
                            + store.money(summary.netCashFlow)
                            + " after recorded expenses this month.",
                        color: SaveUpStyle.income
                    )
                }

                if let previousSummary,
                   previousSummary.expenses > 0 {

                    let comparison = FinanceCalculator.compare(
                        current: FinanceCalculator.number(
                            summary.expenses
                        ),
                        previous: FinanceCalculator.number(
                            previousSummary.expenses
                        )
                    )

                    if let change = comparison.percentageChange,
                       abs(change) >= 1 {

                        let percentage = (
                            abs(change) / 100
                        ).formatted(
                            .percent.precision(
                                .fractionLength(1)
                            )
                        )

                        FinanceInsightCard(
                            icon: change > 0
                                ? "arrow.up.right"
                                : "arrow.down.right",
                            title: change > 0
                                ? "Spending increased"
                                : "Spending decreased",
                            message: "Recorded expenses are "
                                + percentage
                                + (
                                    change > 0
                                    ? " higher"
                                    : " lower"
                                )
                                + " than the previous month.",
                            color: change > 0
                                ? SaveUpStyle.warning
                                : SaveUpStyle.income
                        )
                    }
                }
            }
        }
    }

    // MARK: - Recent Activity

    private var recentActivity: some View {

        VStack(alignment: .leading, spacing: 14) {

            FinanceSectionHeader(
                title: "Recent activity"
            )

            if recentTransactions.isEmpty {

                FinanceEmptyState(
                    icon: "list.bullet.rectangle",
                    title: "No transactions yet",
                    message: "Add your first income or expense to get started.",
                    actionTitle: "Add income"
                ) {
                    openEntry(.income)
                }

            } else {

                VStack(spacing: 10) {

                    ForEach(recentTransactions) { transaction in

                        let category = store.category(
                            transaction.categoryID
                        )

                        FinanceTransactionRow(
                            transaction: transaction,
                            categoryName:
                                category?.name
                                ?? transaction.kind.rawValue,
                            categoryIcon:
                                category?.icon
                                ?? SaveUpStyle.icon(
                                    for: transaction.kind
                                ),
                            accountName:
                                store.account(
                                    transaction.accountID
                                )?.name ?? "Account",
                            formattedAmount: store.money(
                                transaction.amount,
                                currency: transaction.currency
                            )
                        )

                        if transaction.id
                            != recentTransactions.last?.id {

                            Divider()
                        }
                    }
                }
                .financeCard()
            }
        }
    }
}

// MARK: - Upcoming Payment Model

struct HomeUpcomingPayment: Identifiable {

    let instruction: RecurringInstruction
    let date: Date

    var id: String {
        "\(instruction.id)-\(date.timeIntervalSince1970)"
    }
}

private struct HomeScheduledIncome: Identifiable {
    let instruction: RecurringInstruction
    let date: Date

    var id: String {
        "\(instruction.id)-\(date.timeIntervalSince1970)"
    }
}

struct HomeMonthlyIncomeView: View {

    @EnvironmentObject private var store: FinanceStore
    @Environment(\.dismiss) private var dismiss
    @State private var selectedMonth: Date
    @State private var editingTransaction: FinanceTransaction?
    @State private var editingInstruction: RecurringInstruction?
    @State private var showingAddIncome = false

    private let calendar = Calendar.current

    init(initialMonth: Date) {
        _selectedMonth = State(initialValue: initialMonth)
    }

    private var monthStart: Date {
        calendar.dateInterval(of: .month, for: selectedMonth)?.start
            ?? calendar.startOfDay(for: selectedMonth)
    }

    private var nextMonthStart: Date {
        calendar.date(byAdding: .month, value: 1, to: monthStart)
            ?? monthStart
    }

    private var recordedIncomes: [FinanceTransaction] {
        store.transactions
            .filter {
                $0.kind == .income
                && $0.date >= monthStart
                && $0.date < nextMonthStart
            }
            .sorted { $0.date > $1.date }
    }

    private var scheduledIncomes: [HomeScheduledIncome] {
        store.recurringInstructions
            .filter { $0.kind == .income && !$0.isPaused }
            .flatMap { instruction in
                store.scheduledDates(
                    for: instruction,
                    until: nextMonthStart.addingTimeInterval(-1)
                )
                .filter { $0 >= monthStart && $0 < nextMonthStart }
                .filter { date in
                    !instruction.skippedDates.contains {
                        calendar.isDate($0, inSameDayAs: date)
                    }
                    && !store.transactions.contains {
                        $0.recurrenceID == instruction.id
                        && calendar.isDate($0.date, inSameDayAs: date)
                    }
                }
                .map { HomeScheduledIncome(instruction: instruction, date: $0) }
            }
            .sorted { $0.date < $1.date }
    }

    private var expectedIncomeTotal: Decimal? {
        guard let summary = store.monthlySummary(for: selectedMonth) else {
            return nil
        }
        var total = summary.income

        for item in scheduledIncomes {
            guard let converted = store.convert(
                item.instruction.amount,
                from: item.instruction.currency,
                to: store.preferences.baseCurrency,
                asOf: item.date
            ) else { return nil }

            total += converted
        }

        return total
    }

    private var monthOptions: [Date] {
        (-6...6).compactMap {
            calendar.date(byAdding: .month, value: $0, to: monthStart)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                monthPicker

                List {
                    Section {
                        if recordedIncomes.isEmpty {
                            Text("No recorded income for this month.")
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(recordedIncomes) { transaction in
                                Button {
                                    editingTransaction = transaction
                                } label: {
                                    incomeRow(
                                        name: transaction.name,
                                        date: transaction.date,
                                        amount: transaction.amount,
                                        currency: transaction.currency,
                                        subtitle: store.account(transaction.accountID)?.name
                                            ?? "Income"
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    } header: {
                        HStack {
                            Text("Recorded income")
                            Spacer()
                            Text(store.money(store.monthlySummary(for: selectedMonth)?.income ?? 0))
                                .fontWeight(.semibold)
                        }
                    }

                    Section("Scheduled income") {
                        if scheduledIncomes.isEmpty {
                            Text("No scheduled income for this month.")
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(scheduledIncomes) { item in
                                Button {
                                    editingInstruction = item.instruction
                                } label: {
                                    incomeRow(
                                        name: item.instruction.name,
                                        date: item.date,
                                        amount: item.instruction.amount,
                                        currency: item.instruction.currency,
                                        subtitle: item.instruction.automatic
                                            ? "Automatic · tap to edit schedule"
                                            : "Manual · tap to edit schedule"
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Expected income total")
                            .font(.subheadline.weight(.semibold))
                        Text("Recorded + scheduled")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Text(expectedIncomeTotal.map { store.money($0) } ?? "Rate required")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(SaveUpStyle.income)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .background(.regularMaterial)
            }
            .navigationTitle("Income")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingAddIncome = true
                    } label: {
                        Label("Add income", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingAddIncome) {
                HomeQuickEntryForm(kind: .income, initialDate: selectedMonth)
                    .environmentObject(store)
            }
            .sheet(item: $editingTransaction) { transaction in
                ActivityEditForm(transaction: transaction)
                    .environmentObject(store)
            }
            .sheet(item: $editingInstruction) { instruction in
                RecurringInstructionEditor(instruction: instruction)
                    .environmentObject(store)
            }
        }
    }

    private var monthPicker: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 8) {
                HStack {
                    Button {
                        shiftMonth(-1)
                    } label: {
                        Image(systemName: "chevron.left")
                            .frame(width: 36, height: 36)
                    }

                    Spacer()

                    Text(selectedMonth.formatted(.dateTime.month(.wide).year()))
                        .font(.headline)

                    Spacer()

                    Button {
                        shiftMonth(1)
                    } label: {
                        Image(systemName: "chevron.right")
                            .frame(width: 36, height: 36)
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 12)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(monthOptions, id: \.self) { month in
                            let isSelected = calendar.isDate(
                                month,
                                equalTo: selectedMonth,
                                toGranularity: .month
                            )

                            Button {
                                selectedMonth = month
                            } label: {
                                Text(month.formatted(.dateTime.month(.abbreviated).year()))
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(isSelected ? .white : .primary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(
                                        isSelected ? SaveUpStyle.accent : Color.primary.opacity(0.06)
                                    )
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .id(month)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
            .padding(.vertical, 10)
            .onAppear { proxy.scrollTo(monthStart, anchor: .center) }
            .onChange(of: selectedMonth) { _, _ in
                DispatchQueue.main.async {
                    proxy.scrollTo(monthStart, anchor: .center)
                }
            }
        }
    }

    private func shiftMonth(_ value: Int) {
        guard let date = calendar.date(
            byAdding: .month,
            value: value,
            to: monthStart
        ) else { return }
        selectedMonth = date
    }

    private func incomeRow(
        name: String,
        date: Date,
        amount: Decimal,
        currency: String,
        subtitle: String
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.down.left")
                .foregroundStyle(SaveUpStyle.income)
                .frame(width: 38, height: 38)
                .background(SaveUpStyle.income.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 11))

            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(.subheadline.weight(.medium))
                Text("\(date.formatted(.dateTime.day().month(.abbreviated))) · \(subtitle)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Text(store.money(amount, currency: currency))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SaveUpStyle.income)
        }
        .contentShape(Rectangle())
        .padding(.vertical, 3)
    }
}

// MARK: - Quick Transaction Form

struct HomeQuickEntryForm: View {

    @EnvironmentObject private var store: FinanceStore
    @Environment(\.dismiss) private var dismiss

    let kind: TransactionKind

    init(kind: TransactionKind, initialDate: Date = Date()) {
        self.kind = kind
        _date = State(initialValue: initialDate)
    }

    @State private var name = ""
    @State private var amountText = ""
    @State private var receivedAmount: Decimal = 0

    @State private var accountID: UUID?
    @State private var destinationID: UUID?
    @State private var categoryID: UUID?
    @State private var selectedCurrency: String?

    @State private var date = Date()
    @State private var notes = ""

    @State private var frequency: RecurrenceRule = .once
    @State private var automatic = false
    @State private var hasEndDate = false
    @State private var reminderEnabled = false
    @State private var reminderDaysBefore = 0
    @State private var endDate = Date()

    @State private var showError = false
    @State private var isSaving = false
    @State private var errorMessage = "Please check your transaction details."

    private var amount: Decimal {
        SaveUpAmountParser.parse(amountText)
    }

    private var accounts: [FinanceAccount] {
        store.accounts.filter { !$0.isArchived }
    }

    private var sourceAccount: FinanceAccount? {

        guard let accountID else { return nil }

        return store.account(accountID)
    }

    private var destinationAccount: FinanceAccount? {

        guard let destinationID else { return nil }

        return store.account(destinationID)
    }

    private var currency: String {

        selectedCurrency
            ?? sourceAccount?.currency
            ?? store.preferences.baseCurrency
    }

    private var currencyOptions: [String] {
        Array(Set(
            Locale.commonISOCurrencyCodes
            + accounts.map(\.currency)
            + [store.preferences.baseCurrency, currency]
        )).sorted()
    }

    private var availableCategories: [FinanceCategory] {

        store.categories.filter {

            !$0.isArchived
            && $0.kind == (
                kind == .refund ? .expense : kind
            )
        }
    }

    private var needsConversion: Bool {

        guard let sourceAccount,
              let destinationAccount
        else { return false }

        return sourceAccount.currency
            != destinationAccount.currency
    }

    private var canSave: Bool {

        guard amount > 0,
              sourceAccount != nil
        else { return false }

        if kind == .transfer {

            guard let destinationID,
                  destinationID != accountID,
                  destinationAccount != nil
            else { return false }

            return !needsConversion
                || receivedAmount > 0
        }

        return !name.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty
    }

    var body: some View {

        NavigationStack {

            Form {

                Section("Amount") {

                    HStack {

                        Text(currency)
                            .foregroundStyle(.secondary)

                        TextField("0", text: $amountText)
                        .keyboardType(.decimalPad)
                        .font(.largeTitle.bold())
                    }

                    if kind != .transfer {
                        Picker("Currency", selection: Binding(
                            get: { currency },
                            set: { selectedCurrency = $0 }
                        )) {
                            ForEach(currencyOptions, id: \.self) { code in
                                Text("\(code) · \(Locale.current.localizedString(forCurrencyCode: code) ?? code)")
                                    .tag(code)
                            }
                        }
                    }

                    if kind != .transfer,
                       let sourceAccount,
                       sourceAccount.currency != currency {
                        if let accountValue = store.convert(
                            amount,
                            from: currency,
                            to: sourceAccount.currency,
                            asOf: date
                        ) {
                            Text("Account impact: \(store.money(accountValue, currency: sourceAccount.currency))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("The rate will be fetched when you save.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Details") {

                    if kind != .transfer {

                        TextField(
                            "Transaction name",
                            text: $name
                        )
                    }

                    Picker(
                        accountPickerTitle,
                        selection: $accountID
                    ) {

                        Text("Select account")
                            .tag(nil as UUID?)

                        ForEach(accounts) { account in

                            Text(account.name)
                                .tag(Optional(account.id))
                        }
                    }

                    Text(accountPickerDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if kind == .transfer {

                        Picker(
                            "To account",
                            selection: $destinationID
                        ) {

                            Text("Select account")
                                .tag(nil as UUID?)

                            ForEach(
                                accounts.filter {
                                    $0.id != accountID
                                }
                            ) { account in

                                Text(account.name)
                                    .tag(Optional(account.id))
                            }
                        }

                        if needsConversion {

                            TextField(
                                "Received amount",
                                value: $receivedAmount,
                                format: .number
                            )
                            .keyboardType(.decimalPad)

                            Text(
                                destinationAccount?.currency
                                ?? ""
                            )
                            .font(.caption)

                            Button("Use reference exchange rate") {
                                Task { await updateTransferAmount() }
                            }
                            .font(.caption)
                        }

                    } else {

                        CategoryPickerRow(
                            selection: $categoryID,
                            kind: kind
                        )
                    }

                    DatePicker(
                        "Date",
                        selection: $date,
                        displayedComponents: .date
                    )

                    TextField(
                        "Notes (optional)",
                        text: $notes,
                        axis: .vertical
                    )
                }

                if kind == .income || kind == .expense {

                    Section("Repeat") {

                        Picker(
                            "Frequency",
                            selection: $frequency
                        ) {

                            ForEach(
                                RecurrenceRule.allCases,
                                id: \.self
                            ) { rule in

                                Text(rule.rawValue)
                                    .tag(rule)
                            }
                        }

                        Text("Choose how often this income or expense should be scheduled.")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        if frequency == .weekly || frequency == .biweekly {
                            WeekdayPicker(date: $date)
                        }

                        if frequency != .once {

                            Toggle(
                                "Automatically record",
                                isOn: $automatic
                            )

                            Text(
                                automatic
                                ? "Record scheduled payments when due. Bank payments are not verified."
                                : "Confirm scheduled payments manually."
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)

                            Toggle(
                                "Set end date",
                                isOn: $hasEndDate
                            )

                            if hasEndDate {

                                DatePicker(
                                    "End date",
                                    selection: $endDate,
                                    in: Calendar.current
                                        .startOfDay(for: date)...,
                                    displayedComponents: .date
                                )
                            }
                        }
                    }

                    if frequency != .once {
                        ReminderFormSection(
                            isOn: $reminderEnabled,
                            daysBefore: $reminderDaysBefore,
                            kind: kind
                        )
                    }
                }
            }
            .navigationTitle("Add " + kind.rawValue.lowercased())
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {

                if accountID == nil {
                    accountID = accounts.first?.id
                }

                if selectedCurrency == nil {
                    selectedCurrency = sourceAccount?.currency
                        ?? store.preferences.baseCurrency
                }

                if categoryID == nil {
                    categoryID = availableCategories.first?.id
                }
            }
            .onChange(of: accountID) { _, newValue in

                if destinationID == newValue {
                    destinationID = nil
                }

                if let newValue,
                   let account = store.account(newValue) {
                    selectedCurrency = account.currency
                }

                if kind == .transfer {
                    Task { await updateTransferAmount() }
                }
            }
            .onChange(of: destinationID) { _, _ in
                if kind == .transfer {
                    Task { await updateTransferAmount() }
                }
            }
            .onChange(of: amount) { _, _ in
                if kind == .transfer && needsConversion {
                    Task { await updateTransferAmount() }
                }
            }
            .onChange(of: date) { _, newDate in

                if endDate < newDate {
                    endDate = newDate
                }

                if kind == .transfer && needsConversion {
                    Task { await updateTransferAmount() }
                }
            }
            .toolbar {

                ToolbarItem(
                    placement: .cancellationAction
                ) {

                    Button("Cancel") {
                        dismiss()
                    }
                }

                ToolbarItem(
                    placement: .confirmationAction
                ) {

                    Button("Save") {
                        Task { await saveTransaction() }
                    }
                    .disabled(!canSave || isSaving)
                }
            }
            .alert(
                "Unable to save",
                isPresented: $showError
            ) {

                Button("OK", role: .cancel) {}

            } message: {

                Text(errorMessage)
            }
        }
    }

    private var accountPickerTitle: String {
        switch kind {
        case .income:
            return "Add income to"
        case .expense:
            return "Pay from account"
        case .refund:
            return "Refund to account"
        case .transfer:
            return "From account"
        case .adjustment:
            return "Adjust balance in"
        }
    }

    private var accountPickerDescription: String {
        switch kind {
        case .income:
            return "This is where the money will be added. To create a new bank or cash account, use Accounts."
        case .expense:
            return "Choose the account this money came from."
        case .refund:
            return "Choose the account that received the refund."
        case .transfer:
            return "Choose the account the money will leave. Transfers are not counted as income or expenses."
        case .adjustment:
            return "Choose the account whose balance should be adjusted."
        }
    }

    @MainActor
    private func saveTransaction() async {

        guard canSave,
              let accountID
        else { return }

        isSaving = true
        defer { isSaving = false }

        if kind == .transfer {

            guard let destinationID else { return }

            let received = needsConversion
                ? receivedAmount : amount

            let success = store.addTransaction(
                FinanceTransaction(
                    name: "Transfer",
                    amount: amount,
                    kind: .transfer,
                    currency: currency,
                    accountID: accountID,
                    destinationAccountID: destinationID,
                    destinationAmount: received,
                    exchangeRate: received / amount,
                    date: date,
                    notes: notes
                )
            )

            if success {
                dismiss()
            } else {
                showError = true
            }

            return
        }

        let cleanName = name.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        if frequency != .once {

            guard let sourceAccount,
                  let accountRate = await store.exchangeRate(
                    from: currency,
                    to: sourceAccount.currency,
                    asOf: date
                  ) else {
                errorMessage = "A rate for \(currency) to \(sourceAccount?.currency ?? "account currency") could not be found. Try again later or add a manual rate in Settings."
                showError = true
                return
            }

            var plan = RecurringInstruction(
                name: cleanName,
                amount: amount,
                kind: kind,
                currency: currency,
                exchangeRate: accountRate,
                accountID: accountID,
                categoryID: categoryID,
                frequency: frequency,
                startDate: date,
                endDate: hasEndDate ? endDate : nil,
                automatic: automatic,
                notes: notes
            )
            plan.reminderEnabled = reminderEnabled
            plan.reminderDaysBefore = reminderDaysBefore

            store.addRecurringInstruction(plan)

            dismiss()

        } else {

            guard let sourceAccount,
                  let accountRate = await store.exchangeRate(
                    from: currency,
                    to: sourceAccount.currency,
                    asOf: date
                  ) else {
                errorMessage = "A rate for \(currency) to \(sourceAccount?.currency ?? "account currency") could not be found. Try again later or add a manual rate in Settings."
                showError = true
                return
            }

            let success = store.addTransaction(
                FinanceTransaction(
                    name: cleanName,
                    amount: amount,
                    kind: kind,
                    currency: currency,
                    accountID: accountID,
                    categoryID: categoryID,
                    exchangeRate: accountRate,
                    date: date,
                    notes: notes
                )
            )

            if success {
                dismiss()
            } else {
                showError = true
            }
        }
    }

    @MainActor
    private func updateTransferAmount() async {
        guard let sourceAccount,
              let destinationAccount,
              sourceAccount.currency != destinationAccount.currency,
              amount > 0,
              let rate = await store.exchangeRate(
                from: sourceAccount.currency,
                to: destinationAccount.currency,
                asOf: date
              ) else { return }
        receivedAmount = amount * rate
    }
}
