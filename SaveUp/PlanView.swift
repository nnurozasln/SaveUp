
import SwiftUI
import Charts

// MARK: - Plan

struct PlanView: View {
    @EnvironmentObject private var store: FinanceStore
    @EnvironmentObject private var tour: TourController

    @State private var selectedTab = 0
    @State private var showGoal = false
    @State private var showBudget = false
    @State private var showDebtEditor = false
    @State private var editingGoal: SavingsGoal?
    @State private var editingBudget: FinanceBudget?
    @State private var editingDebt: FinanceDebt?
    @State private var contributingGoal: SavingsGoal?
    @State private var withdrawingGoal: SavingsGoal?
    @State private var historyGoal: SavingsGoal?
    @State private var payingDebt: FinanceDebt?
    @State private var budgetToDelete: FinanceBudget?
    @State private var showDeleteBudget = false
    @State private var debtToRemove: FinanceDebt?
    @State private var showRemoveDebt = false

    var body: some View {
        ScrollViewReader { scrollProxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Picker("Planning", selection: $selectedTab) {
                    Text("Goals").tag(0)
                    Text("Budgets").tag(1)
                    Text("Tools").tag(2)
                }
                .pickerStyle(.segmented)
                .tourAnchor("plan.segments")

                switch selectedTab {
                case 0:
                    goalsSection
                case 1:
                    budgetsSection
                default:
                    toolsSection
                }
            }
            .padding(20)
        }
        .tourScrolls(scrollProxy, tour: tour, tab: 2)
        }
        // The tour opens the Goals, Budgets or Tools tab it talks about.
        .onChange(of: tour.index) { _, _ in
            if let step = tour.current, step.tab == 2, let planTab = step.planTab {
                selectedTab = planTab
            }
        }
        .background(SaveUpStyle.pageBackground)
        .navigationTitle("Plan")
        .sheet(isPresented: $showGoal) {
            PlanGoalEditor()
                .environmentObject(store)
        }
        .sheet(isPresented: $showBudget) {
            PlanBudgetEditor()
                .environmentObject(store)
        }
        .sheet(item: $editingGoal) { goal in
            PlanGoalEditor(goal: goal)
                .environmentObject(store)
        }
        .sheet(item: $editingBudget) { budget in
            PlanBudgetEditor(budget: budget)
                .environmentObject(store)
        }
        .sheet(isPresented: $showDebtEditor) {
            PlanDebtEditor()
                .environmentObject(store)
        }
        .sheet(item: $editingDebt) { debt in
            PlanDebtEditor(debt: debt)
                .environmentObject(store)
        }
        .sheet(item: $payingDebt) { debt in
            PlanDebtPaymentView(debt: debt)
                .environmentObject(store)
        }
        .sheet(item: $contributingGoal) { goal in
            PlanContributionView(goal: goal)
                .environmentObject(store)
        }
        .sheet(item: $withdrawingGoal) { goal in
            PlanWithdrawalView(goal: goal)
                .environmentObject(store)
        }
        .sheet(item: $historyGoal) { goal in
            PlanGoalHistoryView(goal: goal)
                .environmentObject(store)
        }
        .confirmationDialog(
            "Delete budget?",
            isPresented: $showDeleteBudget,
            titleVisibility: .visible
        ) {
            Button("Delete budget", role: .destructive) {
                if let budgetToDelete {
                    store.deleteBudget(budgetToDelete.id)
                }
                budgetToDelete = nil
            }

            Button("Cancel", role: .cancel) {
                budgetToDelete = nil
            }
        } message: {
            Text("This budget will be permanently removed.")
        }
        .confirmationDialog(
            "Stop tracking this debt?",
            isPresented: $showRemoveDebt,
            titleVisibility: .visible
        ) {
            Button("Remove tracking", role: .destructive) {
                if let debtToRemove {
                    store.deleteDebt(debtToRemove.id)
                }
                debtToRemove = nil
            }

            Button("Cancel", role: .cancel) {
                debtToRemove = nil
            }
        } message: {
            Text("The debt plan is removed. Recorded payments and accounts stay in your history.")
        }
    }

    // MARK: - Goals

    private var goalsSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            FinanceSectionHeader(
                title: "Savings goals",
                subtitle: "Build the future you want"
            )

            Button {
                showGoal = true
            } label: {
                Label("Create new goal", systemImage: "plus")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(16)
                    .foregroundStyle(.white)
                    .background(SaveUpStyle.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .tourAnchor("plan.addGoal")

            let goals = store.goals.filter { !$0.isArchived }

            if goals.isEmpty {
                FinanceEmptyState(
                    icon: "target",
                    title: "Your future starts here",
                    message: "Create a goal for anything important to you.",
                    actionTitle: "Create goal"
                ) {
                    showGoal = true
                }
            }

            ForEach(goals) { goal in
                goalCard(goal)
            }

            let archived = store.goals.filter { $0.isArchived }

            if !archived.isEmpty {
                DisclosureGroup("Archived goals") {
                    ForEach(archived) { goal in
                        HStack {
                            Text(goal.name)
                            Spacer()

                            Button("Restore") {
                                var restored = goal
                                restored.isArchived = false
                                store.updateGoal(restored)
                            }
                        }
                        .padding(.vertical, 8)
                    }
                }
                .financeCard()
            }

            debtSection
        }
    }

    private var debtSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            FinanceSectionHeader(
                title: "Debt payoff",
                subtitle: "Track your balance and monthly payments"
            )

            Button {
                showDebtEditor = true
            } label: {
                Label("Track a debt", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(14)
                    .foregroundStyle(.white)
                    .background(SaveUpStyle.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .tourAnchor("plan.addDebt")

            let debts = store.debts.filter {
                guard let accountID = $0.accountID,
                      let account = store.account(accountID) else { return false }
                return account.kind.isLiability && !account.isArchived
            }

            if debts.isEmpty {
                Text("Add a credit card or debt to start tracking payments.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(debts) { debt in
                    debtCard(debt)
                }
            }
        }
        .padding(.top, 18)
    }

    private func debtCard(_ debt: FinanceDebt) -> some View {
        let remaining = store.debtRemainingAmount(debt)
        let paidThisMonth = store.debtPayments(debt)
        let progress = store.debtProgress(debt)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(debt.name)
                        .font(.headline)
                    Text("Remaining debt")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Menu {
                    Button {
                        editingDebt = debt
                    } label: {
                        Label("Edit monthly target", systemImage: "pencil")
                    }

                    Button(role: .destructive) {
                        debtToRemove = debt
                        showRemoveDebt = true
                    } label: {
                        Label("Remove tracking", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            }

            Text(store.money(remaining, currency: debt.currency))
                .font(.system(size: 28, weight: .bold))
                .monospacedDigit()

            ProgressView(value: progress)
                .tint(SaveUpStyle.income)

            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Paid this month")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(store.money(paidThisMonth, currency: debt.currency))
                        .font(.subheadline.weight(.semibold))
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text("Monthly target")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(store.money(debt.monthlyPayment, currency: debt.currency))
                        .font(.subheadline.weight(.semibold))
                }
            }

            Button {
                payingDebt = debt
            } label: {
                Label("Record payment", systemImage: "arrow.down.to.line")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
            }
            .buttonStyle(.bordered)
            .tint(SaveUpStyle.accent)
            .disabled(remaining <= 0)
        }
        .padding(16)
        .background(SaveUpStyle.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private func goalCard(_ goal: SavingsGoal) -> some View {
        let saved = store.goalBalance(goal.id)
        let remaining = max(Decimal.zero, goal.targetAmount - saved)

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: goal.icon)
                    .font(.title2)
                    .foregroundStyle(SaveUpStyle.accent)
                    .frame(width: 48, height: 48)
                    .background(SaveUpStyle.accent.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                VStack(alignment: .leading, spacing: 4) {
                    Text(goal.name)
                        .font(.headline)

                    if let date = goal.targetDate {
                        Text(date.formatted(.dateTime.month().year()))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                Menu {
                    Button {
                        editingGoal = goal
                    } label: {
                        Label("Edit goal", systemImage: "pencil")
                    }

                    Button {
                        contributingGoal = goal
                    } label: {
                        Label("Add savings", systemImage: "plus.circle")
                    }

                    Button {
                        historyGoal = goal
                    } label: {
                        Label(
                            "Savings history",
                            systemImage: "clock.arrow.circlepath"
                        )
                    }

                    Button {
                        withdrawingGoal = goal
                    } label: {
                        Label("Withdraw savings", systemImage: "minus.circle")
                    }
                    .disabled(saved <= 0)

                    Button(role: .destructive) {
                        var archived = goal
                        archived.isArchived = true
                        store.updateGoal(archived)
                    } label: {
                        Label("Archive goal", systemImage: "archivebox")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title2)
                }
            }

            Text(store.money(saved, currency: goal.currency))
                .font(.system(size: 30, weight: .bold))
                .minimumScaleFactor(0.5)
                .lineLimit(1)

            Text("Target: " + store.money(goal.targetAmount, currency: goal.currency))
                .font(.caption)
                .foregroundStyle(.secondary)

            if !store.preferences.hideBalances {
                ProgressView(value: store.goalProgress(goal))
                    .tint(SaveUpStyle.accent)

                Text(
                    store.goalProgress(goal)
                        .formatted(.percent.precision(.fractionLength(1)))
                    + " completed"
                )
                .font(.caption)
                .foregroundStyle(SaveUpStyle.accent)
            }

            Divider()

            LabeledContent(
                "Remaining",
                value: store.money(remaining, currency: goal.currency)
            )

            LabeledContent(
                "Monthly contribution",
                value: store.money(goal.monthlyContribution, currency: goal.currency)
            )

            if let date = goal.targetDate, date > Date() {
                let months = max(
                    1,
                    Calendar.current.dateComponents(
                        [.month],
                        from: Date(),
                        to: date
                    ).month ?? 1
                )

                LabeledContent(
                    "Required per month",
                    value: store.money(
                        remaining / Decimal(months),
                        currency: goal.currency
                    )
                )
            }

            if goal.monthlyContribution > 0,
               remaining > 0,
               !store.preferences.hideBalances {

                let months = ceil(
                    NSDecimalNumber(
                        decimal: remaining / goal.monthlyContribution
                    ).doubleValue
                )

                if months.isFinite,
                   months <= 1200,
                   let completion = Calendar.current.date(
                       byAdding: .month,
                       value: Int(months),
                       to: Date()
                   ) {
                    LabeledContent(
                        "Estimated completion",
                        value: completion.formatted(.dateTime.month().year())
                    )
                }
            }

            if remaining == 0 {
                Label("Goal achieved!", systemImage: "checkmark.seal.fill")
                    .font(.headline)
                    .foregroundStyle(SaveUpStyle.income)
            }

            Button {
                contributingGoal = goal
            } label: {
                Label("Add savings", systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(14)
                    .foregroundStyle(.white)
                    .background(SaveUpStyle.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            HStack {
                Button {
                    withdrawingGoal = goal
                } label: {
                    Label("Withdraw", systemImage: "minus.circle")
                        .frame(maxWidth: .infinity)
                }
                .disabled(saved <= 0)

                Button {
                    historyGoal = goal
                } label: {
                    Label("History", systemImage: "clock")
                        .frame(maxWidth: .infinity)
                }
            }
            .font(.subheadline)
            .buttonStyle(.bordered)
            .tint(SaveUpStyle.accent)
        }
        .financeCard()
    }

    // MARK: - Budgets

    private var budgetsSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            FinanceSectionHeader(
                title: "Budgets",
                subtitle: "Give every amount a purpose"
            )

            Button {
                showBudget = true
            } label: {
                Label("Create budget", systemImage: "plus")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(16)
                    .foregroundStyle(.white)
                    .background(SaveUpStyle.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .tourAnchor("plan.addBudget")

            let budgets = store.budgets.filter { !$0.isArchived }

            if budgets.isEmpty {
                FinanceEmptyState(
                    icon: "wallet.pass",
                    title: "No budgets yet",
                    message: "Set spending limits for your accounts or categories.",
                    actionTitle: "Create budget"
                ) {
                    showBudget = true
                }
            }

            ForEach(budgets) { budget in
                budgetCard(budget)
            }

            let archived = store.budgets.filter { $0.isArchived }

            if !archived.isEmpty {
                DisclosureGroup("Archived budgets") {
                    ForEach(archived) { budget in
                        HStack {
                            Text(budget.name)
                            Spacer()

                            Button("Restore") {
                                var restored = budget
                                restored.isArchived = false
                                store.updateBudget(restored)
                            }
                        }
                        .padding(.vertical, 8)
                    }
                }
                .financeCard()
            }
        }
    }

    private func budgetCard(_ budget: FinanceBudget) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(budget.name)
                        .font(.headline)

                    Text(budget.period.rawValue.capitalized)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Menu {
                    Button {
                        editingBudget = budget
                    } label: {
                        Label("Edit budget", systemImage: "pencil")
                    }

                    Button {
                        var archived = budget
                        archived.isArchived = true
                        store.updateBudget(archived)
                    } label: {
                        Label("Archive budget", systemImage: "archivebox")
                    }

                    Button(role: .destructive) {
                        budgetToDelete = budget
                        showDeleteBudget = true
                    } label: {
                        Label("Delete budget", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title2)
                }
            }

            if let spent = store.budgetSpent(budget) {
                let remaining = budget.limit - spent

                let progress = budget.limit > 0
                    ? NSDecimalNumber(decimal: spent / budget.limit).doubleValue
                    : 0

                Text(store.money(spent, currency: budget.currency))
                    .font(.system(size: 28, weight: .bold))

                Text("of " + store.money(budget.limit, currency: budget.currency))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if !store.preferences.hideBalances {
                    ProgressView(value: min(1, max(0, progress)))
                        .tint(
                            progress >= 1
                            ? SaveUpStyle.expense
                            : progress >= 0.8
                            ? SaveUpStyle.warning
                            : SaveUpStyle.income
                        )
                }

                LabeledContent(
                    remaining >= 0 ? "Remaining" : "Over budget",
                    value: store.money(abs(remaining), currency: budget.currency)
                )

                if budget.period == .monthly,
                   let interval = Calendar.current.dateInterval(
                       of: .month,
                       for: Date()
                   ) {
                    let days = max(
                        1,
                        Calendar.current.dateComponents(
                            [.day],
                            from: Calendar.current.startOfDay(for: Date()),
                            to: interval.end
                        ).day ?? 1
                    )

                    Divider()

                    LabeledContent(
                        "Daily allowance",
                        value: store.money(
                            max(0, remaining) / Decimal(days),
                            currency: budget.currency
                        )
                    )

                    Text("\(days) days remaining")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("Missing exchange rates or invalid budget dates.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .financeCard()
    }

    // MARK: - Tools

    private var toolsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            FinanceSectionHeader(
                title: "Financial tools",
                subtitle: "Make informed financial decisions"
            )

            NavigationLink {
                PlanInterestSimulator()
            } label: {
                toolRow(
                    title: "Interest simulator",
                    subtitle: "Compound interest and future savings",
                    icon: "chart.line.uptrend.xyaxis"
                )
            }
            .tourAnchor("plan.tools")

            NavigationLink {
                PlanLoanCalculator()
            } label: {
                toolRow(
                    title: "Loan calculator",
                    subtitle: "Monthly installments and interest",
                    icon: "creditcard"
                )
            }

            NavigationLink {
                PlanEmergencyFund()
            } label: {
                toolRow(
                    title: "Emergency fund",
                    subtitle: "Calculate your financial safety net",
                    icon: "shield.checkered"
                )
            }
        }
        .buttonStyle(.plain)
    }

    private func toolRow(
        title: String,
        subtitle: String,
        icon: String
    ) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(SaveUpStyle.accent)
                .frame(width: 48, height: 48)
                .background(SaveUpStyle.accent.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 14))

            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.headline)

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .foregroundStyle(.primary)
        .financeCard()
    }
}

// MARK: - Debt Setup

private struct PlanDebtEditor: View {
    @EnvironmentObject private var store: FinanceStore
    @Environment(\.dismiss) private var dismiss

    private let original: FinanceDebt?

    @State private var name: String
    @State private var selectedAccountID: UUID?
    @State private var startingBalanceText: String
    @State private var monthlyTargetText: String

    init(debt: FinanceDebt? = nil) {
        original = debt
        _name = State(initialValue: debt?.name ?? "Credit card")
        _selectedAccountID = State(initialValue: debt?.accountID)
        _startingBalanceText = State(
            initialValue: debt.map { Self.editableText($0.originalAmount) } ?? ""
        )
        _monthlyTargetText = State(
            initialValue: debt.map { Self.editableText($0.monthlyPayment) } ?? ""
        )
    }

    // Shows a stored amount with the device's decimal mark, so parseAmount
    // reads it back correctly (e.g. "1500,5" instead of "1500.5" in Turkish).
    private static func editableText(_ value: Decimal) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 6
        return formatter.string(from: NSDecimalNumber(decimal: value)) ?? ""
    }

    private var liabilityAccounts: [FinanceAccount] {
        let trackedIDs = Set(store.debts.compactMap(\.accountID))
        return store.accounts.filter {
            !$0.isArchived
            && $0.kind.isLiability
            && !trackedIDs.contains($0.id)
        }
    }

    private var selectedAccount: FinanceAccount? {
        selectedAccountID.flatMap { store.account($0) }
    }

    private var currency: String {
        selectedAccount?.currency ?? store.preferences.baseCurrency
    }

    private var startingBalance: Decimal {
        parseAmount(startingBalanceText)
    }

    private var monthlyTarget: Decimal {
        parseAmount(monthlyTargetText)
    }

    private var existingBalance: Decimal {
        guard let selectedAccountID else { return 0 }
        return max(0, -store.balance(for: selectedAccountID))
    }

    private var canSave: Bool {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              monthlyTarget >= 0 else { return false }

        if original != nil { return true }
        return selectedAccountID == nil ? startingBalance > 0 : existingBalance > 0
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Debt") {
                    TextField("Name", text: $name)

                    if let original {
                        Text("Remaining balance: \(store.money(store.debtRemainingAmount(original), currency: original.currency))")
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("Card or debt account", selection: $selectedAccountID) {
                            Text("Create one automatically")
                                .tag(nil as UUID?)
                            ForEach(liabilityAccounts) { account in
                                Text(account.name).tag(Optional(account.id))
                            }
                        }

                        if selectedAccountID == nil {
                            HStack {
                                Text("Current balance owed")
                                Spacer()
                                Text(currency)
                                    .foregroundStyle(.secondary)
                                TextField("0", text: $startingBalanceText)
                                    .keyboardType(.decimalPad)
                                    .multilineTextAlignment(.trailing)
                                    .frame(maxWidth: 150)
                            }
                            Text("SaveUp creates a linked card account so recorded payments reduce this debt.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else if let selectedAccount {
                            LabeledContent(
                                "Current balance owed",
                                value: store.money(existingBalance, currency: selectedAccount.currency)
                            )
                        }
                    }
                }

                Section("Monthly payment plan") {
                    HStack {
                        Text("Target per month")
                        Spacer()
                        Text(currency)
                            .foregroundStyle(.secondary)
                        TextField("0", text: $monthlyTargetText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 150)
                    }
                    Text("You can change this target later. Payments are recorded only when you enter them.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(original == nil ? "Track a debt" : "Edit debt plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!canSave)
                }
            }
        }
    }

    private func save() {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)

        if var debt = original {
            debt.name = cleanName
            debt.monthlyPayment = monthlyTarget
            store.updateDebt(debt)
            dismiss()
            return
        }

        let accountID: UUID
        let amount: Decimal

        if let selectedAccount {
            accountID = selectedAccount.id
            amount = existingBalance
        } else {
            amount = startingBalance
            let account = FinanceAccount(
                name: cleanName,
                kind: .creditCard,
                currency: currency,
                openingBalance: -amount,
                openingDate: Date(),
                notes: "SaveUp debt tracker"
            )
            store.addAccount(account)
            accountID = account.id
        }

        store.addDebt(
            FinanceDebt(
                name: cleanName,
                accountID: accountID,
                currency: currency,
                originalAmount: amount,
                monthlyPayment: monthlyTarget
            )
        )
        dismiss()
    }

    private func parseAmount(_ text: String) -> Decimal {
        SaveUpAmountParser.parse(text)
    }
}

