
import SwiftUI

// MARK: - Activity Filters

private enum ActivityPeriod: String, CaseIterable {
    case all = "All time"
    case today = "Today"
    case thisMonth = "This month"
    case lastMonth = "Last month"
    case threeMonths = "Last 3 months"
    case sixMonths = "Last 6 months"
    case thisYear = "This year"
    case custom = "Custom range"
}

private enum ActivitySort: String, CaseIterable {
    case newest = "Newest first"
    case oldest = "Oldest first"
    case highest = "Highest amount"
    case lowest = "Lowest amount"
    case alphabetical = "Name A–Z"
}

// MARK: - Activity Screen

struct ActivityView: View {

    @EnvironmentObject private var store: FinanceStore
    @EnvironmentObject private var tour: TourController

    @State private var search = ""
    @State private var period: ActivityPeriod = .all
    @State private var sort: ActivitySort = .newest

    @State private var selectedKind: TransactionKind?
    @State private var selectedAccount: UUID?
    @State private var selectedCategory: UUID?

    @State private var startDate = Calendar.current.date(
        byAdding: .month,
        value: -1,
        to: Date()
    ) ?? Date()

    @State private var endDate = Date()

    @State private var showFilters = false
    @State private var showRecurring = false

    @State private var editingTransaction: FinanceTransaction?
    @State private var detailTransaction: FinanceTransaction?
    @State private var deletingTransaction: FinanceTransaction?

    @State private var showDeleteConfirmation = false
    @State private var showUndo = false

    private let calendar = Calendar.current

    // MARK: - Date Range

    private var dateRange: (Date?, Date?) {

        let now = Date()

        switch period {

        case .all:
            return (nil, nil)

        case .today:
            return (now, now)

        case .thisMonth:
            return (
                calendar.dateInterval(
                    of: .month,
                    for: now
                )?.start,
                now
            )

        case .lastMonth:

            let previous = calendar.date(
                byAdding: .month,
                value: -1,
                to: now
            ) ?? now

            let interval = calendar.dateInterval(
                of: .month,
                for: previous
            )

            let end = interval.flatMap {
                calendar.date(
                    byAdding: .day,
                    value: -1,
                    to: $0.end
                )
            }

            return (interval?.start, end)

        case .threeMonths:
            return (
                calendar.date(
                    byAdding: .month,
                    value: -3,
                    to: now
                ),
                now
            )

        case .sixMonths:
            return (
                calendar.date(
                    byAdding: .month,
                    value: -6,
                    to: now
                ),
                now
            )

        case .thisYear:
            return (
                calendar.dateInterval(
                    of: .year,
                    for: now
                )?.start,
                now
            )

        case .custom:
            return (startDate, endDate)
        }
    }

    // MARK: - Filtered Transactions

    private var filteredTransactions: [FinanceTransaction] {

        let range = dateRange

        let items = store.filteredTransactions(
            search: search,
            kind: selectedKind,
            accountID: selectedAccount,
            categoryID: selectedCategory,
            startDate: range.0,
            endDate: range.1
        )

        switch sort {

        case .newest:
            return items.sorted {
                $0.date > $1.date
            }

        case .oldest:
            return items.sorted {
                $0.date < $1.date
            }

        case .highest, .lowest:

            return items.sorted { first, second in

                let firstValue = store.convert(
                    first.amount,
                    from: first.currency,
                    to: store.preferences.baseCurrency,
                    asOf: first.date
                )

                let secondValue = store.convert(
                    second.amount,
                    from: second.currency,
                    to: store.preferences.baseCurrency,
                    asOf: second.date
                )

                switch (firstValue, secondValue) {

                case let (a?, b?):

                    if a == b {
                        return first.date > second.date
                    }

                    return sort == .highest
                        ? a > b : a < b

                case (_?, nil):
                    return true

                case (nil, _?):
                    return false

                case (nil, nil):
                    return first.date > second.date
                }
            }

        case .alphabetical:
            return items.sorted {
                $0.name.localizedCaseInsensitiveCompare(
                    $1.name
                ) == .orderedAscending
            }
        }
    }

