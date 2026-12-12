

import SwiftUI

// MARK: - Accounts Screen

struct AccountsView: View {

    @EnvironmentObject private var store: FinanceStore

    @State private var showAddAccount = false
    @State private var showTransfer = false
    @State private var showArchived = false

    @State private var editingAccount: FinanceAccount?
    @State private var selectedAccount: FinanceAccount?

    private var activeAccounts: [FinanceAccount] {
        store.accounts.filter { !$0.isArchived }
    }

    private var archivedAccounts: [FinanceAccount] {
        store.accounts.filter { $0.isArchived }
    }

    private var assetAccounts: [FinanceAccount] {
        activeAccounts.filter { !$0.kind.isLiability }
    }

    private var liabilityAccounts: [FinanceAccount] {
        activeAccounts.filter { $0.kind.isLiability }
    }

    private func total(
        _ accounts: [FinanceAccount]
    ) -> Decimal? {

        var result: Decimal = 0

        for account in accounts {

            guard let converted = store.convert(
                store.balance(for: account.id),
                from: account.currency,
                to: store.preferences.baseCurrency
            ) else { return nil }

            result += converted
        }

        return result
    }

    private func formatted(
        _ amount: Decimal?
    ) -> String {

        guard let amount else {
            return "Rate required"
        }

        return store.money(amount)
    }

    // MARK: - Main View

    var body: some View {
        List {
            Section {
                if activeAccounts.isEmpty {
                    ContentUnavailableView {
                        Label("No accounts yet", systemImage: "wallet.pass")
                    } description: {
                        Text("Add one account to start recording income and expenses.")
                    } actions: {
                        Button("Add account") { showAddAccount = true }
                            .buttonStyle(.borderedProminent)
                    }
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(activeAccounts) { account in
                        Button {
                            selectedAccount = account
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: account.kind.icon)
                                    .foregroundStyle(SaveUpStyle.accent)
                                    .frame(width: 38, height: 38)
                                    .background(SaveUpStyle.accent.opacity(0.10))
                                    .clipShape(RoundedRectangle(cornerRadius: 11))

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(account.name)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                    Text(account.institution.isEmpty ? account.kind.rawValue : account.institution)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Text(store.money(
                                    store.balance(for: account.id),
                                    currency: account.currency
                                ))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            }
                            .contentShape(Rectangle())
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button {
                                editingAccount = account
                            } label: {
                                Label("Edit", systemImage: "pencil")
                            }
                            .tint(.blue)
                        }
                    }
                }
            } header: {
                Text("Accounts")
            } footer: {
                Text("Transactions use an account to update its balance.")
            }

            if !archivedAccounts.isEmpty {
                Section {
                    ForEach(archivedAccounts) { account in
                        Button {
                            selectedAccount = account
                        } label: {
                            HStack {
                                Text(account.name)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text(account.currency)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("Archived")
                }
            }
        }
        .navigationTitle("Accounts")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Menu {
                    Button {
                        showTransfer = true
                    } label: {
                        Label("Transfer", systemImage: "arrow.left.arrow.right")
                    }
                    .disabled(activeAccounts.count < 2)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }

                Button {
                    showAddAccount = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Add account")
            }
        }
        .sheet(isPresented: $showAddAccount) {

            AccountEditorView()
                .environmentObject(store)
        }
        .sheet(isPresented: $showTransfer) {

            HomeQuickEntryForm(kind: .transfer)
                .environmentObject(store)
        }
        .sheet(item: $editingAccount) { account in

            AccountEditorView(account: account)
                .environmentObject(store)
        }
        .sheet(item: $selectedAccount) { account in

            AccountDetailView(account: account)
                .environmentObject(store)
        }
    }

    // MARK: - Overview