// MARK: - Record Debt Payment

private struct PlanDebtPaymentView: View {
    @EnvironmentObject private var store: FinanceStore
    @Environment(\.dismiss) private var dismiss

    let debt: FinanceDebt

    @State private var amountText = ""
    @State private var sourceAccountID: UUID?
    @State private var date = Date()
    @State private var notes = ""
    @State private var showError = false

    private var debtAccountID: UUID? { debt.accountID }

    private var remaining: Decimal {
        store.debtRemainingAmount(debt)
    }

    private var paymentAccounts: [FinanceAccount] {
        store.accounts.filter {
            !$0.isArchived
            && !$0.kind.isLiability
            && $0.currency == debt.currency
        }
    }

    private var amount: Decimal {
        SaveUpAmountParser.parse(amountText)
    }

    private var canSave: Bool {
        amount > 0
        && amount <= remaining
        && sourceAccountID != nil
        && debtAccountID != nil
        && date <= Date()
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Debt payment") {
                    LabeledContent(
                        "Remaining debt",
                        value: store.money(remaining, currency: debt.currency)
                    )

                    if paymentAccounts.isEmpty {
                        Text("Add a bank or cash account in Settings → Accounts using the same currency before recording a payment.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    HStack {
                        Text(debt.currency)
                            .foregroundStyle(.secondary)
                        TextField("Payment amount", text: $amountText)
                            .keyboardType(.decimalPad)
                    }

                    Picker("Pay from", selection: $sourceAccountID) {
                        Text("Select account").tag(nil as UUID?)
                        ForEach(paymentAccounts) { account in
                            Text(account.name).tag(Optional(account.id))
                        }
                    }

                    DatePicker(
                        "Payment date",
                        selection: $date,
                        in: ...Date(),
                        displayedComponents: .date
                    )

                    TextField("Notes (optional)", text: $notes, axis: .vertical)
                }

                Section {
                    Text("This is recorded as a transfer to the card, so card purchases are not counted as expenses twice.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Record payment")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if sourceAccountID == nil {
                    sourceAccountID = paymentAccounts.first?.id
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { savePayment() }
                        .disabled(!canSave)
                }
            }
            .alert("Unable to save payment", isPresented: $showError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Check the amount and select an account in the debt currency.")
            }
        }
    }

    private func savePayment() {
        guard canSave,
              let sourceAccountID,
              let debtAccountID else { return }

        let transaction = FinanceTransaction(
            name: "Credit card payment: \(debt.name)",
            amount: amount,
            kind: .transfer,
            currency: debt.currency,
            accountID: sourceAccountID,
            destinationAccountID: debtAccountID,
            destinationAmount: amount,
            exchangeRate: 1,
            date: date,
            notes: notes
        )

        if store.addTransaction(transaction) {
            dismiss()
        } else {
            showError = true
        }
    }
}