    private var filterCount: Int {

        var count = 0

        if period != .all { count += 1 }
        if selectedKind != nil { count += 1 }
        if selectedAccount != nil { count += 1 }
        if selectedCategory != nil { count += 1 }
        if sort != .newest { count += 1 }

        return count
    }

    // MARK: - Totals

    private func total(
        for kind: TransactionKind
    ) -> Decimal? {

        var result: Decimal = 0

        for transaction in filteredTransactions {

            guard transaction.date <= Date()
            else { continue }

            let matches =
                transaction.kind == kind
                || (
                    kind == .expense
                    && transaction.kind == .refund
                )

            guard matches else { continue }

            guard let converted = store.convert(
                transaction.amount,
                from: transaction.currency,
                to: store.preferences.baseCurrency,
                asOf: transaction.date
            ) else { return nil }

            result += transaction.kind == .refund
                ? -converted : converted
        }

        return result
    }

    private func formattedTotal(
        _ amount: Decimal?
    ) -> String {

        guard let amount else {
            return "Rate required"
        }

        return store.money(amount)
    }

    // MARK: - Main View

    var body: some View {

        ScrollViewReader { scrollProxy in
        List {

            Section {

                summarySection
                    .tourAnchor("activity.summary")

                periodSelector
                    .tourAnchor("activity.period")
            }
            .listRowSeparator(.hidden)

            Section {

                Button {

                    showRecurring = true

                } label: {

                    HStack {

                        Image(systemName: "repeat")
                            .foregroundStyle(
                                SaveUpStyle.accent
                            )

                        Text("Recurring payments")
                            .foregroundStyle(.primary)

                        Spacer()

                        if !pendingPayments.isEmpty {

                            Text(
                                "\(pendingPayments.count) pending"
                            )
                            .font(.caption.weight(.medium))
                            .foregroundStyle(
                                SaveUpStyle.warning
                            )
                        }

                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                .tourAnchor("activity.recurring")
            }

            Section {

                if filteredTransactions.isEmpty {

                    FinanceEmptyState(
                        icon: "magnifyingglass",
                        title: "No transactions",
                        message: "No transactions match your current filters.",
                        actionTitle: "Clear filters"
                    ) {
                        resetFilters()
                    }

                } else {

                    ForEach(filteredTransactions) {
                        transaction in

                        transactionRow(transaction)
                    }
                }

            } header: {

                HStack {

                    Text("Transactions")

                    Spacer()

                    Text(
                        "\(filteredTransactions.count) items"
                    )
                }
                .tourAnchor("activity.list")
            }
        }
        .tourScrolls(scrollProxy, tour: tour, tab: 1)
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Activity")
        .searchable(
            text: $search,
            prompt: "Search transactions"
        )
        .toolbar {

            ToolbarItem(
                placement: .topBarTrailing
            ) {

                Button {

                    showFilters = true

                } label: {

                    HStack(spacing: 5) {

                        Image(
                            systemName:
                                "line.3.horizontal.decrease.circle"
                        )

                        if filterCount > 0 {

                            Text("\(filterCount)")
                                .font(.caption.bold())
                        }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {

            if showUndo,
               store.lastDeletedTransaction != nil {

                undoBanner
            }
        }
        .onChange(of: store.lastDeletedTransaction?.id) { _, newValue in
            showUndo = newValue != nil
        }
        .sheet(isPresented: $showFilters) {
            filterSheet
        }
        .sheet(item: $editingTransaction) {
            transaction in

            ActivityEditForm(
                transaction: transaction
            )
            .environmentObject(store)
        }
        .sheet(item: $detailTransaction) {
            transaction in

            ActivityTransactionDetail(
                transaction: transaction
            )
            .environmentObject(store)
        }
        .sheet(isPresented: $showRecurring) {

            ActivityRecurringView()
                .environmentObject(store)
        }
        .confirmationDialog(
            "Delete transaction?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {

            Button(
                "Delete transaction",
                role: .destructive
            ) {

                if let deletingTransaction {

                    store.deleteTransaction(
                        deletingTransaction.id
                    )

                    showUndo = true
                }

                deletingTransaction = nil
            }

            Button("Cancel", role: .cancel) {
                deletingTransaction = nil
            }

        } message: {

            Text(
                deletingTransaction?.recurrenceID != nil
                ? "Only this occurrence will be deleted. Future scheduled payments will remain active."
                : "This transaction will be removed from your balance and reports."
            )
        }
        .onAppear {
            store.processRecurringTransactions()
        }
    }

    // MARK: - Summary

    private var summarySection: some View {

        VStack(alignment: .leading, spacing: 16) {

            Text("FILTERED CASH FLOW")
                .font(.caption)
                .tracking(1.5)
                .foregroundStyle(.secondary)

            HStack {

                VStack(alignment: .leading, spacing: 6) {

                    Label(
                        "Income",
                        systemImage: "arrow.down.left"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    Text(
                        formattedTotal(total(for: .income))
                    )
                    .font(.title3.bold())
                    .foregroundStyle(SaveUpStyle.income)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 6) {

                    Label(
                        "Expenses",
                        systemImage: "arrow.up.right"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    Text(
                        formattedTotal(total(for: .expense))
                    )
                    .font(.title3.bold())
                    .foregroundStyle(SaveUpStyle.expense)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                }
            }

            Divider()

            HStack {

                Text("Net cash flow")
                    .font(.subheadline)

                Spacer()

                if let income = total(for: .income),
                   let expense = total(for: .expense) {

                    Text(store.money(income - expense))
                        .font(.headline)
                        .foregroundStyle(
                            income >= expense
                            ? SaveUpStyle.income
                            : SaveUpStyle.expense
                        )

                } else {

                    Text("Rate required")
                        .font(.caption)
                }
            }
        }
        .padding(.vertical, 8)
    }

    // MARK: - Period Selector

    private var periodSelector: some View {

        ScrollView(
            .horizontal,
            showsIndicators: false
        ) {

            HStack(spacing: 8) {

                ForEach(
                    ActivityPeriod.allCases,
                    id: \.self
                ) { item in

                    FinanceFilterChip(
                        title: item.rawValue,
                        selected: period == item
                    ) {

                        period = item

                        if item == .custom {
                            showFilters = true
                        }
                    }
                }
            }
        }
    }

    // MARK: - Transaction Row

    private func transactionRow(
        _ transaction: FinanceTransaction
    ) -> some View {

        let category = store.category(
            transaction.categoryID
        )

        return Button {

            detailTransaction = transaction

        } label: {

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
        }
        .buttonStyle(.plain)
        .swipeActions(
            edge: .trailing,
            allowsFullSwipe: false
        ) {

            Button(role: .destructive) {

                requestDelete(transaction)

            } label: {

                Label("Delete", systemImage: "trash")
            }

            Button {

                editingTransaction = transaction

            } label: {

                Label("Edit", systemImage: "pencil")
            }
            .tint(.blue)
        }
        .swipeActions(
            edge: .leading,
            allowsFullSwipe: false
        ) {

            Button {

                store.duplicateTransaction(
                    transaction.id
                )

            } label: {

                Label(
                    "Duplicate",
                    systemImage: "plus.square.on.square"
                )
            }
            .tint(SaveUpStyle.accent)
        }
        .contextMenu {

            Button {

                editingTransaction = transaction

            } label: {

                Label("Edit", systemImage: "pencil")
            }

            Button {

                store.duplicateTransaction(
                    transaction.id
                )

            } label: {

                Label(
                    "Duplicate",
                    systemImage: "plus.square.on.square"
                )
            }

            Button(role: .destructive) {

                requestDelete(transaction)

            } label: {

                Label("Delete", systemImage: "trash")
            }
        }
    }

    private func requestDelete(
        _ transaction: FinanceTransaction
    ) {

        deletingTransaction = transaction
        showDeleteConfirmation = true
    }

    // MARK: - Undo

    private var undoBanner: some View {

        HStack {

            Image(systemName: "checkmark.circle")

            Text("Transaction deleted")
                .font(.subheadline)

            Spacer()

            Button("Undo") {

                store.undoDelete()
                showUndo = false
            }
            .fontWeight(.bold)

            Button {

                showUndo = false

            } label: {

                Image(systemName: "xmark")
                    .font(.caption)
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .background(SaveUpStyle.accent)
        .clipShape(
            RoundedRectangle(cornerRadius: 14)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    // MARK: - Filters

    private var filterSheet: some View {

        NavigationStack {

            Form {

                Section("Date range") {

                    Picker("Period", selection: $period) {

                        ForEach(
                            ActivityPeriod.allCases,
                            id: \.self
                        ) { item in

                            Text(item.rawValue)
                                .tag(item)
                        }
                    }

                    if period == .custom {

                        DatePicker(
                            "From",
                            selection: $startDate,
                            in: ...endDate,
                            displayedComponents: .date
                        )

                        DatePicker(
                            "To",
                            selection: $endDate,
                            in: startDate...,
                            displayedComponents: .date
                        )
                    }
                }

                Section("Transaction filters") {

                    Picker(
                        "Type",
                        selection: $selectedKind
                    ) {

                        Text("All types")
                            .tag(nil as TransactionKind?)

                        ForEach(
                            [
                                TransactionKind.income,
                                .expense,
                                .transfer,
                                .refund,
                                .adjustment
                            ],
                            id: \.self
                        ) { kind in

                            Text(kind.rawValue)
                                .tag(Optional(kind))
                        }
                    }

                    Picker(
                        "Account",
                        selection: $selectedAccount
                    ) {

                        Text("All accounts")
                            .tag(nil as UUID?)

                        ForEach(store.accounts) { account in

                            Text(account.name)
                                .tag(Optional(account.id))
                        }
                    }

                    Picker(
                        "Category",
                        selection: $selectedCategory
                    ) {

                        Text("All categories")
                            .tag(nil as UUID?)

                        ForEach(store.categories) {
                            category in

                            Text(category.name)
                                .tag(Optional(category.id))
                        }
                    }
                }

                Section("Sort by") {

                    Picker("Order", selection: $sort) {

                        ForEach(
                            ActivitySort.allCases,
                            id: \.self
                        ) { item in

                            Text(item.rawValue)
                                .tag(item)
                        }
                    }

                    Text("Amount sorting uses your base currency. Transactions with missing exchange rates appear last.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section {

                    Button(
                        "Reset all filters",
                        role: .destructive
                    ) {
                        resetFilters()
                    }
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {

                ToolbarItem(
                    placement: .confirmationAction
                ) {

                    Button("Done") {
                        showFilters = false
                    }
                }
            }
        }
    }

    private func resetFilters() {

        search = ""
        period = .all
        sort = .newest

        selectedKind = nil
        selectedAccount = nil
        selectedCategory = nil
    }

    private var pendingPayments: [ActivityPendingPayment] {
        ActivityPendingPayment.pending(in: store)
    }
}

// MARK: - Transaction Details

struct ActivityTransactionDetail: View {

    @EnvironmentObject private var store: FinanceStore
    @Environment(\.dismiss) private var dismiss

    let transaction: FinanceTransaction

    @State private var showEdit = false
    @State private var showDelete = false

    private var current: FinanceTransaction {

        store.transactions.first {
            $0.id == transaction.id
        } ?? transaction
    }

    var body: some View {

        NavigationStack {

            Form {

                Section {

                    VStack(spacing: 14) {

                        Image(
                            systemName: SaveUpStyle.icon(
                                for: current.kind
                            )
                        )
                        .font(.system(size: 32))
                        .foregroundStyle(
                            SaveUpStyle.color(
                                for: current.kind
                            )
                        )

                        Text(
                            store.money(
                                current.amount,
                                currency: current.currency
                            )
                        )
                        .font(.largeTitle.bold())

                        Text(current.name)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                }

                Section("Details") {

                    LabeledContent(
                        "Type",
                        value: current.kind.rawValue
                    )

                    LabeledContent(
                        "Date",
                        value: current.date.formatted(
                            .dateTime.day().month().year()
                        )
                    )

                    LabeledContent(
                        "Account",
                        value: store.account(
                            current.accountID
                        )?.name ?? "Unknown"
                    )

                    if let destinationID =
                        current.destinationAccountID {

                        LabeledContent(
                            "Destination",
                            value: store.account(
                                destinationID
                            )?.name ?? "Unknown"
                        )
                    }

                    LabeledContent(
                        "Category",
                        value: store.category(
                            current.categoryID
                        )?.name ?? "Uncategorized"
                    )

                    LabeledContent(
                        "Currency",
                        value: current.currency
                    )

                    if current.recurrenceID != nil {

                        Label(
                            "Recurring transaction",
                            systemImage: "repeat"
                        )
                    }
                }

                if !current.notes.isEmpty {

                    Section("Notes") {
                        Text(current.notes)
                    }
                }

                if !current.tags.isEmpty {

                    Section("Tags") {
                        Text(
                            current.tags.joined(
                                separator: ", "
                            )
                        )
                    }
                }

                Section {

                    Button {

                        showEdit = true

                    } label: {

                        Label(
                            "Edit transaction",
                            systemImage: "pencil"
                        )
                    }

                    Button {

                        store.duplicateTransaction(
                            current.id
                        )

                        dismiss()

                    } label: {

                        Label(
                            "Duplicate transaction",
                            systemImage: "plus.square.on.square"
                        )
                    }

                    Button(role: .destructive) {

                        showDelete = true

                    } label: {

                        Label(
                            "Delete transaction",
                            systemImage: "trash"
                        )
                    }
                }
            }
            .navigationTitle("Transaction")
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

                ActivityEditForm(
                    transaction: current
                )
                .environmentObject(store)
            }
            .confirmationDialog(
                "Delete transaction?",
                isPresented: $showDelete,
                titleVisibility: .visible
            ) {

                Button("Delete", role: .destructive) {

                    store.deleteTransaction(current.id)
                    dismiss()
                }

                Button("Cancel", role: .cancel) {}
            }
        }
    }
}

// MARK: - Edit Transaction

struct ActivityEditForm: View {

    @EnvironmentObject private var store: FinanceStore
    @Environment(\.dismiss) private var dismiss

    @State private var draft: FinanceTransaction
    @State private var showError = false
    @State private var isSaving = false
    @State private var errorMessage = "Check the amount and selected accounts."
    private let originalTransaction: FinanceTransaction

    init(transaction: FinanceTransaction) {
        originalTransaction = transaction
        _draft = State(initialValue: transaction)
    }

    private var availableAccounts: [FinanceAccount] {

        store.accounts.filter {
            ((!$0.isArchived) || $0.id == draft.accountID)
            && (draft.kind != .transfer || $0.currency == draft.currency)
        }
    }

    private var currencyOptions: [String] {
        Array(Set(
            Locale.commonISOCurrencyCodes
            + store.accounts.map(\.currency)
            + [store.preferences.baseCurrency, draft.currency]
        )).sorted()
    }

    private var destinationAccount: FinanceAccount? {

        guard let id = draft.destinationAccountID
        else { return nil }

        return store.account(id)
    }

    var body: some View {

        NavigationStack {

            Form {

                Section("Amount") {

                    HStack {

                        Text(draft.currency)
                            .foregroundStyle(.secondary)

                        TextField(
                            "Amount",
                            value: $draft.amount,
                            format: .number
                        )
                        .keyboardType(.decimalPad)
                        .font(.largeTitle.bold())
                    }

                    if draft.kind != .transfer {
                        Picker("Currency", selection: $draft.currency) {
                            ForEach(currencyOptions, id: \.self) { code in
                                Text("\(code) · \(Locale.current.localizedString(forCurrencyCode: code) ?? code)")
                                    .tag(code)
                            }
                        }
                    }
                }

                Section("Details") {

                    TextField(
                        "Transaction name",
                        text: $draft.name
                    )

                    Picker(
                        "Account",
                        selection: $draft.accountID
                    ) {

                        ForEach(availableAccounts) {
                            account in

                            Text(account.name)
                                .tag(account.id)
                        }
                    }

                    if draft.kind == .transfer {

                        Picker(
                            "Destination",
                            selection:
                                $draft.destinationAccountID
                        ) {

                            Text("Select account")
                                .tag(nil as UUID?)

                            ForEach(
                                store.accounts.filter {
                                    $0.id != draft.accountID
                                    && (
                                        !$0.isArchived
                                        || $0.id ==
                                            draft.destinationAccountID
                                    )
                                }
                            ) { account in

                                Text(account.name)
                                    .tag(Optional(account.id))
                            }
                        }

                        if let destinationAccount,
                           destinationAccount.currency
                            != draft.currency {

                            TextField(
                                "Received amount",
                                value: Binding<Decimal>(
                                    get: {
                                        draft.destinationAmount
                                        ?? 0
                                    },
                                    set: {
                                        draft.destinationAmount = $0
                                    }
                                ),
                                format: .number
                            )
                            .keyboardType(.decimalPad)

                            Text(destinationAccount.currency)
                                .font(.caption)
                        }

                    } else {

                        CategoryPickerRow(
                            selection: $draft.categoryID,
                            kind: draft.kind
                        )
                    }

                    DatePicker(
                        "Date",
                        selection: $draft.date,
                        displayedComponents: .date
                    )
                    .disabled(draft.recurrenceID != nil)

                    if draft.recurrenceID != nil {

                        Text("The date is locked for recurring occurrences to prevent duplicate payments.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Notes") {

                    TextField(
                        "Notes",
                        text: $draft.notes,
                        axis: .vertical
                    )
                }

                Section {

                    Text("The entered amount stays in its selected currency. Account balances use the saved conversion rate for the transaction date.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Edit transaction")
            .navigationBarTitleDisplayMode(.inline)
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
                        Task { await saveChanges() }
                    }
                    .disabled(
                        isSaving
                        || draft.amount <= 0
                        || draft.name.trimmingCharacters(
                            in: .whitespacesAndNewlines
                        ).isEmpty
                    )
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

    @MainActor
    private func saveChanges() async {

        isSaving = true
        defer { isSaving = false }

        draft.name = draft.name.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        if draft.kind == .transfer {

            guard let destinationAccount,
                  destinationAccount.id != draft.accountID,
                  draft.amount > 0
            else {

                showError = true
                return
            }

            if destinationAccount.currency == draft.currency {

                draft.destinationAmount = draft.amount
                draft.exchangeRate = 1

            } else {

                guard let received = draft.destinationAmount,
                      received > 0
                else {

                    showError = true
                    return
                }

                draft.exchangeRate = received / draft.amount
            }

        } else if let sourceAccount = store.account(draft.accountID) {

            let canReuseSavedRate = draft.currency == originalTransaction.currency
                && draft.accountID == originalTransaction.accountID
                && Calendar.current.isDate(
                    draft.date,
                    inSameDayAs: originalTransaction.date
                )

            if canReuseSavedRate,
               let savedRate = originalTransaction.exchangeRate {
                draft.exchangeRate = savedRate
            } else {

                guard let accountRate = await store.exchangeRate(
                    from: draft.currency,
                    to: sourceAccount.currency,
                    asOf: draft.date
                ) else {
                    errorMessage = "A rate for \(draft.currency) to \(sourceAccount.currency) could not be found. Try again later or add a manual rate in Settings."
                    showError = true
                    return
                }

                draft.exchangeRate = accountRate
            }
        }

        if store.updateTransaction(draft) {

            dismiss()

        } else {

            showError = true
        }
    }
}

// MARK: - Pending Payment Model

private struct ActivityPendingPayment: Identifiable {

    let instruction: RecurringInstruction
    let date: Date

    var id: String {
        "\(instruction.id)-\(date.timeIntervalSince1970)"
    }

    @MainActor
    static func pending(
        in store: FinanceStore
    ) -> [ActivityPendingPayment] {

        let calendar = Calendar.current

        var result: [ActivityPendingPayment] = []

        for instruction in store.recurringInstructions
        where !instruction.isPaused
            && !instruction.automatic {

            for date in store.scheduledDates(
                for: instruction
            ) {

                let skipped =
                    instruction.skippedDates.contains {

                        calendar.isDate(
                            $0,
                            inSameDayAs: date
                        )
                    }

                let recorded =
                    store.transactions.contains {

                        $0.recurrenceID == instruction.id
                        && calendar.isDate(
                            $0.date,
                            inSameDayAs: date
                        )
                    }

                if !skipped && !recorded {

                    result.append(
                        ActivityPendingPayment(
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
}

// MARK: - Recurring Payments

struct ActivityRecurringView: View {

    @EnvironmentObject private var store: FinanceStore
    @Environment(\.dismiss) private var dismiss
    @State private var instructionToDelete: UUID?
    @State private var showDeleteConfirmation = false
    @State private var editingInstruction: RecurringInstruction?

    private var pending: [ActivityPendingPayment] {
        ActivityPendingPayment.pending(in: store)
    }

    var body: some View {

        NavigationStack {

            List {

                Section("Awaiting confirmation") {

                    if pending.isEmpty {

                        Text("No pending payments.")
                            .foregroundStyle(.secondary)
                    }

                    ForEach(pending) { item in

                        VStack(
                            alignment: .leading,
                            spacing: 12
                        ) {

                            HStack {

                                VStack(
                                    alignment: .leading,
                                    spacing: 5
                                ) {

                                    Text(item.instruction.name)
                                        .fontWeight(.medium)

                                    Text(
                                        item.date.formatted(
                                            .dateTime
                                                .day()
                                                .month()
                                                .year()
                                        )
                                    )
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Text(
                                    store.money(
                                        item.instruction.amount,
                                        currency:
                                            item.instruction.currency
                                    )
                                )
                                .fontWeight(.semibold)
                            }

                            Button {

                                store.confirmRecurringPayment(
                                    instructionID:
                                        item.instruction.id,
                                    date: item.date
                                )

                            } label: {

                                Label(
                                    "Confirm payment",
                                    systemImage: "checkmark.circle"
                                )
                                .font(.subheadline.weight(.medium))
                            }
                            .buttonStyle(.borderless)
                            .foregroundStyle(SaveUpStyle.income)

                            Button(role: .destructive) {
                                store.skipRecurringOccurrence(
                                    instructionID: item.instruction.id,
                                    date: item.date
                                )
                            } label: {
                                Label("Skip this date", systemImage: "forward.end")
                                    .font(.caption)
                            }
                            .buttonStyle(.borderless)
                        }
                        .padding(.vertical, 5)
                    }
                }

                Section("Recurring instructions") {

                    if store.recurringInstructions.isEmpty {

                        Text("No recurring instructions.")
                            .foregroundStyle(.secondary)
                    }

                    ForEach(
                        store.recurringInstructions
                    ) { instruction in

                        VStack(
                            alignment: .leading,
                            spacing: 8
                        ) {

                            HStack {

                                Text(instruction.name)
                                    .fontWeight(.medium)

                                Spacer()

                                Text(
                                    store.money(
                                        instruction.amount,
                                        currency:
                                            instruction.currency
                                    )
                                )
                            }

                            Text(
                                instruction.frequency.rawValue
                                + " · "
                                + (
                                    instruction.automatic
                                    ? "Automatic"
                                    : "Manual"
                                )
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)

                            if instruction.isPaused {

                                Label(
                                    "Paused",
                                    systemImage: "pause.circle"
                                )
                                .font(.caption)
                                .foregroundStyle(
                                    SaveUpStyle.warning
                                )
                            }

                            HStack {
                                Button {
                                    editingInstruction = instruction
                                } label: {
                                    Label("Edit schedule", systemImage: "pencil")
                                }
                                .font(.caption)
                                .buttonStyle(.borderless)

                                Spacer()

                                Button {
                                    var updated = instruction
                                    updated.isPaused.toggle()
                                    store.updateRecurringInstruction(updated)
                                } label: {
                                    Label(
                                        instruction.isPaused ? "Resume" : "Pause",
                                        systemImage: instruction.isPaused ? "play.fill" : "pause.fill"
                                    )
                                }
                                .font(.caption)
                                .buttonStyle(.borderless)

                                Button(role: .destructive) {
                                    instructionToDelete = instruction.id
                                    showDeleteConfirmation = true
                                } label: {
                                    Label("Delete schedule", systemImage: "trash")
                                }
                                .font(.caption)
                                .buttonStyle(.borderless)
                            }
                        }
                        .padding(.vertical, 5)
                    }
                }

                Section {

                    Button("Undo last deleted transaction") {
                        store.undoDelete()
                    }
                    .disabled(
                        store.lastDeletedTransaction == nil
                    )
                }
            }
            .navigationTitle("Recurring payments")
            .sheet(item: $editingInstruction) { instruction in
                RecurringInstructionEditor(instruction: instruction)
                    .environmentObject(store)
            }
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog(
                "Delete recurring schedule?",
                isPresented: $showDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("Delete schedule", role: .destructive) {
                    if let instructionToDelete {
                        store.deleteRecurringInstruction(instructionToDelete)
                    }
                    instructionToDelete = nil
                }
                Button("Cancel", role: .cancel) {
                    instructionToDelete = nil
                }
            } message: {
                Text("Previously recorded transactions will remain in Activity.")
            }
            .toolbar {

                ToolbarItem(
                    placement: .confirmationAction
                ) {

                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

struct RecurringInstructionEditor: View {

    @EnvironmentObject private var store: FinanceStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft: RecurringInstruction

    init(instruction: RecurringInstruction) {
        _draft = State(initialValue: instruction)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Payment") {
                    TextField("Name", text: $draft.name)
                    HStack {
                        Text(draft.currency)
                            .foregroundStyle(.secondary)
                        TextField("Amount", value: $draft.amount, format: .number)
                            .keyboardType(.decimalPad)
                    }
                    Picker("Repeat", selection: $draft.frequency) {
                        ForEach(RecurrenceRule.allCases.filter { $0 != .once }, id: \.self) { rule in
                            Text(rule.rawValue).tag(rule)
                        }
                    }

                    if draft.frequency == .weekly || draft.frequency == .biweekly {
                        WeekdayPicker(date: $draft.startDate)
                    }
                }

                Section("Schedule") {
                    DatePicker("Starts", selection: $draft.startDate, displayedComponents: .date)
                    Toggle("Automatically record", isOn: $draft.automatic)
                    Toggle("Set end date", isOn: Binding(
                        get: { draft.endDate != nil },
                        set: { draft.endDate = $0 ? (draft.endDate ?? draft.startDate) : nil }
                    ))
                    if let endDate = draft.endDate {
                        DatePicker("Ends", selection: Binding(
                            get: { endDate },
                            set: { draft.endDate = $0 }
                        ), in: draft.startDate..., displayedComponents: .date)
                    }
                }

                ReminderFormSection(
                    isOn: $draft.reminderEnabled,
                    daysBefore: $draft.reminderDaysBefore,
                    kind: draft.kind
                )
            }
            .navigationTitle("Edit schedule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let end = draft.endDate, end < draft.startDate {
                            draft.endDate = draft.startDate
                        }
                        store.updateRecurringInstruction(draft)
                        store.processRecurringTransactions()
                        dismiss()
                    }
                    .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draft.amount <= 0)
                }
            }
        }
    }
}


