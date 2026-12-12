
import Foundation

// MARK: - Projection Models

struct FinanceProjectionPoint: Identifiable {
    let month: Int
    let date: Date
    let balance: Double
    let contributions: Double
    let interest: Double
    let realValue: Double

    var id: Int { month }
}

struct FinanceProjectionResult {
    let initialAmount: Double
    let totalContributions: Double
    let grossInterest: Double
    let totalTax: Double
    let netInterest: Double
    let finalBalance: Double
    let inflationAdjustedBalance: Double
    let points: [FinanceProjectionPoint]
}

struct GoalEstimate {
    let remainingAmount: Double
    let progress: Double
    let monthsRemaining: Int?
    let estimatedCompletionDate: Date?
    let requiredMonthlyContribution: Double?
}

struct BudgetEstimate {
    let limit: Double
    let spent: Double
    let remaining: Double
    let usagePercentage: Double
    let remainingDays: Int
    let dailyAllowance: Double
    let projectedSpending: Double
    let isOverBudget: Bool
}

struct FinancialComparison {
    let current: Double
    let previous: Double
    let difference: Double
    let percentageChange: Double?
}

// MARK: - Finance Calculator

enum FinanceCalculator {

    private static let calendar = Calendar.current

    static func number(_ value: Decimal) -> Double {
        NSDecimalNumber(decimal: value).doubleValue
    }

    // MARK: - Simple Interest

    static func simpleInterest(
        principal: Double,
        annualRate: Double,
        days: Int,
        taxRate: Double = 0
    ) -> Double {

        guard principal.isFinite,
              annualRate.isFinite,
              taxRate.isFinite,
              principal >= 0,
              annualRate >= 0,
              days >= 0
        else { return 0 }

        let tax = min(max(taxRate, 0), 100) / 100

        let grossInterest =
            principal
            * (annualRate / 100)
            * Double(days) / 365

        return grossInterest * (1 - tax)
    }

    // MARK: - Daily Interest

    static func dailyInterest(
        balance: Double,
        annualRate: Double,
        taxRate: Double = 0
    ) -> Double {

        simpleInterest(
            principal: balance,
            annualRate: annualRate,
            days: 1,
            taxRate: taxRate
        )
    }

    // MARK: - Monthly Interest

    static func monthlyInterest(
        balance: Double,
        annualRate: Double,
        taxRate: Double = 0
    ) -> Double {

        simpleInterest(
            principal: balance,
            annualRate: annualRate,
            days: 30,
            taxRate: taxRate
        )
    }

    // MARK: - Compound Interest

    static func compoundInterest(
        principal: Double,
        annualRate: Double,
        years: Double,
        periodsPerYear: Int,
        taxRate: Double = 0
    ) -> Double {

        guard principal.isFinite,
              annualRate.isFinite,
              years.isFinite,
              taxRate.isFinite,
              principal >= 0,
              annualRate >= 0,
              years >= 0,
              periodsPerYear > 0
        else { return 0 }

        let tax = min(max(taxRate, 0), 100) / 100

        let rate =
            annualRate / 100
            / Double(periodsPerYear)
            * (1 - tax)

        return principal * pow(
            1 + rate,
            Double(periodsPerYear) * years
        )
    }

    // MARK: - Inflation

    static func realValue(
        nominalAmount: Double,
        annualInflation: Double,
        months: Int
    ) -> Double {

        guard nominalAmount.isFinite,
              annualInflation.isFinite,
              annualInflation > -100,
              months >= 0
        else { return nominalAmount }

        let inflationFactor = pow(
            1 + annualInflation / 100,
            Double(months) / 12
        )

        return nominalAmount / inflationFactor
    }

    static func realReturn(
        nominalReturn: Double,
        inflation: Double
    ) -> Double {

        guard nominalReturn.isFinite,
              inflation.isFinite,
              inflation > -100
        else { return 0 }

        return (
            (1 + nominalReturn / 100)
            / (1 + inflation / 100)
            - 1
        ) * 100
    }

    // MARK: - Future Wealth Projection