// MARK: - Savings Source Helpers

private enum PlanSourceMode: String, CaseIterable {
    case newMoney = "New savings"
    case existing = "Existing balance"
    case custom = "Custom source"
}

@MainActor
private func planGoalFundsAccount(
    store: FinanceStore,
    currency: String
) -> UUID {
    if let account = store.accounts.first(where: {
        $0.notes == "SaveUp managed goal funds"
        && $0.currency == currency
        && !$0.isArchived
        && !$0.kind.isLiability
    }) {
        return account.id
    }

    let account = FinanceAccount(
        name: "Goal funds (\(currency))",
        kind: .cash,
        currency: currency,
        openingBalance: 0,
        openingDate: .distantPast,
        notes: "SaveUp managed goal funds"
    )

    store.addAccount(account)
    return account.id
}

private func planSourceNotes(
    source: SavingsSource?,
    notes: String
) -> String {
    guard let source else {
        return notes
    }

    if notes.isEmpty {
        return "Source: \(source.name)"
    }

    return "Source: \(source.name)\n\(notes)"
}

// MARK: - Balance Warning

private struct PlanBalanceWarning: View {
    @EnvironmentObject private var store: FinanceStore

    let available: Decimal
    let amount: Decimal
    let currency: String

    var body: some View {
        if available <= 0 || amount > available {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.title3)
                    .foregroundStyle(.red)

                VStack(alignment: .leading, spacing: 6) {
                    Text(
                        available <= 0
                        ? "No available balance"
                        : "Insufficient available balance"
                    )
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.red)

                    Text(
                        available <= 0
                        ? "This account has no available money to allocate to your goal."
                        : "You don't have enough available money in this account."
                    )
                    .font(.caption)
                    .foregroundStyle(.red)

                    if amount > available {
                        Text(
                            "Additional amount needed: "
                            + store.money(
                                amount - available,
                                currency: currency
                            )
                        )
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.red)
                    }

