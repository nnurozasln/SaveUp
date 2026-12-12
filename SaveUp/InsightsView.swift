
import SwiftUI
import Charts

// MARK: - Analytics Period

private enum InsightsPeriod: String, CaseIterable {

    case threeMonths = "3M"
    case sixMonths = "6M"
    case twelveMonths = "12M"
    case custom = "Custom"
}

// MARK: - Chart Models

private struct InsightsMonth: Identifiable {

    let date: Date
    let income: Double
    let expenses: Double
    let net: Double
    let netWorth: Double?

    var id: Date { date }

    var savingsRate: Double {

        income > 0 ? net / income : 0
    }
}

private struct InsightsCategory: Identifiable {

    let name: String
    let amount: Double

    var id: String { name }
}

// MARK: - Insights Screen

struct InsightsView: View {

    @EnvironmentObject private var store: FinanceStore

    @State private var period: InsightsPeriod = .sixMonths

    @State private var selectedTab = 0

    @State private var startDate = Calendar.current.date(
        byAdding: .month,
        value: -5,
        to: Date()
    ) ?? Date()

    @State private var endDate = Date()

    @State private var comparisonMonth1 = Date()

    @State private var comparisonMonth2 = Calendar.current.date(
        byAdding: .month,
        value: -1,
        to: Date()
    ) ?? Date()

    @State private var comparisonMonth3 = Calendar.current.date(
        byAdding: .month,
        value: -2,
        to: Date()
    ) ?? Date()

    private let calendar = Calendar.current

    // MARK: - Date Range

    private var rangeStart: Date {

        let currentMonth = calendar.dateInterval(
            of: .month,
            for: Date()
        )?.start ?? Date()

        switch period {

        case .threeMonths:

            return calendar.date(
                byAdding: .month,
                value: -2,
                to: currentMonth
            ) ?? currentMonth

        case .sixMonths:

            return calendar.date(
                byAdding: .month,
                value: -5,
                to: currentMonth
            ) ?? currentMonth

        case .twelveMonths:

            return calendar.date(
                byAdding: .month,
                value: -11,
                to: currentMonth
            ) ?? currentMonth

        case .custom:

            return calendar.startOfDay(
                for: min(startDate, endDate)
            )
        }
    }

    private var rangeEnd: Date {

        if period == .custom {

            let day = calendar.startOfDay(
                for: max(startDate, endDate)
            )

            let nextDay = calendar.date(
                byAdding: .day,
                value: 1,
                to: day
            ) ?? day

            return min(Date(), nextDay)
        }

        return Date()
    }

    // MARK: - Data

    private var selectedTransactions: [FinanceTransaction] {

        store.transactions.filter {

            $0.date >= rangeStart
            && $0.date < rangeEnd
            && $0.date <= Date()
        }
    }

    private var hasMissingRates: Bool {

        selectedTransactions.contains { transaction in

            guard transaction.kind == .income
                    || transaction.kind == .expense
                    || transaction.kind == .refund
            else { return false }

            return store.convert(
                transaction.amount,
                from: transaction.currency,
                to: store.preferences.baseCurrency,
                asOf: transaction.date
            ) == nil
        }
    }

    private func converted(
        _ transaction: FinanceTransaction
    ) -> Double? {

        guard let value = store.convert(
            transaction.amount,
            from: transaction.currency,
            to: store.preferences.baseCurrency,
            asOf: transaction.date
        ) else { return nil }

        return NSDecimalNumber(
            decimal: value
        ).doubleValue
    }

    private var totalIncome: Double {

        selectedTransactions.reduce(0) {
            total, transaction in

            guard transaction.kind == .income
            else { return total }

            return total + (converted(transaction) ?? 0)
        }
    }

    private var totalExpenses: Double {

        selectedTransactions.reduce(0) {
            total, transaction in

            let amount = converted(transaction) ?? 0

            switch transaction.kind {

            case .expense:
                return total + amount

            case .refund:
                return total - amount

            default:
                return total
            }
        }
    }

    private var netSavings: Double {

        totalIncome - totalExpenses
    }