    static func projection(
        scenario: InterestScenario,
        startDate: Date = Date()
    ) -> FinanceProjectionResult {

        let initial = max(
            0, number(scenario.initialAmount)
        )

        let monthlyDeposit = max(
            0, number(scenario.monthlyContribution)
        )

        let annualRate = max(
            0, number(scenario.annualRate)
        ) / 100

        let taxRate = min(
            max(number(scenario.withholdingTax), 0),
            100
        ) / 100

        let inflation = number(
            scenario.inflationRate
        )

        let months = min(
            max(scenario.durationMonths, 0),
            600
        )

        let periods = Double(
            scenario.compounding.periodsPerYear
        )

        let grossPeriodRate =
            annualRate / periods

        let netPeriodRate =
            grossPeriodRate * (1 - taxRate)

        let monthlyRate = pow(
            1 + netPeriodRate,
            periods / 12
        ) - 1

        var balance = initial
        var totalContributions = initial
        var totalGrossInterest = 0.0
        var totalTax = 0.0

        var points: [FinanceProjectionPoint] = [
            FinanceProjectionPoint(
                month: 0,
                date: startDate,
                balance: initial,
                contributions: initial,
                interest: 0,
                realValue: initial
            )
        ]

        if months > 0 {

            for month in 1...months {

                let netInterest =
                    balance * monthlyRate

                let grossInterest: Double

                if taxRate < 1 {
                    grossInterest =
                        netInterest / (1 - taxRate)
                } else {
                    grossInterest =
                        balance * annualRate / 12
                }

                let tax =
                    grossInterest - netInterest

                totalGrossInterest += grossInterest
                totalTax += tax

                balance += netInterest
                balance += monthlyDeposit

                totalContributions += monthlyDeposit

                let date = calendar.date(
                    byAdding: .month,
                    value: month,
                    to: startDate
                ) ?? startDate

                points.append(
                    FinanceProjectionPoint(
                        month: month,
                        date: date,
                        balance: balance,
                        contributions: totalContributions,
                        interest:
                            balance - totalContributions,
                        realValue: realValue(
                            nominalAmount: balance,
                            annualInflation: inflation,
                            months: month
                        )
                    )
                )
            }
        }

        return FinanceProjectionResult(
            initialAmount: initial,
            totalContributions: totalContributions,
            grossInterest: totalGrossInterest,
            totalTax: totalTax,
            netInterest: balance - totalContributions,
            finalBalance: balance,
            inflationAdjustedBalance: realValue(
                nominalAmount: balance,
                annualInflation: inflation,
                months: months
            ),
            points: points
        )
    }

    // MARK: - Savings Rate

    static func savingsRate(
        income: Double,
        expenses: Double
    ) -> Double? {

        guard income.isFinite,
              expenses.isFinite,
              income > 0
        else { return nil }

        return (
            (income - expenses) / income
        ) * 100
    }

    // MARK: - Financial Comparison

    static func compare(
        current: Double,
        previous: Double
    ) -> FinancialComparison {

        let difference = current - previous

        let percentage: Double? =
            previous == 0
            ? nil
            : difference / abs(previous) * 100

        return FinancialComparison(
            current: current,
            previous: previous,
            difference: difference,
            percentageChange: percentage
        )
    }

    // MARK: - Savings Goal

    static func estimateGoal(
        target: Double,
        currentSavings: Double,
        monthlyContribution: Double,
        annualReturn: Double = 0,
        targetDate: Date? = nil,
        referenceDate: Date = Date()
    ) -> GoalEstimate {

        guard target.isFinite,
              currentSavings.isFinite,
              monthlyContribution.isFinite,
              annualReturn.isFinite,
              target > 0
        else {
            return GoalEstimate(
                remainingAmount: 0,
                progress: 0,
                monthsRemaining: nil,
                estimatedCompletionDate: nil,
                requiredMonthlyContribution: nil
            )
        }

        let current = max(0, currentSavings)
        let contribution = max(0, monthlyContribution)

        let remaining = max(
            0, target - current
        )

        let progress = min(
            1, current / target
        )

        let monthlyRate =
            max(0, annualReturn) / 100 / 12

        var balance = current
        var months = 0

        while balance < target && months < 1200 {

            let next =
                balance * (1 + monthlyRate)
                + contribution

            if next <= balance {
                break
            }

            balance = next
            months += 1
        }

        let monthsRemaining: Int? =
            balance >= target ? months : nil

        let completionDate =
            monthsRemaining.flatMap {
                calendar.date(
                    byAdding: .month,
                    value: $0,
                    to: referenceDate
                )
            }

        var required: Double?

        if let targetDate {

            let components =
                calendar.dateComponents(
                    [.month],
                    from: referenceDate,
                    to: targetDate
                )

            let availableMonths =
                components.month ?? 0

            if remaining == 0 {

                required = 0

            } else if availableMonths > 0 {

                let n = Double(availableMonths)

                if monthlyRate == 0 {

                    required = remaining / n

                } else {

                    let factor = pow(
                        1 + monthlyRate, n
                    )

                    required = max(
                        0,
                        (
                            target - current * factor
                        ) * monthlyRate
                        / (factor - 1)
                    )
                }
            }
        }

        return GoalEstimate(
            remainingAmount: remaining,
            progress: progress,
            monthsRemaining: monthsRemaining,
            estimatedCompletionDate: completionDate,
            requiredMonthlyContribution: required
        )
    }