                    Text(
                        "Choose another account or use New savings if you have received new money."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.red.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }
}

// MARK: - Goal Editor

struct PlanGoalEditor: View {
    @EnvironmentObject private var store: FinanceStore
    @Environment(\.dismiss) private var dismiss

    private let original: SavingsGoal?

    @State private var name = ""
    @State private var icon = "target"
    @State private var currency = "TRY"
    @State private var target: Decimal = 0
    @State private var monthly: Decimal = 0
    @State private var initialSavings: Decimal = 0
    @State private var initialAccountID: UUID?

    @State private var sourceMode: PlanSourceMode = .newMoney
    @State private var selectedSource: SavingsSource?
    @State private var showSources = false

    @State private var hasDate = true
    @State private var notes = ""
    @State private var showError = false

    @State private var targetDate = Calendar.current.date(
        byAdding: .year,
        value: 1,
        to: Date()
    ) ?? Date()

    private let icons = [
        "target",
        "car.fill",
        "house.fill",
        "airplane",
        "graduationcap.fill",
        "laptopcomputer",
        "gift.fill",
        "heart.fill",
        "shield.fill",
        "banknote.fill"
    ]

    init(goal: SavingsGoal? = nil) {
        original = goal
    }

    private var eligibleAccounts: [FinanceAccount] {
        store.accounts.filter {
            !$0.isArchived
            && !$0.kind.isLiability
            && $0.currency == currency
        }
    }

    private var canSave: Bool {
        guard !name.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty,
        target > 0,
        monthly >= 0,
        initialSavings >= 0
        else {
            return false
        }

        if original != nil || initialSavings == 0 {
            return true
        }

        if sourceMode == .custom {
            return selectedSource != nil
        }

        guard let initialAccountID,
              eligibleAccounts.contains(where: {
                  $0.id == initialAccountID
              })
        else {
            return false
        }

        if sourceMode == .existing {
            return store.availableSavings(
                for: initialAccountID
            ) >= initialSavings
        }

        return true
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Goal details") {
                    TextField("Goal name", text: $name)

                    Picker("Icon", selection: $icon) {
                        ForEach(icons, id: \.self) { item in
                            Label(item, systemImage: item)
                                .tag(item)
                        }
                    }

                    Picker("Currency", selection: $currency) {
                        ForEach(
                            Array(
                                Set(store.accounts.map { $0.currency } + [currency])
                            ).sorted(),
                            id: \.self
                        ) { code in
                            Text(code).tag(code)
                        }
                    }
                    .disabled(original != nil)
                }

                Section("Savings plan") {
                    TextField("Target amount", value: $target, format: .number)
                        .keyboardType(.decimalPad)

                    TextField("Monthly contribution", value: $monthly, format: .number)
                        .keyboardType(.decimalPad)

                    Toggle("Set target date", isOn: $hasDate)

                    if hasDate {
                        DatePicker(
                            "Target date",
                            selection: $targetDate,
                            displayedComponents: .date
                        )
                    }
                }

                if original == nil {
                    startingSavingsSection
                }

