
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Settings

struct SettingsView: View {

    @EnvironmentObject private var store: FinanceStore

    @State private var showExporter = false
    @State private var showImporter = false
    @State private var showRestoreConfirmation = false

    @State private var exportDocument = SaveUpExportDocument()
    @State private var exportType: UTType = .json
    @State private var exportName = "SaveUp-Backup"

    @State private var pendingBackup: Data?
    @State private var message = ""
    @State private var showMessage = false
    @State private var notificationsDenied = false
    @EnvironmentObject private var tour: TourController
    @Environment(\.dismiss) private var dismiss

    private var currencies: [String] {
        Array(Set(
            Locale.commonISOCurrencyCodes
            + store.accounts.map(\.currency)
            + [store.preferences.baseCurrency]
        )).sorted()
    }

    var body: some View {

        List {

            profileSection

            preferencesSection

            managementSection

            notificationsSection

            privacySection

            dataSection

            aboutSection
        }
        .navigationTitle("Settings")
        .fileExporter(
            isPresented: $showExporter,
            document: exportDocument,
            contentType: exportType,
            defaultFilename: exportName
        ) { result in

            switch result {

            case .success:
                notify("Your file was exported successfully.")

            case .failure(let error):
                notify(error.localizedDescription)
            }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.json]
        ) { result in

            importBackup(result)
        }
        .confirmationDialog(
            "Restore backup?",
            isPresented: $showRestoreConfirmation,
            titleVisibility: .visible
        ) {

            Button(
                "Replace current data",
                role: .destructive
            ) {

                restoreBackup()
            }

            Button("Cancel", role: .cancel) {
                pendingBackup = nil
            }

        } message: {

            Text("Restoring a backup replaces your current SaveUp data. Export your current data first if you want to keep it.")
        }
        .alert(
            "SaveUp",
            isPresented: $showMessage
        ) {

            Button("OK", role: .cancel) {}

        } message: {

            Text(message)
        }
    }

    // MARK: - Profile

    private var profileSection: some View {

        Section {

            HStack(spacing: 16) {

                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 64, height: 64)
                    .background(SaveUpStyle.accent)
                    .clipShape(
                        RoundedRectangle(cornerRadius: 18)
                    )

                VStack(alignment: .leading, spacing: 5) {

                    Text("SaveUp")
                        .font(.title2.bold())

                    Text("Your money, your future.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Text("Personal Finance")
                        .font(.caption2)
                        .foregroundStyle(SaveUpStyle.accent)
                }
            }
            .padding(.vertical, 10)
        }
    }

    // MARK: - Preferences

    private var preferencesSection: some View {

        Section("Preferences") {

            Picker(
                selection: Binding<String>(
                    get: {
                        store.preferences.baseCurrency
                    },
                    set: { value in

                        var preferences = store.preferences
                        preferences.baseCurrency = value
                        store.updatePreferences(preferences)
                    }
                )
            ) {

                ForEach(
                    Array(
                        Set(
                            currencies
                            + [store.preferences.baseCurrency]
                        )
                    ).sorted(),
                    id: \.self
                ) { currency in

                    Text(currency)
                        .tag(currency)
                }

            } label: {

                Label(
                    "Display currency",
                    systemImage: "dollarsign.circle"
                )
            }

            Picker(
                selection: Binding<FinanceTheme>(
                    get: { store.preferences.theme },
                    set: { value in
                        var preferences = store.preferences
                        preferences.theme = value
                        store.updatePreferences(preferences)
                    }
                )
            ) {
                ForEach(FinanceTheme.allCases, id: \.self) { theme in
                    Text(theme.rawValue).tag(theme)
                }
            } label: {
                Label("Appearance", systemImage: "circle.lefthalf.filled")
            }
            .accessibilityIdentifier("appearancePicker")

            LabeledContent {

                Text("English")
                    .foregroundStyle(.secondary)

            } label: {

                Label(
                    "Language",
                    systemImage: "globe"
                )
            }

            Text("The display currency is used for combined balances and analytics. Individual account and transaction currencies remain unchanged.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Management

    private var managementSection: some View {

        Section("Manage finances") {

            NavigationLink {

                SettingsCategoriesView()

            } label: {

                Label(
                    "Categories",
                    systemImage: "square.grid.2x2"
                )
            }

            NavigationLink {

                SettingsExchangeRatesView()

            } label: {

                Label(
                    "Exchange rates",
                    systemImage: "arrow.left.arrow.right"
                )
            }

            NavigationLink {

                SettingsRecurringOverview()

            } label: {

                Label(
                    "Recurring payments",
                    systemImage: "repeat"
                )
            }

            NavigationLink {

                AccountsView()

            } label: {

                Label(
                    "Accounts",
                    systemImage: "wallet.pass"
                )
            }
        }
    }

    // MARK: - Notifications

    private var notificationsSection: some View {

        Section {
            Toggle(
                isOn: Binding<Bool>(
                    get: { store.preferences.notificationsEnabled },
                    set: { value in
                        if value {
                            Task {
                                let allowed = await store.enableReminders()
                                notificationsDenied = !allowed
                            }
                        } else {
                            var preferences = store.preferences
                            preferences.notificationsEnabled = false
                            store.updatePreferences(preferences)
                        }
                    }
                )
            ) {
                Label("Payment reminders", systemImage: "bell.badge")
            }
            .accessibilityIdentifier("notificationsToggle")

            if notificationsDenied {
                Button("Allow notifications in iOS Settings") {
                    ReminderScheduler.openSystemSettings()
                }
            }

            let count = store.recurringInstructions
                .filter { $0.reminderEnabled }.count
            LabeledContent(
                "Plans with reminders",
                value: "\(count)"
            )
        } header: {
            Text("Notifications")
        } footer: {
            Text("Turn on \"Remind me\" in a recurring income or expense (for example your salary) to get a notification at 9:00 on the day.")
        }
        .task {
            let denied = await ReminderScheduler.isDenied()
            notificationsDenied = store.preferences.notificationsEnabled && denied
        }
    }

    // MARK: - Privacy

    private var privacySection: some View {

        Section("Privacy") {

            Toggle(
                isOn: Binding<Bool>(
                    get: {
                        store.preferences.hideBalances
                    },
                    set: { value in

                        var preferences = store.preferences
                        preferences.hideBalances = value
                        store.updatePreferences(preferences)
                    }
                )
            ) {

                Label(
                    "Hide balances",
                    systemImage: "eye.slash"
                )
            }

            Label(
                "Local data storage",
                systemImage: "iphone"
            )

            Text("Your financial records are stored locally. Hiding balances is a visual privacy feature, not an app lock or encryption setting.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Data

    private var dataSection: some View {

        Section("Data and backup") {

            Button {

                exportBackup()

            } label: {

                Label(
                    "Export full backup",
                    systemImage: "square.and.arrow.up"
                )
            }

            Button {

                showImporter = true

            } label: {

                Label(
                    "Restore from backup",
                    systemImage: "square.and.arrow.down"
                )
            }

            Button {

                exportCSV()

            } label: {

                Label(
                    "Export transactions as CSV",
                    systemImage: "tablecells"
                )
            }

            LabeledContent(
                "Transactions",
                value: "\(store.transactions.count)"
            )

            LabeledContent(
                "Accounts",
                value: "\(store.accounts.count)"
            )

            LabeledContent(
                "Savings goals",
                value: "\(store.goals.count)"
            )

            Text("SaveUp also keeps a rolling on-device recovery copy. Backup and CSV files may contain sensitive financial information; store exported copies securely.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - About

    private var aboutSection: some View {

        Section("About") {

            LabeledContent(
                "App",
                value: "SaveUp"
            )

            LabeledContent(
                "Version",
                value: Bundle.main.object(
                    forInfoDictionaryKey:
                        "CFBundleShortVersionString"
                ) as? String ?? "1.0"
            )

            LabeledContent(
                "Storage",
                value: "On-device"
            )

            Button {
                tour.replayRequested = true
                dismiss()
            } label: {
                Label("How to use SaveUp (guided tour)", systemImage: "questionmark.circle")
            }
            .accessibilityIdentifier("showGuide")

            Text("SaveUp is a personal finance tracking and planning tool. Financial projections are estimates and do not guarantee future returns.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Backup

    private func exportBackup() {

        do {

            let data = try store.exportBackup()

            exportDocument = SaveUpExportDocument(
                data: data
            )

            exportType = .json
            exportName = "SaveUp-Backup"
            showExporter = true

        } catch {

            notify(error.localizedDescription)
        }
    }

    private func importBackup(
        _ result: Result<URL, Error>
    ) {

        do {

            let url = try result.get()

            let accessing =
                url.startAccessingSecurityScopedResource()

            defer {

                if accessing {
                    url.stopAccessingSecurityScopedResource()
                }
            }

            pendingBackup = try Data(
                contentsOf: url
            )

            showRestoreConfirmation = true

        } catch {

            notify(error.localizedDescription)
        }
    }

    private func restoreBackup() {

        guard let data = pendingBackup else {
            return
        }

        do {

            try store.restoreBackup(data)

            pendingBackup = nil

            notify("Your backup was restored successfully.")

        } catch {

            pendingBackup = nil

            notify(error.localizedDescription)
        }
    }

    // MARK: - CSV

    private func csvField(
        _ value: String
    ) -> String {

        var safeValue = value

        if let first = safeValue.first,
           ["=", "+", "-", "@"].contains(
                String(first)
           ) {

            safeValue = "'" + safeValue
        }

        return "\""
            + safeValue.replacingOccurrences(
                of: "\"",
                with: "\"\""
            )
            + "\""
    }

    private func exportCSV() {

        var rows = [
            "Date,Name,Type,Amount,Currency,Account,Category,Destination,Received Amount,Notes"
        ]

        let formatter = ISO8601DateFormatter()

        for transaction in store.transactions {

            let account = store.account(
                transaction.accountID
            )?.name ?? ""

            let category = store.category(
                transaction.categoryID
            )?.name ?? ""

            let destination =
                transaction.destinationAccountID.flatMap {
                    store.account($0)?.name
                } ?? ""

            let received =
                transaction.destinationAmount.map {
                    NSDecimalNumber(
                        decimal: $0
                    ).stringValue
                } ?? ""

            let row = [

                formatter.string(
                    from: transaction.date
                ),

                transaction.name,

                transaction.kind.rawValue,

                NSDecimalNumber(
                    decimal: transaction.amount
                ).stringValue,

                transaction.currency,

                account,

                category,

                destination,

                received,

                transaction.notes
            ]
            .map { csvField($0) }
            .joined(separator: ",")

            rows.append(row)
        }

        let csv = "\u{FEFF}"
            + rows.joined(separator: "\r\n")

        exportDocument = SaveUpExportDocument(
            data: Data(csv.utf8)
        )

        exportType = .commaSeparatedText
        exportName = "SaveUp-Transactions"
        showExporter = true
    }

    private func notify(
        _ text: String
    ) {

        message = text
        showMessage = true
    }
}

// MARK: - Export Document

struct SaveUpExportDocument: FileDocument {

    static var readableContentTypes: [UTType] {
        [.json, .commaSeparatedText]
    }

    static var writableContentTypes: [UTType] {
        [.json, .commaSeparatedText]
    }

    var data: Data

    init(data: Data = Data()) {

        self.data = data
    }

    init(
        configuration: ReadConfiguration
    ) throws {

        data =
            configuration.file.regularFileContents
            ?? Data()
    }

    func fileWrapper(
        configuration: WriteConfiguration
    ) throws -> FileWrapper {

        FileWrapper(
            regularFileWithContents: data
        )
    }
}

// MARK: - Categories

struct SettingsCategoriesView: View {

    @EnvironmentObject private var store: FinanceStore

    @State private var showAdd = false
    @State private var editingCategory: FinanceCategory?

    private var activeCategories: [FinanceCategory] {

        store.categories.filter {
            !$0.isArchived
        }
    }

    private var archivedCategories: [FinanceCategory] {

        store.categories.filter {
            $0.isArchived
        }
    }

    var body: some View {

        List {

            categorySection(
                title: "Income categories",
                kind: .income
            )

            categorySection(
                title: "Expense categories",
                kind: .expense
            )

            if !archivedCategories.isEmpty {

                Section("Archived categories") {

                    ForEach(archivedCategories) { category in

                        HStack {

                            Label(
                                category.name,
                                systemImage: category.icon
                            )

                            Spacer()

                            Button("Restore") {

                                var restored = category
                                restored.isArchived = false

                                store.updateCategory(restored)
                            }
                            .buttonStyle(.borderless)
                            .font(.caption)
                        }
                    }
                }
            }
        }
        .navigationTitle("Categories")
        .toolbar {

            ToolbarItem(
                placement: .topBarTrailing
            ) {

                Button {

                    showAdd = true

                } label: {

                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                }
                .tint(SaveUpStyle.accent)
            }
        }
        .sheet(isPresented: $showAdd) {

            SettingsCategoryEditor()
                .environmentObject(store)
        }
        .sheet(item: $editingCategory) { category in

            SettingsCategoryEditor(
                category: category
            )
            .environmentObject(store)
        }
    }

    private func categorySection(
        title: String,
        kind: TransactionKind
    ) -> some View {

        Section(title) {

            ForEach(
                activeCategories.filter {
                    $0.kind == kind
                }
            ) { category in

                Button {

                    editingCategory = category

                } label: {

                    HStack(spacing: 12) {

                        Image(systemName: category.icon)
                            .foregroundStyle(
                                SaveUpStyle.color(for: kind)
                            )
                            .frame(width: 30)

                        Text(category.name)
                            .foregroundStyle(.primary)

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .swipeActions(
                    edge: .trailing,
                    allowsFullSwipe: false
                ) {

                    Button(role: .destructive) {

                        store.archiveCategory(
                            category.id
                        )

                    } label: {

                        Label(
                            "Archive",
                            systemImage: "archivebox"
                        )
                    }
                }
            }
        }
    }
}

// MARK: - Category Editor

struct SettingsCategoryEditor: View {

    @EnvironmentObject private var store: FinanceStore
    @Environment(\.dismiss) private var dismiss

    private let original: FinanceCategory?

    @State private var name = ""
    @State private var icon = "tag.fill"
    @State private var kind: TransactionKind = .expense

    private let icons = [

        "tag.fill",
        "cart.fill",
        "fork.knife",
        "cup.and.saucer.fill",
        "house.fill",
        "car.fill",
        "bus.fill",
        "airplane",
        "heart.fill",
        "cross.case.fill",
        "graduationcap.fill",
        "book.fill",
        "bag.fill",
        "tshirt.fill",
        "gift.fill",
        "creditcard.fill",
        "banknote.fill",
        "briefcase.fill",
        "laptopcomputer",
        "dumbbell.fill",
        "pawprint.fill",
        "gamecontroller.fill",
        "music.note",
        "phone.fill",
        "wifi",
        "bolt.fill",
        "chart.line.uptrend.xyaxis",
        "ellipsis.circle.fill"
    ]

    init(
        category: FinanceCategory? = nil
    ) {

        original = category
    }

    var body: some View {

        NavigationStack {

            Form {

                Section("Category details") {

                    TextField(
                        "Category name",
                        text: $name
                    )

                    Picker(
                        "Type",
                        selection: $kind
                    ) {

                        Text("Income")
                            .tag(TransactionKind.income)

                        Text("Expense")
                            .tag(TransactionKind.expense)
                    }
                    .disabled(original != nil)
                }

                Section("Choose an icon") {

                    LazyVGrid(
                        columns: Array(
                            repeating: GridItem(.flexible()),
                            count: 5
                        ),
                        spacing: 12
                    ) {

                        ForEach(
                            icons,
                            id: \.self
                        ) { item in

                            Button {

                                icon = item

                            } label: {

                                Image(systemName: item)
                                    .font(.title3)
                                    .frame(
                                        maxWidth: .infinity
                                    )
                                    .frame(height: 48)
                                    .foregroundStyle(
                                        icon == item
                                        ? Color.white
                                        : SaveUpStyle.accent
                                    )
                                    .background(
                                        icon == item
                                        ? SaveUpStyle.accent
                                        : SaveUpStyle.accent.opacity(0.08)
                                    )
                                    .clipShape(
                                        RoundedRectangle(
                                            cornerRadius: 12
                                        )
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 8)
                }
            }
            .navigationTitle(
                original == nil
                ? "New category"
                : "Edit category"
            )
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {

                if let category = original {

                    name = category.name
                    icon = category.icon
                    kind = category.kind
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

                        saveCategory()
                    }
                    .disabled(
                        name.trimmingCharacters(
                            in: .whitespacesAndNewlines
                        ).isEmpty
                    )
                }
            }
        }
    }

    private func saveCategory() {

        let cleanName = name.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        if var category = original {

            category.name = cleanName
            category.icon = icon

            store.updateCategory(category)

        } else {

            let category = FinanceCategory(
                name: cleanName,
                icon: icon,
                kind: kind
            )

            store.addCategory(category)
        }

        dismiss()
    }
}

// MARK: - Exchange Rates

struct SettingsExchangeRatesView: View {

    private static let maxVisibleRates = 200

    @EnvironmentObject private var store: FinanceStore

    @State private var showAdd = false

    var body: some View {

        List {

            Section {

                Text("SaveUp refreshes daily reference rates automatically. Reports use the rate effective on each transaction date; account balances use the latest available rate. Reference rates are estimates and may differ from official accounting rates or bank/card settlement rates. You can add a manual correction below.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if let latest = store.database.exchangeRates
                    .filter({ $0.source == "Frankfurter" })
                    .map(\.date)
                    .max() {
                    Text("Latest rates: \(latest.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let error = store.exchangeRateError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(SaveUpStyle.expense)
                }
            }

            Section("Saved exchange rates") {

                if store.database.exchangeRates.isEmpty {

                    Text("No exchange rates added.")
                        .foregroundStyle(.secondary)
                }

                if store.database.exchangeRates.count > Self.maxVisibleRates {

                    Text("Showing the latest \(Self.maxVisibleRates) of \(store.database.exchangeRates.count) saved rates.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                ForEach(
                    Array(
                        store.database.exchangeRates
                            .sorted {
                                $0.date > $1.date
                            }
                            .prefix(Self.maxVisibleRates)
                            .enumerated()
                    ),
                    id: \.element.id
                ) { item in

                    let rate = item.element

                    VStack(alignment: .leading, spacing: 8) {

                        Text(
                            rate.baseCurrency
                            + " → "
                            + rate.targetCurrency
                        )
                        .font(.headline)

                        Text(
                            "1 "
                            + rate.baseCurrency
                            + " = "
                            + NSDecimalNumber(
                                decimal: rate.rate
                            ).stringValue
                            + " "
                            + rate.targetCurrency
                        )
                        .font(.subheadline)

                        Text(
                            rate.date.formatted(
                                .dateTime.day().month().year()
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)

                        if rate.source == "Manual" {
                            Text("Manual rate · swipe to delete")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if rate.source == "Manual" {
                            Button(role: .destructive) {
                                store.deleteExchangeRate(rate.id)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Exchange rates")
        .toolbar {

            ToolbarItem(placement: .topBarLeading) {
                Button {
                    Task { await store.refreshExchangeRates(force: true) }
                } label: {
                    if store.isRefreshingRates {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .disabled(store.isRefreshingRates)
                .accessibilityLabel("Refresh exchange rates")
            }

            ToolbarItem(
                placement: .topBarTrailing
            ) {

                Button {

                    showAdd = true

                } label: {

                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                }
            }
        }
        .sheet(isPresented: $showAdd) {

            SettingsRateEditor()
                .environmentObject(store)
        }
    }
}

// MARK: - Exchange Rate Editor

struct SettingsRateEditor: View {

    @EnvironmentObject private var store: FinanceStore
    @Environment(\.dismiss) private var dismiss

    @State private var from = "EUR"
    @State private var to = "TRY"

    @State private var rate: Decimal = 0
    @State private var date = Date()

    private var standardCurrencies: [String] {
        Locale.commonISOCurrencyCodes
    }

    private var currencies: [String] {

        Array(
            Set(
                standardCurrencies
                + store.accounts.map {
                    $0.currency
                }
                + [store.preferences.baseCurrency]
            )
        )
        .sorted()
    }

    var body: some View {

        NavigationStack {

            Form {

                Section("Currency pair") {

                    Picker(
                        "From",
                        selection: $from
                    ) {

                        ForEach(
                            currencies,
                            id: \.self
                        ) { currency in

                            Text(currency)
                                .tag(currency)
                        }
                    }

                    Picker(
                        "To",
                        selection: $to
                    ) {

                        ForEach(
                            currencies,
                            id: \.self
                        ) { currency in

                            Text(currency)
                                .tag(currency)
                        }
                    }
                }

                Section("Exchange rate") {

                    TextField(
                        "Rate",
                        value: $rate,
                        format: .number
                    )
                    .keyboardType(.decimalPad)

                    DatePicker(
                        "Effective date",
                        selection: $date,
                        in: ...Date(),
                        displayedComponents: .date
                    )

                    Text(
                        "1 "
                        + from
                        + " = "
                        + NSDecimalNumber(
                            decimal: rate
                        ).stringValue
                        + " "
                        + to
                    )
                    .font(.headline)
                }

                Section {

                    Text("Enter the amount of the target currency equal to one unit of the source currency.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Add exchange rate")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {

                to = store.preferences.baseCurrency

                if from == to {
                    from = "USD"
                }

                if from == to {
                    from = "EUR"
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

                        let exchangeRate =
                            FinanceExchangeRate(
                                baseCurrency: from,
                                targetCurrency: to,
                                rate: rate,
                                date: Calendar.current.startOfDay(
                                    for: date
                                ),
                                source: "Manual"
                            )

                        store.addExchangeRate(
                            exchangeRate
                        )

                        dismiss()
                    }
                    .disabled(
                        from == to || rate <= 0
                    )
                }
            }
        }
    }
}

// MARK: - Recurring Overview

struct SettingsRecurringOverview: View {

    @EnvironmentObject private var store: FinanceStore

    @State private var showProcessed = false

    var body: some View {

        List {

            Section {

                Button {

                    store.processRecurringTransactions()

                    showProcessed = true

                } label: {

                    Label(
                        "Process automatic payments",
                        systemImage: "arrow.clockwise"
                    )
                }

                Text("Automatic recurring transactions are processed using their saved schedules. Manual payments require confirmation in Activity.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Recurring schedules") {

                if store.recurringInstructions.isEmpty {

                    Text("No recurring payments.")
                        .foregroundStyle(.secondary)
                }

                ForEach(
                    store.recurringInstructions
                ) { instruction in

                    VStack(alignment: .leading, spacing: 8) {

                        HStack {

                            Text(instruction.name)
                                .font(.headline)

                            Spacer()

                            Text(
                                store.money(
                                    instruction.amount,
                                    currency: instruction.currency
                                )
                            )
                            .font(.subheadline.weight(.semibold))
                        }

                        Text(
                            instruction.frequency.rawValue
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)

                        HStack {

                            Label(
                                instruction.automatic
                                ? "Automatic"
                                : "Manual",
                                systemImage:
                                    instruction.automatic
                                    ? "bolt.fill"
                                    : "hand.tap"
                            )

                            if instruction.isPaused {

                                Text("Paused")
                                    .foregroundStyle(
                                        SaveUpStyle.warning
                                    )
                            }
                        }
                        .font(.caption)

                        if instruction.isSubscription {

                            Label(
                                "Subscription",
                                systemImage: "repeat"
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
        }
        .navigationTitle("Recurring payments")
        .alert(
            "Processing finished",
            isPresented: $showProcessed
        ) {

            Button("OK", role: .cancel) {}

        } message: {

            Text("Check Activity for recorded transactions and pending manual payments.")
        }
    }
}