    private var overview: some View {

        VStack(alignment: .leading, spacing: 16) {

            Text("TOTAL NET WORTH")
                .font(.caption)
                .tracking(1.5)
                .foregroundStyle(.white.opacity(0.8))

            Text(formatted(store.netWorth()))
                .font(
                    .system(
                        size: 36,
                        weight: .bold
                    )
                )
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .foregroundStyle(.white)

            Divider()
                .overlay(Color.white.opacity(0.2))

            HStack {

                VStack(alignment: .leading, spacing: 6) {

                    Text("Asset balances")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))

                    Text(formatted(total(assetAccounts)))
                        .font(.headline)
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.5)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 6) {

                    Text("Credit and debt balances")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))

                    Text(formatted(total(liabilityAccounts)))
                        .font(.headline)
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.5)
                }
            }

            Text(
                "\(activeAccounts.count) active accounts"
            )
            .font(.caption)
            .foregroundStyle(.white.opacity(0.7))
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [
                    Color(
                        red: 0.10,
                        green: 0.32,
                        blue: 0.24
                    ),
                    Color(
                        red: 0.16,
                        green: 0.45,
                        blue: 0.34
                    )
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(
            RoundedRectangle(cornerRadius: 24)
        )
    }

    // MARK: - Quick Actions

    private var quickActions: some View {

        HStack(spacing: 12) {

            Button {

                showAddAccount = true

            } label: {

                Label(
                    "Add account",
                    systemImage: "plus"
                )
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .foregroundStyle(.white)
                .background(SaveUpStyle.accent)
                .clipShape(
                    RoundedRectangle(cornerRadius: 14)
                )
            }
            .buttonStyle(.plain)

            Button {

                showTransfer = true

            } label: {

                Label(
                    "Transfer",
                    systemImage: "arrow.left.arrow.right"
                )
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .foregroundStyle(SaveUpStyle.accent)
                .background(SaveUpStyle.cardBackground)
                .clipShape(
                    RoundedRectangle(cornerRadius: 14)
                )
            }
            .buttonStyle(.plain)
            .disabled(activeAccounts.count < 2)
            .opacity(activeAccounts.count < 2 ? 0.5 : 1)
        }
    }

    // MARK: - Account Sections

    private func accountSection(
        title: String,
        accounts: [FinanceAccount]
    ) -> some View {

        VStack(alignment: .leading, spacing: 14) {

            FinanceSectionHeader(
                title: title,
                subtitle: "\(accounts.count) accounts"
            )

            ForEach(accounts) { account in

                Button {

                    selectedAccount = account

                } label: {

                    FinanceAccountCard(
                        account: account,
                        formattedBalance: store.money(
                            store.balance(for: account.id),
                            currency: account.currency
                        )
                    )
                }
                .buttonStyle(.plain)
                .contextMenu {

                    Button {

                        editingAccount = account

                    } label: {

                        Label(
                            "Edit account",
                            systemImage: "pencil"
                        )
                    }

                    Button {

                        selectedAccount = account

                    } label: {

                        Label(
                            "View transactions",
                            systemImage: "list.bullet"
                        )
                    }
                }
            }
        }
    }

    // MARK: - Archived Accounts

    private var archivedSection: some View {

        VStack(alignment: .leading, spacing: 14) {

            Button {

                withAnimation {
                    showArchived.toggle()
                }

            } label: {

                HStack {

                    Text("Archived accounts")
                        .font(.headline)

                    Spacer()

                    Text("\(archivedAccounts.count)")
                        .foregroundStyle(.secondary)

                    Image(
                        systemName: showArchived
                        ? "chevron.up"
                        : "chevron.down"
                    )
                    .font(.caption)
                }
                .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)

            if showArchived {

                ForEach(archivedAccounts) { account in

                    VStack(spacing: 10) {

                        FinanceAccountCard(
                            account: account,
                            formattedBalance: store.money(
                                store.balance(for: account.id),
                                currency: account.currency
                            )
                        )

                        Button {

                            var restored = account
                            restored.isArchived = false

                            store.updateAccount(restored)

                        } label: {

                            Label(
                                "Restore account",
                                systemImage: "arrow.uturn.backward"
                            )
                            .font(.subheadline)
                        }
                        .tint(SaveUpStyle.accent)
                    }
                }
            }
        }
    }
}

// MARK: - Account Editor

struct AccountEditorView: View {