                Section("Notes") {
                    TextField(
                        "Optional notes",
                        text: $notes,
                        axis: .vertical
                    )
                }
            }
            .navigationTitle(original == nil ? "New goal" : "Edit goal")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                currency = store.preferences.baseCurrency

                if let goal = original {
                    name = goal.name
                    icon = goal.icon
                    currency = goal.currency
                    target = goal.targetAmount
                    monthly = goal.monthlyContribution
                    hasDate = goal.targetDate != nil
                    targetDate = goal.targetDate ?? targetDate
                    notes = goal.notes
                }

                initialAccountID = eligibleAccounts.first?.id
            }
            .onChange(of: currency) { _, _ in
                initialAccountID = sourceMode == .custom
                    ? nil
                    : eligibleAccounts.first?.id
            }
            .onChange(of: sourceMode) { _, mode in
                initialAccountID = mode == .custom
                    ? nil
                    : eligibleAccounts.first?.id
            }
            .sheet(isPresented: $showSources) {
                SavingsSourceView { source in
                    selectedSource = source
                    sourceMode = .custom
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saveGoal()
                    }
                    .disabled(!canSave)
                }
            }
            .alert("Unable to save goal", isPresented: $showError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Check your money source and available balance.")
            }
        }
    }

    private var startingSavingsSection: some View {
        Section("Starting savings") {
            TextField(
                "Already saved",
                value: $initialSavings,
                format: .number
            )
            .keyboardType(.decimalPad)

            if initialSavings > 0 {
                Picker("Money source", selection: $sourceMode) {
                    ForEach(PlanSourceMode.allCases, id: \.self) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }

                if sourceMode == .custom {
                    Button {
                        showSources = true
                    } label: {
                        HStack {
                            Image(systemName: "plus.circle.fill")

                            Text(
                                selectedSource?.name
                                ?? "Choose or create source"
                            )

                            Spacer()
                            Image(systemName: "chevron.right")
                        }
                    }
                    .foregroundStyle(SaveUpStyle.accent)

                    if selectedSource == nil {
                        Label(
                            "Please choose a money source.",
                            systemImage: "exclamationmark.circle.fill"
                        )
                        .font(.caption)
                        .foregroundStyle(.orange)
                    }
                }

                Picker("Account", selection: $initialAccountID) {
                    Text(
                        sourceMode == .custom
                        ? "Directly to goal"
                        : "Select account"
                    )
                    .tag(nil as UUID?)

                    ForEach(eligibleAccounts) { account in
                        Text(account.name)
                            .tag(Optional(account.id))
                    }
                }

                if initialAccountID == nil,
                   sourceMode != .custom {
                    Label(
                        "Please select an account.",
                        systemImage: "exclamationmark.circle.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(.orange)
                }

                if let initialAccountID,
                   sourceMode == .existing {

                    let available = store.availableSavings(
                        for: initialAccountID
                    )

                    LabeledContent(
                        "Available",
                        value: store.money(available, currency: currency)
                    )

                    PlanBalanceWarning(
                        available: available,
                        amount: initialSavings,
                        currency: currency
                    )

                    if available > 0 {
                        Button("Use available balance") {
                            initialSavings = available
                        }
                        .foregroundStyle(SaveUpStyle.accent)
                    }
                }

                Text(
                    sourceMode == .existing
                    ? "Allocate money already recorded."
                    : "Only enter money not already recorded in SaveUp."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }

    private func saveGoal() {
        guard canSave else { return }

        let cleanName = name.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        if var goal = original {
            goal.name = cleanName
            goal.icon = icon
            goal.targetAmount = target
            goal.monthlyContribution = monthly
            goal.targetDate = hasDate ? targetDate : nil
            goal.notes = notes

            store.updateGoal(goal)
            dismiss()
            return
        }

        var fundingAccountID = initialAccountID

        if initialSavings > 0 {
            if sourceMode == .custom,
               fundingAccountID == nil {
                fundingAccountID = planGoalFundsAccount(
                    store: store,
                    currency: currency
                )
            }

            guard let fundingAccountID,
                  let account = store.account(fundingAccountID),
                  account.currency == currency,
                  !account.isArchived,
                  !account.kind.isLiability
            else {
                showError = true
                return
            }

            if sourceMode == .existing,
               store.availableSavings(for: fundingAccountID) < initialSavings {
                showError = true
                return
            }
        }

        var goal = SavingsGoal(
            name: cleanName,
            targetAmount: target
        )

        goal.icon = icon
        goal.currency = currency
        goal.monthlyContribution = monthly
        goal.targetDate = hasDate ? targetDate : nil
        goal.notes = notes

        store.addGoal(goal)

        if initialSavings > 0,
           let fundingAccountID {

            let contributionNotes = planSourceNotes(
                source: sourceMode == .custom ? selectedSource : nil,
                notes: "Starting savings"
            )

            let success = store.contributeToGoal(
                goalID: goal.id,
                accountID: fundingAccountID,
                amount: initialSavings,
                newMoney: sourceMode != .existing,
                notes: contributionNotes
            )

            if !success {
                var archived = goal
                archived.isArchived = true
                store.updateGoal(archived)

                showError = true
                return
            }
        }

        dismiss()
    }
}

// MARK: - Add Savings

struct PlanContributionView: View {
    @EnvironmentObject private var store: FinanceStore
    @Environment(\.dismiss) private var dismiss

    let goal: SavingsGoal

    @AppStorage("saveup_custom_sources_v1")
    private var storedSources: Data = Data()

    @State private var accountID: UUID?
    @State private var amount: Decimal = 0

    @State private var sourceMode: PlanSourceMode = .newMoney
    @State private var selectedSource: SavingsSource?
    @State private var showSources = false

    @State private var date = Date()
    @State private var notes = ""
    @State private var showError = false

    private var customSources: [SavingsSource] {
        (
            try? JSONDecoder().decode(
                [SavingsSource].self,
                from: storedSources
            )
        ) ?? []
    }

    private var accounts: [FinanceAccount] {
        store.accounts.filter {
            !$0.isArchived
            && !$0.kind.isLiability
            && $0.currency == goal.currency
        }
    }

    private var canSave: Bool {
        guard amount > 0 else {
            return false
        }

        if sourceMode == .custom {
            return selectedSource != nil
        }

        guard let accountID,
              accounts.contains(where: { $0.id == accountID })
        else {
            return false
        }

        if sourceMode == .existing {
            return store.availableSavings(for: accountID) >= amount
        }

        return true
    }

    var body: some View {
        NavigationStack {
            Form {
                goalSection
                sourceSection
                contributionSection

                if canSave {
                    previewSection
                }
            }
            .navigationTitle("Add savings")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                accountID = accounts.first(
                    where: { $0.kind == .savings }
                )?.id ?? accounts.first?.id
            }
            .onChange(of: sourceMode) { _, mode in
                if mode == .custom {
                    accountID = nil
                } else {
                    accountID = accounts.first(
                        where: { $0.kind == .savings }
                    )?.id ?? accounts.first?.id
                }
            }
            .sheet(isPresented: $showSources) {
                SavingsSourceView { source in
                    selectedSource = source
                    sourceMode = .custom
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saveContribution()
                    }
                    .disabled(!canSave)
                }
            }
            .alert("Unable to add savings", isPresented: $showError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Check your source, amount and account.")
            }
        }
    }

    private var goalSection: some View {
        Section("Goal") {
            Text(goal.name)
                .font(.headline)

            LabeledContent(
                "Saved",
                value: store.money(
                    store.goalBalance(goal.id),
                    currency: goal.currency
                )
            )

            LabeledContent(
                "Target",
                value: store.money(
                    goal.targetAmount,
                    currency: goal.currency
                )
            )

            if !store.preferences.hideBalances {
                ProgressView(value: store.goalProgress(goal))
                    .tint(SaveUpStyle.accent)
            }
        }
    }

    private var sourceSection: some View {
        Section {
            sourceButton(
                title: "New savings",
                subtitle: "Money not recorded in SaveUp",
                icon: "banknote",
                selected: sourceMode == .newMoney
            ) {
                sourceMode = .newMoney
                selectedSource = nil
            }

            sourceButton(
                title: "Existing balance",
                subtitle: "Use money already in an account",
                icon: "wallet.bifold",
                selected: sourceMode == .existing
            ) {
                sourceMode = .existing
                selectedSource = nil
            }

            ForEach(customSources) { source in
                sourceButton(
                    title: source.name,
                    subtitle: "Custom savings source",
                    icon: "gift.fill",
                    selected: sourceMode == .custom
                        && selectedSource?.id == source.id
                ) {
                    selectedSource = source
                    sourceMode = .custom
                }
            }

            Button {
                showSources = true
            } label: {
                Label(
                    "New source / Manage sources",
                    systemImage: "plus.circle.fill"
                )
                .foregroundStyle(SaveUpStyle.accent)
            }
        } header: {
            HStack {
                Text("Money source")
                Spacer()

                Button {
                    showSources = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(SaveUpStyle.accent)
                }
                .buttonStyle(.plain)
            }
        } footer: {
            Text(
                "Create your own sources, such as Mom's support, gifts or extra savings."
            )
        }
    }

    private func sourceButton(
        title: String,
        subtitle: String,
        icon: String,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .foregroundStyle(SaveUpStyle.accent)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .foregroundStyle(.primary)

                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Image(
                    systemName: selected
                    ? "checkmark.circle.fill"
                    : "circle"
                )
                .foregroundStyle(
                    selected ? SaveUpStyle.accent : Color.secondary
                )
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }

    private var contributionSection: some View {
        Section {
            if sourceMode == .custom,
               let selectedSource {
                LabeledContent("Source", value: selectedSource.name)
            }

            Picker(
                sourceMode == .existing ? "From account" : "Deposit to",
                selection: $accountID
            ) {
                Text(
                    sourceMode == .custom
                    ? "Directly to goal"
                    : "Select account"
                )
                .tag(nil as UUID?)

                ForEach(accounts) { account in
                    Text(account.name)
                        .tag(Optional(account.id))
                }
            }

            if accountID == nil,
               sourceMode != .custom {
                Label(
                    "Please select an account.",
                    systemImage: "exclamationmark.circle.fill"
                )
                .font(.caption)
                .foregroundStyle(.orange)
            }

            TextField(
                "Amount (\(goal.currency))",
                value: $amount,
                format: .number
            )
            .keyboardType(.decimalPad)

            if amount < 0 {
                Label(
                    "Please enter a positive amount.",
                    systemImage: "exclamationmark.circle.fill"
                )
                .font(.caption)
                .foregroundStyle(.red)
            }

            DatePicker(
                "Date",
                selection: $date,
                in: ...Date(),
                displayedComponents: .date
            )

            if let accountID {
                LabeledContent(
                    "Account balance",
                    value: store.money(
                        store.balance(for: accountID),
                        currency: goal.currency
                    )
                )

                if sourceMode == .existing {
                    let available = store.availableSavings(for: accountID)

                    LabeledContent(
                        "Available to allocate",
                        value: store.money(
                            available,
                            currency: goal.currency
                        )
                    )

                    PlanBalanceWarning(
                        available: available,
                        amount: amount,
                        currency: goal.currency
                    )

                    if available > 0 {
                        Button {
                            amount = available
                        } label: {
                            Label(
                                "Use available balance",
                                systemImage: "checkmark.circle"
                            )
                            .foregroundStyle(SaveUpStyle.accent)
                        }
                    }
                }
            }

            TextField("Optional note", text: $notes)
        } header: {
            Text("Contribution")
        } footer: {
            if sourceMode == .custom,
               accountID == nil {
                Text(
                    "Money will be recorded in Goal funds without using your Savings or Spending balance."
                )
            } else if sourceMode == .existing {
                Text(
                    "This does not increase your total account balance."
                )
            } else {
                Text(
                    "Only record money you have received and have not already entered in SaveUp."
                )
            }
        }
    }

    private var previewSection: some View {
        Section("After this contribution") {
            LabeledContent(
                "Total saved",
                value: store.money(
                    store.goalBalance(goal.id) + amount,
                    currency: goal.currency
                )
            )

            LabeledContent(
                "Remaining",
                value: store.money(
                    max(
                        0,
                        goal.targetAmount
                        - store.goalBalance(goal.id)
                        - amount
                    ),
                    currency: goal.currency
                )
            )

            if sourceMode != .existing,
               let accountID {
                LabeledContent(
                    "New account balance",
                    value: store.money(
                        store.balance(for: accountID) + amount,
                        currency: goal.currency
                    )
                )
            }

            if !store.preferences.hideBalances,
               goal.targetAmount > 0 {

                let progress = min(
                    1,
                    max(
                        0,
                        NSDecimalNumber(
                            decimal: (
                                store.goalBalance(goal.id) + amount
                            ) / goal.targetAmount
                        ).doubleValue
                    )
                )

                ProgressView(value: progress)
                    .tint(SaveUpStyle.accent)

                Text(
                    progress.formatted(
                        .percent.precision(.fractionLength(1))
                    ) + " completed"
                )
                .font(.caption)
                .foregroundStyle(SaveUpStyle.accent)
            }
        }
    }

    private func saveContribution() {
        guard canSave else {
            showError = true
            return
        }

        guard store.goals.contains(where: {
            $0.id == goal.id && !$0.isArchived
        }) else {
            showError = true
            return
        }

        var destinationID = accountID

        if sourceMode == .custom,
           destinationID == nil {
            destinationID = planGoalFundsAccount(
                store: store,
                currency: goal.currency
            )
        }

        guard let destinationID else {
            showError = true
            return
        }

        let contributionNotes = planSourceNotes(
            source: sourceMode == .custom ? selectedSource : nil,
            notes: notes
        )

        let success = store.contributeToGoal(
            goalID: goal.id,
            accountID: destinationID,
            amount: amount,
            newMoney: sourceMode != .existing,
            date: min(date, Date()),
            notes: contributionNotes
        )

        if success {
            dismiss()
        } else {
            showError = true
        }
    }
}

// MARK: - Withdraw Savings

struct PlanWithdrawalView: View {
    @EnvironmentObject private var store: FinanceStore
    @Environment(\.dismiss) private var dismiss

    let goal: SavingsGoal

    @State private var accountID: UUID?
    @State private var amount: Decimal = 0
    @State private var notes = ""
    @State private var showError = false

    private var accounts: [FinanceAccount] {
        store.accounts.filter {
            store.goalAccountBalance(
                goalID: goal.id,
                accountID: $0.id
            ) > 0
        }
    }

    private var available: Decimal {
        guard let accountID else {
            return 0
        }

        return store.goalAccountBalance(
            goalID: goal.id,
            accountID: accountID
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Goal") {
                    Text(goal.name)
                        .font(.headline)

                    LabeledContent(
                        "Total saved",
                        value: store.money(
                            store.goalBalance(goal.id),
                            currency: goal.currency
                        )
                    )
                }

                Section("Withdraw savings") {
                    Picker("Account", selection: $accountID) {
                        Text("Select account")
                            .tag(nil as UUID?)

                        ForEach(accounts) { account in
                            Text(account.name)
                                .tag(Optional(account.id))
                        }
                    }

                    LabeledContent(
                        "Available",
                        value: store.money(
                            available,
                            currency: goal.currency
                        )
                    )

                    TextField("Amount", value: $amount, format: .number)
                        .keyboardType(.decimalPad)

                    Button("Withdraw all from this account") {
                        amount = available
                    }

                    TextField("Optional note", text: $notes)
                }

                Section {
                    Text(
                        "This releases money from your goal. It does not reduce your account balance. Record an expense separately if you spend the money."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Withdraw savings")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                accountID = accounts.first?.id
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Withdraw") {
                        guard let accountID else {
                            return
                        }

                        let success = store.withdrawFromGoal(
                            goalID: goal.id,
                            accountID: accountID,
                            amount: amount,
                            notes: notes
                        )

                        if success {
                            dismiss()
                        } else {
                            showError = true
                        }
                    }
                    .disabled(
                        amount <= 0
                        || amount > available
                        || accountID == nil
                    )
                }
            }
            .alert("Unable to withdraw", isPresented: $showError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Check your available goal balance.")
            }
        }
    }
}