    // MARK: - Budget Analysis

    static func budgetEstimate(
        limit: Double,
        spent: Double,
        referenceDate: Date = Date(),
        period: DateInterval? = nil
    ) -> BudgetEstimate {

        // Days in the budget's own period (week, month, year or custom
        // range) and which day of that period `referenceDate` is.
        let daysInMonth: Int
        let currentDay: Int

        if let period {
            let start = calendar.startOfDay(for: period.start)
            let end = calendar.startOfDay(for: period.end)
            let total = calendar.dateComponents([.day], from: start, to: end).day ?? 1
            let elapsed = calendar.dateComponents(
                [.day],
                from: start,
                to: calendar.startOfDay(for: referenceDate)
            ).day ?? 0
            daysInMonth = max(1, total)
            currentDay = min(daysInMonth, max(1, elapsed + 1))
        } else {
            daysInMonth = calendar.range(
                of: .day,
                in: .month,
                for: referenceDate
            )?.count ?? 30

            currentDay = calendar.component(
                .day,
                from: referenceDate
            )
        }

        let remainingDays = max(
            1,
            daysInMonth - currentDay + 1
        )

        let remaining = limit - spent

        let dailyAllowance = max(
            0,
            remaining / Double(remainingDays)
        )

        let usage = limit > 0
            ? spent / limit * 100
            : 0

        let projectedSpending =
            spent / Double(max(1, currentDay))
            * Double(daysInMonth)

        return BudgetEstimate(
            limit: limit,
            spent: spent,
            remaining: remaining,
            usagePercentage: usage,
            remainingDays: remainingDays,
            dailyAllowance: dailyAllowance,
            projectedSpending: projectedSpending,
            isOverBudget: spent > limit
        )
    }

    // MARK: - Emergency Fund

    static func emergencyFundMonths(
        savings: Double,
        monthlyEssentialExpenses: Double
    ) -> Double? {

        guard monthlyEssentialExpenses > 0
        else { return nil }

        return max(0, savings)
            / monthlyEssentialExpenses
    }

    // MARK: - Loan Payment

    static func monthlyLoanPayment(
        principal: Double,
        annualRate: Double,
        months: Int
    ) -> Double {

        guard principal.isFinite,
              annualRate.isFinite,
              principal > 0,
              annualRate >= 0,
              months > 0
        else { return 0 }

        let rate = annualRate / 100 / 12

        if rate == 0 {
            return principal / Double(months)
        }

        let factor = pow(
            1 + rate,
            Double(months)
        )

        return principal
            * rate
            * factor
            / (factor - 1)
    }

    // MARK: - Subscription Costs

    static func annualRecurringCost(
        amount: Double,
        frequency: RecurrenceRule
    ) -> Double {

        switch frequency {
        case .once:
            return amount
        case .daily:
            return amount * 365
        case .weekly:
            return amount * 52
        case .biweekly:
            return amount * 26
        case .monthly:
            return amount * 12
        case .quarterly:
            return amount * 4
        case .yearly:
            return amount
        }
    }

    static func monthlyRecurringCost(
        amount: Double,
        frequency: RecurrenceRule
    ) -> Double {

        annualRecurringCost(
            amount: amount,
            frequency: frequency
        ) / 12
    }

    // MARK: - Financial Health

    static func debtToIncomeRatio(
        monthlyDebtPayments: Double,
        monthlyIncome: Double
    ) -> Double? {

        guard monthlyIncome > 0
        else { return nil }

        return monthlyDebtPayments
            / monthlyIncome * 100
    }

    // MARK: - Average Spending

    static func averageDailySpending(
        totalExpenses: Double,
        numberOfDays: Int
    ) -> Double {

        guard numberOfDays > 0
        else { return 0 }

        return totalExpenses
            / Double(numberOfDays)
    }
}