    @EnvironmentObject private var store: FinanceStore
    @Environment(\.dismiss) private var dismiss

    private let originalAccount: FinanceAccount?

    @State private var name = ""
    @State private var kind: FinanceAccountKind = .bank
    @State private var currency = "TRY"

    @State private var openingBalanceText = ""

    private var openingBalance: Decimal {
        Self.parseDecimal(openingBalanceText)
    }

    /// Reads a typed amount with either "," or "." as the decimal mark.
    private static func parseDecimal(_ text: String) -> Decimal {
        SaveUpAmountParser.parse(text)
    }

    private static func displayText(_ value: Decimal) -> String {

        guard value != 0 else { return "" }

        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 6

        return formatter.string(
            from: NSDecimalNumber(decimal: value)
        ) ?? ""
    }
    @State private var openingDate = Date()

    @State private var institution = ""
    @State private var notes = ""

    @State private var includeInNetWorth = true
    @State private var showError = false

    private var currencies: [String] {
        Array(Set(
            Locale.commonISOCurrencyCodes
            + store.accounts.map(\.currency)
        )).sorted()
    }

    init(account: FinanceAccount? = nil) {
        originalAccount = account
    }

    private var isEditing: Bool {
        originalAccount != nil
    }

    private var hasTransactions: Bool {

        guard let account = originalAccount
        else { return false }

        return store.transactions.contains {

            $0.accountID == account.id
            || $0.destinationAccountID == account.id
        } || store.recurringInstructions.contains {
            $0.accountID == account.id
        }
    }