// MARK: - Savings History

struct PlanGoalHistoryView: View {
    @EnvironmentObject private var store: FinanceStore
    @Environment(\.dismiss) private var dismiss

    let goal: SavingsGoal

    private func sourceName(for item: GoalContribution) -> String {
        if item.notes.hasPrefix("Source: ") {
            let firstLine = item.notes
                .components(separatedBy: "\n")
                .first ?? item.notes

            return String(firstLine.dropFirst("Source: ".count))
        }

        return store.account(item.accountID)?.name ?? "Account"
    }

    private func contributionNote(for item: GoalContribution) -> String {
        if item.notes.hasPrefix("Source: ") {
            return item.notes
                .components(separatedBy: "\n")
                .dropFirst()
                .joined(separator: "\n")
        }

        return item.notes
    }

    private struct SourceTotal: Identifiable {
        let name: String
        let amount: Decimal

        var id: String { name }
    }

    private var sourceTotals: [SourceTotal] {
        var totals: [String: Decimal] = [:]

        for item in store.goalHistory(goal.id)
        where item.amount > 0 {
            totals[sourceName(for: item), default: 0] += item.amount
        }

        return totals.map {
            SourceTotal(name: $0.key, amount: $0.value)
        }.sorted {
            $0.amount > $1.amount
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(goal.name)
                            .font(.headline)

                        Text(
                            store.money(
                                store.goalBalance(goal.id),
                                currency: goal.currency
                            )
                        )
                        .font(.largeTitle.bold())
                        .foregroundStyle(SaveUpStyle.accent)

                        if !store.preferences.hideBalances {
                            ProgressView(value: store.goalProgress(goal))
                                .tint(SaveUpStyle.accent)
                        }
                    }
                    .padding(.vertical, 8)
                }