    private var savingsRate: Double {

        totalIncome > 0
        ? netSavings / totalIncome
        : 0
    }

    private var daysInRange: Int {

        // For past custom ranges rangeEnd is midnight of the day
        // AFTER the last selected day, so step back one second.
        let lastMoment =
            rangeEnd > rangeStart
            ? rangeEnd.addingTimeInterval(-1)
            : rangeEnd

        return max(
            1,
            (
                calendar.dateComponents(
                    [.day],
                    from: calendar.startOfDay(
                        for: rangeStart
                    ),
                    to: calendar.startOfDay(
                        for: lastMoment
                    )
                ).day ?? 0
            ) + 1
        )
    }

    private var averageDailySpending: Double {

        totalExpenses / Double(daysInRange)
    }

    private var monthlyData: [InsightsMonth] {

        guard rangeStart <= rangeEnd else {
            return []
        }

        var result: [InsightsMonth] = []

        var month = calendar.dateInterval(
            of: .month,
            for: rangeStart
        )?.start ?? rangeStart

        while month < rangeEnd,
              result.count < 600 {

            let nextMonth = calendar.date(
                byAdding: .month,
                value: 1,
                to: month
            ) ?? month

            guard nextMonth > month else {
                break
            }

            let transactions = selectedTransactions.filter {

                $0.date >= month
                && $0.date < nextMonth
            }

            var income = 0.0
            var expenses = 0.0

            for transaction in transactions {

                let amount = converted(transaction) ?? 0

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

            let snapshotDate = min(
                rangeEnd,
                nextMonth.addingTimeInterval(-1)
            )

            let worth = store.netWorth(
                asOf: snapshotDate
            ).map {
                NSDecimalNumber(
                    decimal: $0
                ).doubleValue
            }

            result.append(
                InsightsMonth(
                    date: month,
                    income: income,
                    expenses: expenses,
                    net: income - expenses,
                    netWorth: worth
                )
            )

            month = nextMonth
        }

        return result
    }

    private var categoryData: [InsightsCategory] {

        var totals: [String: Double] = [:]

        for transaction in selectedTransactions {

            guard transaction.kind == .expense
                    || transaction.kind == .refund
            else { continue }

            guard let amount = converted(transaction)
            else { continue }

            let sign: Double =
                transaction.kind == .refund ? -1 : 1

            if !transaction.splits.isEmpty {

                for split in transaction.splits {

                    let name = store.category(
                        split.categoryID
                    )?.name ?? "Uncategorized"

                    guard let convertedSplit = store.convert(
                        split.amount,
                        from: transaction.currency,
                        to: store.preferences.baseCurrency,
                        asOf: transaction.date
                    ) else { continue }

                    totals[name, default: 0] +=
                        NSDecimalNumber(
                            decimal: convertedSplit
                        ).doubleValue * sign
                }

            } else {

                let name = store.category(
                    transaction.categoryID
                )?.name ?? "Uncategorized"

                totals[name, default: 0] += amount * sign
            }
        }

        return totals
            .map {
                InsightsCategory(
                    name: $0.key,
                    amount: $0.value
                )
            }
            .sorted {
                $0.amount > $1.amount
            }
    }

    private var positiveCategories: [InsightsCategory] {

        categoryData.filter {
            $0.amount > 0
        }
    }

    private var positiveCategoryTotal: Double {

        positiveCategories.reduce(0) {
            $0 + $1.amount
        }
    }

    // MARK: - Main Screen

    var body: some View {

        ScrollView {

            VStack(alignment: .leading, spacing: 20) {

                FinanceCurrencyPicker()
                    .frame(maxWidth: .infinity, alignment: .trailing)

                Picker("Analytics", selection: $selectedTab) {

                    Text("Overview").tag(0)
                    Text("Spending").tag(1)
                    Text("Compare").tag(2)
                }
                .pickerStyle(.segmented)
                .tourAnchor("insights.tabs")

                if store.preferences.hideBalances {

                    FinanceEmptyState(
                        icon: "eye.slash",
                        title: "Balances are hidden",
                        message: "Turn off balance privacy to view your financial analytics."
                    )

                } else {

                    if selectedTab != 2 {

                        periodSelector

                        if hasMissingRates {

                            FinanceInsightCard(
                                icon: "exclamationmark.triangle",
                                title: "Incomplete analytics",
                                message: "Some transactions have missing exchange rates. Add the required rates to view accurate totals.",
                                color: SaveUpStyle.warning
                            )
                        }
                    }

                    switch selectedTab {

                    case 0:
                        overviewSection

                    case 1:
                        spendingSection

                    default:
                        comparisonSection
                    }
                }
            }
            .padding(20)
        }
        .background(SaveUpStyle.pageBackground)
        .navigationTitle("Insights")
    }

    // MARK: - Period Selector

    private var periodSelector: some View {

        VStack(alignment: .leading, spacing: 14) {

            Picker("Period", selection: $period) {

                ForEach(
                    InsightsPeriod.allCases,
                    id: \.self
                ) { item in

                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)

            if period == .custom {

                DatePicker(
                    "From",
                    selection: $startDate,
                    in: ...Date(),
                    displayedComponents: .date
                )

                DatePicker(
                    "To",
                    selection: $endDate,
                    in: ...Date(),
                    displayedComponents: .date
                )
            }

            Text(
                rangeStart.formatted(
                    .dateTime.day().month().year()
                )
                + " – "
                + rangeEnd.formatted(
                    .dateTime.day().month().year()
                )
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .financeCard()
    }

    // MARK: - Overview

    private var overviewSection: some View {

        VStack(alignment: .leading, spacing: 20) {

            LazyVGrid(
                columns: [
                    GridItem(.flexible()),
                    GridItem(.flexible())
                ],
                spacing: 12
            ) {

                metricCard(
                    title: "Total income",
                    value: money(totalIncome),
                    icon: "arrow.down.left",
                    color: SaveUpStyle.income
                )

                metricCard(
                    title: "Total expenses",
                    value: money(totalExpenses),
                    icon: "arrow.up.right",
                    color: SaveUpStyle.expense
                )

                metricCard(
                    title: "Net savings",
                    value: money(netSavings),
                    icon: "wallet.pass",
                    color: netSavings >= 0
                    ? SaveUpStyle.income
                    : SaveUpStyle.expense
                )

                metricCard(
                    title: "Savings rate",
                    value: totalIncome > 0
                    ? savingsRate.formatted(
                        .percent.precision(
                            .fractionLength(1)
                        )
                    )
                    : "N/A",
                    icon: "percent",
                    color: SaveUpStyle.accent
                )
            }

            cashFlowChart

            savingsChart

            netWorthChart

            savingsRateChart

            smartInsights

            monthlyBreakdown
        }
    }

    // MARK: - Cash Flow Chart

    private var cashFlowChart: some View {

        VStack(alignment: .leading, spacing: 14) {

            Text("Income vs expenses")
                .font(.headline)

            Text("Monthly cash flow")
                .font(.caption)
                .foregroundStyle(.secondary)

            Chart {

                ForEach(monthlyData) { item in

                    LineMark(
                        x: .value(
                            "Month",
                            item.date,
                            unit: .month
                        ),
                        y: .value(
                            "Amount",
                            item.income
                        )
                    )
                    .foregroundStyle(
                        by: .value(
                            "Series",
                            "Income"
                        )
                    )
                    .symbol(.circle)

                    LineMark(
                        x: .value(
                            "Month",
                            item.date,
                            unit: .month
                        ),
                        y: .value(
                            "Amount",
                            item.expenses
                        )
                    )
                    .foregroundStyle(
                        by: .value(
                            "Series",
                            "Expenses"
                        )
                    )
                    .symbol(.circle)
                }
            }
            .chartForegroundStyleScale([
                "Income": SaveUpStyle.income,
                "Expenses": SaveUpStyle.expense
            ])
            .chartXAxis {

                AxisMarks(
                    values: .automatic(
                        desiredCount: 6
                    )
                ) {

                    AxisGridLine()

                    AxisValueLabel(
                        format: .dateTime
                            .month(.abbreviated)
                            .year(.twoDigits)
                    )
                }
            }
            .frame(height: 250)
        }
        .financeCard()
    }

    // MARK: - Savings Chart

    private var savingsChart: some View {

        VStack(alignment: .leading, spacing: 14) {

            Text("Monthly net savings")
                .font(.headline)

            Chart(monthlyData) { item in

                BarMark(
                    x: .value(
                        "Month",
                        item.date,
                        unit: .month
                    ),
                    y: .value(
                        "Savings",
                        item.net
                    )
                )
                .foregroundStyle(
                    item.net >= 0
                    ? SaveUpStyle.income
                    : SaveUpStyle.expense
                )
                .cornerRadius(5)

                RuleMark(
                    y: .value("Zero", 0)
                )
                .foregroundStyle(.secondary.opacity(0.4))
            }
            .frame(height: 220)
        }
        .financeCard()
    }

    // MARK: - Net Worth Chart

    private var netWorthChart: some View {

        VStack(alignment: .leading, spacing: 14) {

            Text("Net worth history")
                .font(.headline)

            Text("Historical account balances")
                .font(.caption)
                .foregroundStyle(.secondary)

            if monthlyData.contains(
                where: { $0.netWorth == nil }
            ) {

                Text("Historical exchange rates are required to display a complete net worth chart.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

            } else {

                Chart {

                    ForEach(monthlyData) { item in

                        if let worth = item.netWorth {

                            LineMark(
                                x: .value(
                                    "Month",
                                    item.date,
                                    unit: .month
                                ),
                                y: .value(
                                    "Net worth",
                                    worth
                                )
                            )
                            .foregroundStyle(
                                SaveUpStyle.accent
                            )
                            .lineStyle(
                                StrokeStyle(lineWidth: 3)
                            )
                            .symbol(.circle)
                        }
                    }
                }
                .frame(height: 230)
            }
        }
        .financeCard()
    }

    // MARK: - Savings Rate Chart

    private var savingsRateChart: some View {

        VStack(alignment: .leading, spacing: 14) {

            Text("Savings rate trend")
                .font(.headline)

            Chart {

                ForEach(monthlyData) { item in

                    if item.income > 0 {

                        LineMark(
                            x: .value(
                                "Month",
                                item.date,
                                unit: .month
                            ),
                            y: .value(
                                "Savings rate",
                                item.savingsRate * 100
                            )
                        )
                        .foregroundStyle(
                            SaveUpStyle.accent
                        )
                        .symbol(.circle)
                    }
                }
            }
            .chartYAxis {

                AxisMarks { value in

                    AxisGridLine()

                    AxisValueLabel {

                        if let number = value.as(Double.self) {

                            Text(
                                "\(Int(number))%"
                            )
                        }
                    }
                }
            }
            .frame(height: 210)
        }
        .financeCard()
    }

    // MARK: - Spending

    private var spendingSection: some View {

        VStack(alignment: .leading, spacing: 20) {

            LazyVGrid(
                columns: [
                    GridItem(.flexible()),
                    GridItem(.flexible())
                ],
                spacing: 12
            ) {

                metricCard(
                    title: "Total spending",
                    value: money(totalExpenses),
                    icon: "creditcard",
                    color: SaveUpStyle.expense
                )

                metricCard(
                    title: "Daily average",
                    value: money(averageDailySpending),
                    icon: "calendar",
                    color: SaveUpStyle.warning
                )
            }

            if positiveCategories.isEmpty {

                FinanceEmptyState(
                    icon: "chart.pie",
                    title: "No spending data",
                    message: "Record expenses to see your spending breakdown."
                )

            } else {

                VStack(alignment: .leading, spacing: 16) {

                    Text("Spending by category")
                        .font(.headline)

                    Chart(positiveCategories) { item in

                        SectorMark(
                            angle: .value(
                                "Amount",
                                item.amount
                            ),
                            innerRadius: .ratio(0.65),
                            angularInset: 2
                        )
                        .foregroundStyle(
                            by: .value(
                                "Category",
                                item.name
                            )
                        )
                        .cornerRadius(5)
                    }
                    .frame(height: 280)

                    Text("Chart includes categories with positive net spending after refunds.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .financeCard()

                categoryBreakdown
            }

            monthlySpendingChart
        }
    }

    // MARK: - Category Breakdown

    private var categoryBreakdown: some View {

        VStack(alignment: .leading, spacing: 18) {

            Text("Category breakdown")
                .font(.headline)

            ForEach(categoryData) { item in

                VStack(alignment: .leading, spacing: 8) {

                    HStack {

                        Text(item.name)
                            .font(.subheadline.weight(.medium))

                        Spacer()

                        Text(money(item.amount))
                            .font(.subheadline.weight(.semibold))
                    }

                    if item.amount > 0,
                       positiveCategoryTotal > 0 {

                        let percentage =
                            item.amount
                            / positiveCategoryTotal

                        ProgressView(
                            value: min(1, percentage)
                        )
                        .tint(SaveUpStyle.accent)

                        Text(
                            percentage.formatted(
                                .percent.precision(
                                    .fractionLength(1)
                                )
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }

                if item.id != categoryData.last?.id {
                    Divider()
                }
            }
        }
        .financeCard()
    }

    // MARK: - Monthly Spending

    private var monthlySpendingChart: some View {

        VStack(alignment: .leading, spacing: 14) {

            Text("Monthly spending")
                .font(.headline)

            Chart(monthlyData) { item in

                BarMark(
                    x: .value(
                        "Month",
                        item.date,
                        unit: .month
                    ),
                    y: .value(
                        "Expenses",
                        item.expenses
                    )
                )
                .foregroundStyle(
                    SaveUpStyle.expense.opacity(0.8)
                )
                .cornerRadius(5)
            }
            .frame(height: 240)
        }
        .financeCard()
    }

    // MARK: - Month Comparison

    private func monthData(
        for date: Date
    ) -> InsightsMonth? {

        guard let summary = store.monthlySummary(
            for: date
        ) else { return nil }

        let month = calendar.dateInterval(
            of: .month,
            for: date
        )?.start ?? date

        return InsightsMonth(
            date: month,
            income: NSDecimalNumber(
                decimal: summary.income
            ).doubleValue,
            expenses: NSDecimalNumber(
                decimal: summary.expenses
            ).doubleValue,
            net: NSDecimalNumber(
                decimal: summary.netCashFlow
            ).doubleValue,
            netWorth: nil
        )
    }

    private var comparisonData: [InsightsMonth] {

        let dates = [
            comparisonMonth1,
            comparisonMonth2,
            comparisonMonth3
        ]

        var result: [InsightsMonth] = []

        for date in dates {

            if let item = monthData(for: date),
               !result.contains(
                    where: { $0.date == item.date }
               ) {

                result.append(item)
            }
        }

        return result
    }

    private var comparisonSection: some View {

        VStack(alignment: .leading, spacing: 20) {

            VStack(alignment: .leading, spacing: 14) {

                Text("Compare any three months")
                    .font(.headline)

                Text("Choose any month and year independently.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                DatePicker(
                    "Month 1",
                    selection: $comparisonMonth1,
                    in: ...Date(),
                    displayedComponents: .date
                )

                DatePicker(
                    "Month 2",
                    selection: $comparisonMonth2,
                    in: ...Date(),
                    displayedComponents: .date
                )

                DatePicker(
                    "Month 3",
                    selection: $comparisonMonth3,
                    in: ...Date(),
                    displayedComponents: .date
                )

                Button("Use latest three months") {

                    comparisonMonth1 = Date()

                    comparisonMonth2 = calendar.date(
                        byAdding: .month,
                        value: -1,
                        to: Date()
                    ) ?? Date()

                    comparisonMonth3 = calendar.date(
                        byAdding: .month,
                        value: -2,
                        to: Date()
                    ) ?? Date()
                }
                .font(.subheadline)
                .tint(SaveUpStyle.accent)

                if comparisonData.count < 3 {

                    Text("Choose three different months with available exchange rates.")
                        .font(.caption)
                        .foregroundStyle(SaveUpStyle.warning)
                }
            }
            .financeCard()

            VStack(alignment: .leading, spacing: 14) {

                Text("Monthly comparison")
                    .font(.headline)

                Chart {

                    ForEach(comparisonData) { item in

                        let label = item.date.formatted(
                            .dateTime.month(.abbreviated)
                                .year(.twoDigits)
                        )

                        BarMark(
                            x: .value("Month", label),
                            y: .value("Amount", item.income)
                        )
                        .foregroundStyle(
                            by: .value("Type", "Income")
                        )
                        .position(
                            by: .value("Type", "Income")
                        )

                        BarMark(
                            x: .value("Month", label),
                            y: .value("Amount", item.expenses)
                        )
                        .foregroundStyle(
                            by: .value("Type", "Expenses")
                        )
                        .position(
                            by: .value("Type", "Expenses")
                        )

                        BarMark(
                            x: .value("Month", label),
                            y: .value("Amount", item.net)
                        )
                        .foregroundStyle(
                            by: .value("Type", "Savings")
                        )
                        .position(
                            by: .value("Type", "Savings")
                        )
                    }
                }
                .chartForegroundStyleScale([
                    "Income": SaveUpStyle.income,
                    "Expenses": SaveUpStyle.expense,
                    "Savings": Color.blue
                ])
                .frame(height: 280)
            }
            .financeCard()

            ForEach(comparisonData) { item in

                VStack(alignment: .leading, spacing: 12) {

                    Text(
                        item.date.formatted(
                            .dateTime.month(.wide).year()
                        )
                    )
                    .font(.headline)

                    Divider()

                    LabeledContent(
                        "Income",
                        value: money(item.income)
                    )

                    LabeledContent(
                        "Expenses",
                        value: money(item.expenses)
                    )

                    LabeledContent(
                        "Net savings",
                        value: money(item.net)
                    )

                    LabeledContent(
                        "Savings rate",
                        value: item.income > 0
                        ? item.savingsRate.formatted(
                            .percent.precision(
                                .fractionLength(1)
                            )
                        )
                        : "N/A"
                    )

                    if calendar.isDate(
                        item.date,
                        equalTo: Date(),
                        toGranularity: .month
                    ) {

                        Text("Current month is incomplete.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .financeCard()
            }

            if let first = comparisonData.first {

                ForEach(
                    Array(comparisonData.dropFirst())
                ) { previous in

                    comparisonCard(
                        current: first,
                        previous: previous
                    )
                }
            }
        }
    }

    // MARK: - Comparison Results

    private func comparisonCard(
        current: InsightsMonth,
        previous: InsightsMonth
    ) -> some View {

        VStack(alignment: .leading, spacing: 14) {

            Text(
                current.date.formatted(
                    .dateTime.month(.abbreviated).year()
                )
                + " vs "
                + previous.date.formatted(
                    .dateTime.month(.abbreviated).year()
                )
            )
            .font(.headline)

            comparisonRow(
                title: "Income change",
                current: current.income,
                previous: previous.income,
                lowerIsBetter: false
            )

            comparisonRow(
                title: "Spending change",
                current: current.expenses,
                previous: previous.expenses,
                lowerIsBetter: true
            )

            comparisonRow(
                title: "Savings change",
                current: current.net,
                previous: previous.net,
                lowerIsBetter: false
            )

            if current.income > 0,
               previous.income > 0 {

                let difference =
                    (current.savingsRate
                    - previous.savingsRate) * 100

                LabeledContent(
                    "Savings rate change",
                    value: difference.formatted(
                        .number.precision(
                            .fractionLength(1)
                        )
                    ) + " pp"
                )
            }
        }
        .financeCard()
    }

    private func comparisonRow(
        title: String,
        current: Double,
        previous: Double,
        lowerIsBetter: Bool
    ) -> some View {

        let difference = current - previous

        let favorable = lowerIsBetter
            ? difference < 0
            : difference > 0

        return VStack(alignment: .leading, spacing: 6) {

            HStack {

                Text(title)
                    .font(.subheadline)

                Spacer()

                Text(
                    (difference > 0 ? "+" : "")
                    + money(difference)
                )
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(
                    difference == 0
                    ? Color.secondary
                    : favorable
                    ? SaveUpStyle.income
                    : SaveUpStyle.expense
                )
            }

            if previous > 0 {

                Text(
                    (difference / previous)
                        .formatted(
                            .percent.precision(
                                .fractionLength(1)
                            )
                        )
                )
                .font(.caption)
                .foregroundStyle(.secondary)

            } else {

                Text("Percentage comparison unavailable")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Smart Insights

    private var smartInsights: some View {

        VStack(alignment: .leading, spacing: 12) {

            Text("Smart insights")
                .font(.headline)

            if hasMissingRates {

                FinanceInsightCard(
                    icon: "info.circle",
                    title: "More data required",
                    message: "Complete missing exchange rates before evaluating your financial performance.",
                    color: SaveUpStyle.warning
                )

            } else if selectedTransactions.isEmpty {

                FinanceInsightCard(
                    icon: "chart.bar",
                    title: "Start tracking",
                    message: "Add income and expenses to unlock personalized financial insights.",
                    color: SaveUpStyle.accent
                )

            } else {

                if totalIncome > 0 {

                    FinanceInsightCard(
                        icon: "percent",
                        title: "Your savings performance",
                        message: "Your savings rate for this period is "
                            + savingsRate.formatted(
                                .percent.precision(
                                    .fractionLength(1)
                                )
                            )
                            + ".",
                        color: savingsRate >= 0
                        ? SaveUpStyle.income
                        : SaveUpStyle.expense
                    )
                }

                if let largest = positiveCategories.first {

                    FinanceInsightCard(
                        icon: "chart.pie",
                        title: "Largest spending category",
                        message: largest.name
                            + " accounts for "
                            + money(largest.amount)
                            + " of your net category spending.",
                        color: SaveUpStyle.warning
                    )
                }

                FinanceInsightCard(
                    icon: "calendar",
                    title: "Daily spending",
                    message: "Your average daily net spending is "
                        + money(averageDailySpending)
                        + " during the selected period.",
                    color: SaveUpStyle.accent
                )

                if netSavings < 0 {

                    FinanceInsightCard(
                        icon: "exclamationmark.triangle",
                        title: "Negative cash flow",
                        message: "Expenses exceeded recorded income by "
                            + money(abs(netSavings))
                            + " during this period.",
                        color: SaveUpStyle.expense
                    )
                }
            }
        }
    }

    // MARK: - Monthly Breakdown

    private var monthlyBreakdown: some View {

        VStack(alignment: .leading, spacing: 16) {

            Text("Monthly breakdown")
                .font(.headline)

            ForEach(monthlyData.reversed()) { item in

                VStack(alignment: .leading, spacing: 8) {

                    Text(
                        item.date.formatted(
                            .dateTime.month(.wide).year()
                        )
                    )
                    .font(.subheadline.weight(.semibold))

                    LabeledContent(
                        "Income",
                        value: money(item.income)
                    )

                    LabeledContent(
                        "Expenses",
                        value: money(item.expenses)
                    )

                    LabeledContent {

                        Text(money(item.net))
                            .foregroundStyle(
                                item.net >= 0
                                ? SaveUpStyle.income
                                : SaveUpStyle.expense
                            )

                    } label: {

                        Text("Net savings")
                    }
                }
                .font(.subheadline)

                Divider()
            }
        }
        .financeCard()
    }

    // MARK: - Helpers

    private func metricCard(
        title: String,
        value: String,
        icon: String,
        color: Color
    ) -> some View {

        VStack(alignment: .leading, spacing: 10) {

            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)

            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(value)
                .font(.title3.bold())
                .minimumScaleFactor(0.4)
                .lineLimit(1)
        }
        .frame(
            maxWidth: .infinity,
            alignment: .leading
        )
        .financeCard()
    }

    private func money(
        _ amount: Double
    ) -> String {

        guard amount.isFinite else {
            return "Unavailable"
        }

        return store.money(
            Decimal(amount)
        )
    }
}