    var body: some View {

        NavigationStack {

            Form {

                Section("Account information") {

                    TextField(
                        "Account name",
                        text: $name
                    )

                    Picker(
                        "Account type",
                        selection: $kind
                    ) {

                        ForEach(
                            FinanceAccountKind.allCases,
                            id: \.self
                        ) { item in

                            Label(
                                item.rawValue,
                                systemImage: item.icon
                            )
                            .tag(item)
                        }
                    }
                    .disabled(hasTransactions)

                    TextField(
                        "Bank or institution",
                        text: $institution
                    )
                }

                Section("Currency") {

                    Picker(
                        "Currency",
                        selection: $currency
                    ) {

                        ForEach(
                            Array(
                                Set(currencies + [currency])
                            ).sorted(),
                            id: \.self
                        ) { code in

                            Text(code)
                                .tag(code)
                        }
                    }
                    .disabled(hasTransactions)

                    if hasTransactions {

                        Text("Currency and account type cannot be changed after transactions have been recorded.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Opening balance") {

                    HStack {

                        Text(currency)
                            .foregroundStyle(.secondary)

                        TextField(
                            "0.00",
                            text: $openingBalanceText
                        )
                        .keyboardType(.numbersAndPunctuation)
                        .font(.title2.bold())
                    }

                    DatePicker(
                        "Opening date",
                        selection: $openingDate,
                        in: ...Date(),
                        displayedComponents: .date
                    )
                    .disabled(hasTransactions)

                    if kind.isLiability {

                        Text("Enter outstanding debt as a negative balance. For example, -5000 for a debt of 5000.")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                    } else {

                        Text("Enter the balance you had before adding transactions to SaveUp.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Preferences") {

                    Toggle(
                        "Include in net worth",
                        isOn: $includeInNetWorth
                    )

                    Text("Excluded accounts remain available for tracking but do not contribute to total net worth.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Notes") {

                    TextField(
                        "Optional notes",
                        text: $notes,
                        axis: .vertical
                    )
                }
            }
            .navigationTitle(
                isEditing
                ? "Edit account"
                : "New account"
            )
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                loadAccount()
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
                        saveAccount()
                    }
                    .disabled(
                        name.trimmingCharacters(
                            in: .whitespacesAndNewlines
                        ).isEmpty
                    )
                }
            }
            .alert(
                "Check account details",
                isPresented: $showError
            ) {

                Button("OK", role: .cancel) {}

            } message: {

                Text("Debt accounts should have a zero or negative opening balance.")
            }
        }
    }

    private func loadAccount() {

        guard let account = originalAccount else {

            currency = store.preferences.baseCurrency
            return
        }

        name = account.name
        kind = account.kind
        currency = account.currency
        openingBalanceText = Self.displayText(account.openingBalance)
        openingDate = account.openingDate
        institution = account.institution
        notes = account.notes
        includeInNetWorth = account.includeInNetWorth
    }

    private func saveAccount() {

        let cleanName = name.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !cleanName.isEmpty else { return }

        if kind.isLiability && openingBalance > 0 {

            showError = true
            return
        }

        if var account = originalAccount {

            account.name = cleanName
            account.kind = kind
            account.currency = currency
            account.openingBalance = openingBalance
            account.openingDate = openingDate
            account.institution = institution
            account.notes = notes
            account.includeInNetWorth = includeInNetWorth

            store.updateAccount(account)

        } else {

            let account = FinanceAccount(
                name: cleanName,
                kind: kind,
                currency: currency,
                openingBalance: openingBalance,
                openingDate: openingDate,
                institution: institution,
                notes: notes,
                includeInNetWorth: includeInNetWorth
            )

            store.addAccount(account)
        }

        dismiss()
    }
}

// MARK: - Account Detail

struct AccountDetailView: View {

    @EnvironmentObject private var store: FinanceStore
    @Environment(\.dismiss) private var dismiss

    let account: FinanceAccount

    @State private var showEdit = false
    @State private var showArchive = false

    @State private var selectedTransaction:
        FinanceTransaction?

    private var current: FinanceAccount {

        store.account(account.id) ?? account
    }

    private var transactions: [FinanceTransaction] {

        store.filteredTransactions(
            accountID: account.id
        )
    }

    private var currentBalance: Decimal {

        store.balance(for: account.id)
    }

    private var monthlyTransactions: [FinanceTransaction] {

        transactions.filter {

            Calendar.current.isDate(
                $0.date,
                equalTo: Date(),
                toGranularity: .month
            )
            && $0.date <= Date()
        }
    }

    private var monthlyInflows: Decimal {

        monthlyTransactions.reduce(
            Decimal.zero
        ) { total, transaction in

            if transaction.kind == .transfer,
               transaction.destinationAccountID
                == account.id {

                return total
                    + (
                        transaction.destinationAmount
                        ?? transaction.amount
                    )
            }

            if transaction.accountID == account.id,
               transaction.kind == .income
                || transaction.kind == .refund
                || transaction.kind == .adjustment {

                return total
                    + transaction.amount
                    * (transaction.exchangeRate ?? 1)
            }

            return total
        }
    }

    private var monthlyOutflows: Decimal {

        monthlyTransactions.reduce(
            Decimal.zero
        ) { total, transaction in

            if transaction.accountID == account.id,
               transaction.kind == .transfer {

                return total + transaction.amount
            }

            if transaction.accountID == account.id,
               transaction.kind == .expense {

                return total
                    + transaction.amount
                    * (transaction.exchangeRate ?? 1)
            }

            return total
        }
    }

    var body: some View {

        NavigationStack {

            List {

                Section {

                    VStack(spacing: 12) {

                        Image(systemName: current.kind.icon)
                            .font(.system(size: 34))
                            .foregroundStyle(
                                SaveUpStyle.accent
                            )

                        Text(current.name)
                            .font(.headline)

                        Text(
                            store.money(
                                currentBalance,
                                currency: current.currency
                            )
                        )
                        .font(.system(size: 34, weight: .bold))
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)

                        Text(
                            current.kind.rawValue
                            + " · "
                            + current.currency
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                }

                Section("This month") {

                    LabeledContent {

                        Text(
                            store.money(
                                monthlyInflows,
                                currency: current.currency
                            )
                        )
                        .foregroundStyle(
                            SaveUpStyle.income
                        )

                    } label: {

                        Label(
                            "Money in",
                            systemImage: "arrow.down.left"
                        )
                    }

                    LabeledContent {

                        Text(
                            store.money(
                                monthlyOutflows,
                                currency: current.currency
                            )
                        )
                        .foregroundStyle(
                            SaveUpStyle.expense
                        )

                    } label: {

                        Label(
                            "Money out",
                            systemImage: "arrow.up.right"
                        )
                    }

                    LabeledContent(
                        "Net movement",
                        value: store.money(
                            monthlyInflows - monthlyOutflows,
                            currency: current.currency
                        )
                    )
                }

                Section("Account details") {

                    if !current.institution.isEmpty {

                        LabeledContent(
                            "Institution",
                            value: current.institution
                        )
                    }

                    LabeledContent(
                        "Opening balance",
                        value: store.money(
                            current.openingBalance,
                            currency: current.currency
                        )
                    )

                    LabeledContent(
                        "Net worth",
                        value: current.includeInNetWorth
                        ? "Included"
                        : "Excluded"
                    )

                    LabeledContent(
                        "Transactions",
                        value: "\(transactions.count)"
                    )
                }

                if !current.notes.isEmpty {

                    Section("Notes") {
                        Text(current.notes)
                    }
                }

                Section("Transaction history") {

                    if transactions.isEmpty {

                        Text("No transactions yet.")
                            .foregroundStyle(.secondary)
                    }

                    ForEach(transactions) { transaction in

                        Button {

                            selectedTransaction = transaction

                        } label: {

                            accountTransactionRow(transaction)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Section {

                    Button {

                        showEdit = true

                    } label: {

                        Label(
                            "Edit account",
                            systemImage: "pencil"
                        )
                    }

                    Button(role: .destructive) {

                        showArchive = true

                    } label: {

                        Label(
                            "Archive account",
                            systemImage: "archivebox"
                        )
                    }
                }
            }
            .navigationTitle("Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {

                ToolbarItem(
                    placement: .confirmationAction
                ) {

                    Button("Done") {
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $showEdit) {

                AccountEditorView(account: current)
                    .environmentObject(store)
            }
            .sheet(item: $selectedTransaction) {
                transaction in

                ActivityTransactionDetail(
                    transaction: transaction
                )
                .environmentObject(store)
            }
            .confirmationDialog(
                "Archive this account?",
                isPresented: $showArchive,
                titleVisibility: .visible
            ) {

                Button(
                    "Archive account",
                    role: .destructive
                ) {

                    store.archiveAccount(current.id)
                    dismiss()
                }

                Button("Cancel", role: .cancel) {}

            } message: {

                Text("Your transaction history will be preserved. Archived accounts can be restored later. Their balance remains in net worth unless you exclude it.")
            }
        }
    }

    // MARK: - Account Transaction Row

    private func accountTransactionRow(
        _ transaction: FinanceTransaction
    ) -> some View {

        let incomingTransfer =
            transaction.kind == .transfer
            && transaction.destinationAccountID
                == account.id

        let incoming =
            incomingTransfer
            || transaction.kind == .income
            || transaction.kind == .refund
            || transaction.kind == .adjustment

        let amount: Decimal
        if incomingTransfer {
            amount = transaction.destinationAmount
                ?? transaction.amount
        } else if transaction.kind == .transfer {
            amount = transaction.amount
        } else {
            amount = transaction.amount
                * (transaction.exchangeRate ?? 1)
        }

        let category = store.category(
            transaction.categoryID
        )

        return HStack(spacing: 12) {

            Image(
                systemName:
                    category?.icon
                    ?? SaveUpStyle.icon(
                        for: transaction.kind
                    )
            )
            .foregroundStyle(
                incoming
                ? SaveUpStyle.income
                : SaveUpStyle.expense
            )
            .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 4) {

                Text(transaction.name)
                    .font(.subheadline.weight(.medium))

                Text(
                    transaction.date.formatted(
                        .dateTime.day().month().year()
                    )
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer()

            Text(
                store.preferences.hideBalances
                ? "••••••"
                : (
                    incoming ? "+" : "−"
                ) + store.money(
                    amount,
                    currency: current.currency
                )
            )
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(
                incoming
                ? SaveUpStyle.income
                : SaveUpStyle.expense
            )
        }
    }
}