                if !sourceTotals.isEmpty {
                    Section {
                        ForEach(sourceTotals) { source in
                            HStack {
                                Image(systemName: "banknote")
                                    .foregroundStyle(SaveUpStyle.accent)

                                Text(source.name)
                                Spacer()

                                Text(
                                    store.money(
                                        source.amount,
                                        currency: goal.currency
                                    )
                                )
                                .fontWeight(.semibold)
                            }
                        }
                    } header: {
                        Text("Contributions by source")
                    } footer: {
                        Text(
                            "Total money contributed by each source before withdrawals."
                        )
                    }
                }

                Section("Savings history") {
                    let history = store.goalHistory(goal.id)

                    if history.isEmpty {
                        Text("No savings recorded yet.")
                            .foregroundStyle(.secondary)
                    }

                    ForEach(history) { item in
                        historyRow(item)
                    }
                }
            }
            .navigationTitle("Savings history")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }

    private func historyRow(_ item: GoalContribution) -> some View {
        HStack(spacing: 12) {
            Image(
                systemName: item.amount >= 0
                ? "arrow.down.left.circle.fill"
                : "arrow.up.right.circle.fill"
            )
            .font(.title2)
            .foregroundStyle(
                item.amount >= 0
                ? SaveUpStyle.income
                : SaveUpStyle.expense
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(
                    item.amount >= 0
                    ? sourceName(for: item)
                    : "Withdrawal"
                )
                .font(.subheadline.weight(.medium))

                Text(store.account(item.accountID)?.name ?? "Account")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Text(
                    item.date.formatted(
                        date: .abbreviated,
                        time: .omitted
                    )
                )
                .font(.caption)
                .foregroundStyle(.secondary)

                let note = contributionNote(for: item)

                if !note.isEmpty {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Text(store.money(item.amount, currency: goal.currency))
                .font(.subheadline.bold())
                .foregroundStyle(
                    item.amount >= 0
                    ? SaveUpStyle.income
                    : SaveUpStyle.expense
                )
        }
        .padding(.vertical, 5)
    }
}

// MARK: - Budget Editor

struct PlanBudgetEditor: View {
    @EnvironmentObject private var store: FinanceStore
    @Environment(\.dismiss) private var dismiss

    private let original: FinanceBudget?

    @State private var name = ""
    @State private var limit: Decimal = 0
    @State private var currency = "TRY"
    @State private var period: BudgetPeriod = .monthly
    @State private var accountID: UUID?
    @State private var categoryID: UUID?
    @State private var startDate = Date()
    @State private var endDate = Date()

    init(budget: FinanceBudget? = nil) {
        original = budget
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Budget details") {
                    TextField("Budget name", text: $name)

                    TextField("Spending limit", value: $limit, format: .number)
                        .keyboardType(.decimalPad)

                    Picker("Currency", selection: $currency) {
                        ForEach(
                            Array(
                                Set(store.accounts.map { $0.currency } + [currency])
                            ).sorted(),
                            id: \.self
                        ) { code in
                            Text(code).tag(code)
                        }
                    }

                    Picker("Period", selection: $period) {
                        ForEach(BudgetPeriod.allCases, id: \.self) { item in
                            Text(item.rawValue.capitalized).tag(item)
                        }
                    }
                }

                Section("Scope") {
                    Picker("Account", selection: $accountID) {
                        Text("All accounts")
                            .tag(nil as UUID?)

                        ForEach(store.accounts.filter { !$0.isArchived }) { account in
                            Text(account.name)
                                .tag(Optional(account.id))
                        }
                    }

                    Picker("Category", selection: $categoryID) {
                        Text("All expenses")
                            .tag(nil as UUID?)

                        ForEach(
                            store.categories.filter {
                                $0.kind == .expense && !$0.isArchived
                            }
                        ) { category in
                            Text(category.name)
                                .tag(Optional(category.id))
                        }
                    }
                }

                Section("Dates") {
                    DatePicker(
                        "Start date",
                        selection: $startDate,
                        displayedComponents: .date
                    )

                    if period == .custom {
                        DatePicker(
                            "End date",
                            selection: $endDate,
                            displayedComponents: .date
                        )
                    }
                }
            }
            .navigationTitle(original == nil ? "New budget" : "Edit budget")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                currency = store.preferences.baseCurrency

                startDate = Calendar.current.dateInterval(
                    of: .month,
                    for: Date()
                )?.start ?? Date()

                if let budget = original {
                    name = budget.name
                    limit = budget.limit
                    currency = budget.currency
                    period = budget.period
                    accountID = budget.accountID
                    categoryID = budget.categoryID
                    startDate = budget.startDate
                    endDate = budget.endDate ?? Date()
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saveBudget()
                    }
                    .disabled(
                        name.trimmingCharacters(
                            in: .whitespacesAndNewlines
                        ).isEmpty
                        || limit <= 0
                        || (period == .custom && endDate < startDate)
                    )
                }
            }
        }
    }

    private func saveBudget() {
        let cleanName = name.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        var budget = original ?? FinanceBudget(
            name: cleanName,
            limit: limit
        )

        budget.name = cleanName
        budget.limit = limit
        budget.currency = currency
        budget.period = period
        budget.accountID = accountID
        budget.categoryID = categoryID
        budget.startDate = startDate
        budget.endDate = period == .custom ? endDate : nil

        if original == nil {
            store.addBudget(budget)
        } else {
            store.updateBudget(budget)
        }

        dismiss()
    }
}

// MARK: - Interest Projection

private struct PlanProjectionPoint: Identifiable {
    let month: Int
    let balance: Double
    let contributions: Double
    let realValue: Double

    var id: Int { month }
}

// MARK: - Interest Simulator

struct PlanInterestSimulator: View {
    @EnvironmentObject private var store: FinanceStore

    @State private var initial = 100000.0
    @State private var monthly = 10000.0
    @State private var annualRate = 35.0
    @State private var tax = 15.0
    @State private var inflation = 25.0
    @State private var months = 12
    @State private var compounding = 365

    private var valid: Bool {
        initial.isFinite
        && monthly.isFinite
        && annualRate.isFinite
        && tax.isFinite
        && inflation.isFinite
        && initial >= 0
        && monthly >= 0
        && annualRate >= 0
        && annualRate <= 1000
        && tax >= 0
        && tax <= 100
        && inflation >= 0
        && inflation <= 1000
    }

    private var projection: [PlanProjectionPoint] {
        guard valid else { return [] }

        let netRate = annualRate / 100 * (1 - tax / 100)

        let monthlyRate = pow(
            1 + netRate / Double(compounding),
            Double(compounding) / 12
        ) - 1

        var balance = initial
        var contributions = initial

        var points = [
            PlanProjectionPoint(
                month: 0,
                balance: initial,
                contributions: initial,
                realValue: initial
            )
        ]

        for month in 1...months {
            balance *= 1 + monthlyRate
            balance += monthly
            contributions += monthly

            guard balance.isFinite,
                  contributions.isFinite
            else {
                return []
            }

            let realValue = balance / pow(
                1 + inflation / 100,
                Double(month) / 12
            )

            points.append(
                PlanProjectionPoint(
                    month: month,
                    balance: balance,
                    contributions: contributions,
                    realValue: realValue
                )
            )
        }

        return points
    }

    private func money(_ value: Double) -> String {
        guard value.isFinite else {
            return "Unavailable"
        }

        return store.money(Decimal(value))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let final = projection.last {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("PROJECTED BALANCE")
                            .font(.caption)
                            .tracking(1.5)
                            .foregroundStyle(.secondary)

                        Text(money(final.balance))
                            .font(.system(size: 34, weight: .bold))
                            .foregroundStyle(SaveUpStyle.accent)
                            .minimumScaleFactor(0.5)
                            .lineLimit(1)

                        Divider()

                        LabeledContent(
                            "Total contributions",
                            value: money(final.contributions)
                        )

                        LabeledContent(
                            "Estimated net interest",
                            value: money(final.balance - final.contributions)
                        )

                        LabeledContent(
                            "Inflation-adjusted value",
                            value: money(final.realValue)
                        )
                    }
                    .financeCard()
                }

                VStack(alignment: .leading, spacing: 16) {
                    Text("Simulation settings")
                        .font(.headline)

                    Button("Use current net worth") {
                        if let worth = store.netWorth() {
                            initial = max(
                                0,
                                NSDecimalNumber(decimal: worth).doubleValue
                            )
                        }
                    }

                    numberField("Starting balance", value: $initial)
                    numberField("Monthly savings", value: $monthly)
                    numberField("Annual interest (%)", value: $annualRate)
                    numberField("Withholding tax (%)", value: $tax)
                    numberField("Annual inflation (%)", value: $inflation)

                    Divider()

                    Picker("Compounding", selection: $compounding) {
                        Text("Daily").tag(365)
                        Text("Monthly").tag(12)
                        Text("Quarterly").tag(4)
                        Text("Yearly").tag(1)
                    }

                    Text("Duration: \(months) months")
                        .font(.subheadline.weight(.medium))

                    Slider(
                        value: Binding<Double>(
                            get: { Double(months) },
                            set: { months = Int($0) }
                        ),
                        in: 1...120,
                        step: 1
                    )
                    .tint(SaveUpStyle.accent)

                    if !valid {
                        Text("Please enter valid non-negative values.")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
                .financeCard()

                if valid,
                   !store.preferences.hideBalances {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Savings growth")
                            .font(.headline)

                        Chart {
                            ForEach(projection) { point in
                                LineMark(
                                    x: .value("Month", point.month),
                                    y: .value("Amount", point.balance)
                                )
                                .foregroundStyle(
                                    by: .value("Series", "Projected balance")
                                )

                                LineMark(
                                    x: .value("Month", point.month),
                                    y: .value("Amount", point.contributions)
                                )
                                .foregroundStyle(
                                    by: .value("Series", "Contributions")
                                )

                                LineMark(
                                    x: .value("Month", point.month),
                                    y: .value("Amount", point.realValue)
                                )
                                .foregroundStyle(
                                    by: .value("Series", "Real value")
                                )
                            }
                        }
                        .chartForegroundStyleScale([
                            "Projected balance": Color.green,
                            "Contributions": Color.blue,
                            "Real value": Color.orange
                        ])
                        .frame(height: 260)
                    }
                    .financeCard()

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Monthly breakdown")
                            .font(.headline)

                        ForEach(projection) { point in
                            HStack {
                                Text("Month \(point.month)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)

                                Spacer()

                                Text(money(point.balance))
                                    .font(.subheadline.weight(.medium))
                            }

                            if point.month != months {
                                Divider()
                            }
                        }
                    }
                    .financeCard()
                }

                Text(
                    "Illustrative projection using fixed rates, equivalent monthly growth and end-of-month contributions. Actual returns may differ."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(20)
        }
        .background(SaveUpStyle.pageBackground)
        .navigationTitle("Interest simulator")
    }

    private func numberField(
        _ title: String,
        value: Binding<Double>
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)

            TextField(title, value: value, format: .number)
                .keyboardType(.decimalPad)
                .textFieldStyle(.roundedBorder)
        }
    }
}

// MARK: - Loan Calculator

struct PlanLoanCalculator: View {
    @EnvironmentObject private var store: FinanceStore

    @State private var principal = 100000.0
    @State private var annualRate = 40.0
    @State private var months = 12

    private var payment: Double? {
        guard principal.isFinite,
              annualRate.isFinite,
              principal > 0,
              annualRate >= 0,
              annualRate <= 1000
        else {
            return nil
        }

        let rate = annualRate / 1200

        if rate == 0 {
            return principal / Double(months)
        }

        return principal * rate
            / (1 - pow(1 + rate, -Double(months)))
    }

    var body: some View {
        Form {
            Section("Loan details") {
                TextField("Loan amount", value: $principal, format: .number)
                    .keyboardType(.decimalPad)

                TextField("Annual interest (%)", value: $annualRate, format: .number)
                    .keyboardType(.decimalPad)

                Stepper(
                    "Duration: \(months) months",
                    value: $months,
                    in: 1...360
                )
            }

            if let payment,
               payment.isFinite {
                Section("Estimated repayment") {
                    LabeledContent(
                        "Monthly payment",
                        value: store.money(Decimal(payment))
                    )

                    LabeledContent(
                        "Total repayment",
                        value: store.money(
                            Decimal(payment * Double(months))
                        )
                    )

                    LabeledContent(
                        "Total interest",
                        value: store.money(
                            Decimal(payment * Double(months) - principal)
                        )
                    )
                }

                if !store.preferences.hideBalances {
                    Section("Payment breakdown") {
                        Chart {
                            SectorMark(
                                angle: .value("Principal", principal),
                                innerRadius: .ratio(0.6)
                            )
                            .foregroundStyle(
                                by: .value("Type", "Principal")
                            )

                            SectorMark(
                                angle: .value(
                                    "Interest",
                                    max(
                                        0,
                                        payment * Double(months) - principal
                                    )
                                ),
                                innerRadius: .ratio(0.6)
                            )
                            .foregroundStyle(
                                by: .value("Type", "Interest")
                            )
                        }
                        .frame(height: 220)
                    }
                }
            }

            Section {
                Text(
                    "Fixed-rate estimate. Fees, insurance and additional taxes are not included."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Loan calculator")
    }
}

// MARK: - Emergency Fund

struct PlanEmergencyFund: View {
    @EnvironmentObject private var store: FinanceStore

    @State private var savings: Decimal = 0
    @State private var expenses: Decimal = 10000
    @State private var targetMonths = 6

    private var coverage: Double {
        guard expenses > 0 else { return 0 }

        return NSDecimalNumber(
            decimal: max(0, savings) / expenses
        ).doubleValue
    }

    private var target: Decimal {
        max(0, expenses) * Decimal(targetMonths)
    }

    var body: some View {
        Form {
            Section("Your finances") {
                TextField(
                    "Available emergency savings",
                    value: $savings,
                    format: .number
                )
                .keyboardType(.decimalPad)

                TextField(
                    "Essential monthly expenses",
                    value: $expenses,
                    format: .number
                )
                .keyboardType(.decimalPad)

                Stepper(
                    "Target: \(targetMonths) months",
                    value: $targetMonths,
                    in: 1...24
                )
            }

            if expenses > 0,
               savings >= 0 {
                Section("Emergency fund coverage") {
                    VStack(spacing: 12) {
                        Text(
                            store.preferences.hideBalances
                            ? "••••••"
                            : coverage.formatted(
                                .number.precision(.fractionLength(1))
                            ) + " months"
                        )
                        .font(.largeTitle.bold())
                        .foregroundStyle(
                            coverage >= Double(targetMonths)
                            ? SaveUpStyle.income
                            : SaveUpStyle.warning
                        )

                        if !store.preferences.hideBalances {
                            ProgressView(
                                value: min(
                                    1,
                                    coverage / Double(targetMonths)
                                )
                            )
                            .tint(SaveUpStyle.accent)
                        }
                    }
                    .padding(.vertical, 16)

                    LabeledContent(
                        "Target fund",
                        value: store.money(target)
                    )

                    LabeledContent(
                        "Additional savings needed",
                        value: store.money(max(0, target - savings))
                    )
                }
            }

            Section {
                Text(
                    "Only include accessible savings and essential living expenses."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Emergency fund")
    }
}

