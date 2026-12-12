
import SwiftUI

// MARK: - Category Picker

struct CategoryPickerRow: View {

    @EnvironmentObject private var store: FinanceStore
    @Binding var selection: UUID?

    let kind: TransactionKind

    @State private var showingNewCategory = false

    private var categoryKind: TransactionKind {
        kind == .refund ? .expense : kind
    }

    private var categories: [FinanceCategory] {
        store.categories.filter {
            $0.kind == categoryKind
            && (!$0.isArchived || $0.id == selection)
        }
    }

    private var selectedCategory: FinanceCategory? {
        categories.first { $0.id == selection }
    }

    var body: some View {
        Menu {
            Button {
                selection = nil
            } label: {
                Label("Uncategorized", systemImage: "circle.slash")
            }

            if !categories.isEmpty {
                Divider()
            }

            ForEach(categories) { category in
                Button {
                    selection = category.id
                } label: {
                    if selection == category.id {
                        Label(category.name, systemImage: "checkmark")
                    } else {
                        Label(category.name, systemImage: category.icon)
                    }
                }
            }

            Divider()

            Button {
                showingNewCategory = true
            } label: {
                Label("Add category…", systemImage: "plus.circle")
            }
        } label: {
            HStack {
                Text("Category")
                    .foregroundStyle(.primary)

                Spacer()

                if let selectedCategory {
                    Label(
                        selectedCategory.name,
                        systemImage: selectedCategory.icon
                    )
                    .foregroundStyle(.secondary)
                } else {
                    Text("Uncategorized")
                        .foregroundStyle(.secondary)
                }

                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showingNewCategory) {
            NewCategorySheet(kind: categoryKind) { category in
                store.addCategory(category)
                selection = category.id
            }
            .environmentObject(store)
        }
    }
}

private struct NewCategorySheet: View {

    @Environment(\.dismiss) private var dismiss

    let kind: TransactionKind
    let onSave: (FinanceCategory) -> Void

    @State private var name = ""

    private var cleanName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSave: Bool {
        !cleanName.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Category name") {
                    TextField("e.g. Gifts", text: $name)
                        .textInputAutocapitalization(.words)
                }

                Section {
                    Text("This category will be available for future \(kind == .income ? "income" : "expenses").")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("New category")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let category = FinanceCategory(
                            name: cleanName,
                            icon: kind == .income ? "plus.circle" : "tag",
                            kind: kind
                        )
                        onSave(category)
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
        }
    }
}

struct FinanceCurrencyPicker: View {

    @EnvironmentObject private var store: FinanceStore
    @State private var showingPicker = false

    var body: some View {
        Button {
            showingPicker = true
        } label: {
            HStack(spacing: 5) {
                Text(store.preferences.baseCurrency)
                    .font(.subheadline.weight(.semibold))
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(SaveUpStyle.cardBackground)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Display currency, \(store.preferences.baseCurrency)")
        .sheet(isPresented: $showingPicker) {
            CurrencySelectionSheet()
                .environmentObject(store)
        }
    }
}

private struct CurrencySelectionSheet: View {

    @EnvironmentObject private var store: FinanceStore
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var currencies: [String] {
        let all = Set(
            Locale.commonISOCurrencyCodes
            + store.accounts.map(\.currency)
            + [store.preferences.baseCurrency]
        )
        return all.filter { code in
            search.isEmpty
            || code.localizedCaseInsensitiveContains(search)
            || (Locale.current.localizedString(forCurrencyCode: code)?
                .localizedCaseInsensitiveContains(search) ?? false)
        }.sorted()
    }

    var body: some View {
        NavigationStack {
            List(currencies, id: \.self) { code in
                Button {
                    var preferences = store.preferences
                    preferences.baseCurrency = code
                    store.updatePreferences(preferences)
                    dismiss()
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(code).fontWeight(.semibold)
                            Text(Locale.current.localizedString(forCurrencyCode: code) ?? code)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if code == store.preferences.baseCurrency {
                            Image(systemName: "checkmark")
                                .foregroundStyle(SaveUpStyle.accent)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .searchable(text: $search, prompt: "Search currencies")
            .navigationTitle("Display currency")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Design System

enum SaveUpStyle {

    /// The fixed brand green (net worth card, icon).
    static let brand = Color(
        red: 0.12,
        green: 0.36,
        blue: 0.28
    )

    /// Brand green for text, icons and buttons. A lighter shade in dark
    /// mode keeps it readable on dark backgrounds.
    static let accent = Color(
        uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.30, green: 0.68, blue: 0.52, alpha: 1)
                : UIColor(red: 0.12, green: 0.36, blue: 0.28, alpha: 1)
        }
    )

    static let income = Color(
        red: 0.16,
        green: 0.52,
        blue: 0.38
    )

    static let expense = Color(
        red: 0.76,
        green: 0.30,
        blue: 0.29
    )

    static let warning = Color(
        red: 0.85,
        green: 0.59,
        blue: 0.23
    )

    static let transfer = Color(
        red: 0.30,
        green: 0.45,
        blue: 0.68
    )

    static let cardBackground = Color(
        uiColor: .secondarySystemGroupedBackground
    )

    static let pageBackground = Color(
        uiColor: .systemGroupedBackground
    )

    static let cornerRadius: CGFloat = 18
    static let spacing: CGFloat = 20

    static func color(
        for kind: TransactionKind
    ) -> Color {

        switch kind {
        case .income, .refund:
            return income
        case .expense:
            return expense
        case .transfer:
            return transfer
        case .adjustment:
            return .secondary
        }
    }

    static func icon(
        for kind: TransactionKind
    ) -> String {

        switch kind {
        case .income:
            return "arrow.down.left"
        case .expense:
            return "arrow.up.right"
        case .transfer:
            return "arrow.left.arrow.right"
        case .refund:
            return "arrow.uturn.backward"
        case .adjustment:
            return "slider.horizontal.3"
        }
    }
}

// MARK: - Card Modifier

struct FinanceCardModifier: ViewModifier {

    func body(content: Content) -> some View {

        content
            .padding(18)
            .frame(
                maxWidth: .infinity,
                alignment: .leading
            )
            .background(
                SaveUpStyle.cardBackground
            )
            .clipShape(
                RoundedRectangle(
                    cornerRadius: SaveUpStyle.cornerRadius
                )
            )
            .overlay {
                RoundedRectangle(
                    cornerRadius: SaveUpStyle.cornerRadius
                )
                .strokeBorder(
                    Color.primary.opacity(0.05),
                    lineWidth: 1
                )
            }
    }
}

extension View {

    func financeCard() -> some View {
        modifier(FinanceCardModifier())
    }
}

// MARK: - Section Header

struct FinanceSectionHeader: View {

    let title: String
    var subtitle: String? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {

        HStack(alignment: .center) {

            VStack(alignment: .leading, spacing: 5) {

                Text(title)
                    .font(.title3.weight(.semibold))

                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            if let actionTitle, let action {

                Button(actionTitle, action: action)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(SaveUpStyle.accent)
            }
        }
    }
}

// MARK: - Primary Button

struct FinancePrimaryButton: View {

    let title: String
    var icon: String? = nil
    var disabled: Bool = false
    let action: () -> Void

    var body: some View {

        Button(action: action) {

            HStack(spacing: 10) {

                if let icon {
                    Image(systemName: icon)
                }

                Text(title)
                    .fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .foregroundStyle(.white)
            .background(
                disabled
                    ? Color.gray
                    : SaveUpStyle.accent
            )
            .clipShape(
                RoundedRectangle(cornerRadius: 14)
            )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

// MARK: - Balance Card

struct FinanceBalanceCard: View {

    let title: String
    let amount: String

    var subtitle: String? = nil
    var hidden: Bool = false
    var onToggleVisibility: (() -> Void)? = nil

    var body: some View {

        VStack(alignment: .leading, spacing: 16) {

            HStack {

                Text(title.uppercased())
                    .font(.caption.weight(.medium))
                    .tracking(2)
                    .opacity(0.75)

                Spacer()

                if let onToggleVisibility {

                    Button(action: onToggleVisibility) {

                        Image(
                            systemName: hidden
                                ? "eye.slash"
                                : "eye"
                        )
                        .font(.title3)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        hidden
                            ? "Show balance"
                            : "Hide balance"
                    )
                }
            }

            Text(hidden ? "••••••" : amount)
                .font(
                    .system(
                        size: 40,
                        weight: .semibold
                    )
                )
                .tracking(-1.5)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.45)

            if let subtitle {

                Text(subtitle)
                    .font(.caption)
                    .opacity(0.75)
            }
        }
        .foregroundStyle(.white)
        .padding(24)
        .frame(
            maxWidth: .infinity,
            alignment: .leading
        )
        .background {

            LinearGradient(
                colors: [
                    SaveUpStyle.brand,
                    Color(
                        red: 0.07,
                        green: 0.25,
                        blue: 0.19
                    )
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        .clipShape(
            RoundedRectangle(cornerRadius: 24)
        )
    }
}

// MARK: - Metric Card

struct FinanceMetricCard: View {

    let title: String
    let value: String

    var icon: String? = nil
    var color: Color = .primary
    var detail: String? = nil

    var body: some View {

        VStack(alignment: .leading, spacing: 12) {

            if let icon {

                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(color)
            }

            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(value)
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.5)

            if let detail {

                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(
            maxWidth: .infinity,
            alignment: .leading
        )
        .financeCard()
    }
}

// MARK: - Quick Action

struct FinanceQuickAction: View {

    let title: String
    let icon: String
    var color: Color = SaveUpStyle.accent
    let action: () -> Void

    var body: some View {

        Button(action: action) {

            VStack(spacing: 10) {

                Image(systemName: icon)
                    .font(.system(size: 22))
                    .frame(width: 50, height: 50)
                    .foregroundStyle(color)
                    .background(color.opacity(0.10))
                    .clipShape(
                        RoundedRectangle(cornerRadius: 16)
                    )

                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Progress Bar

struct FinanceProgressBar: View {

    let progress: Double

    var color: Color = SaveUpStyle.accent
    var height: CGFloat = 8

    private var safeProgress: Double {

        guard progress.isFinite else { return 0 }

        return min(max(progress, 0), 1)
    }

    var body: some View {

        GeometryReader { geometry in

            ZStack(alignment: .leading) {

                Capsule()
                    .fill(Color.primary.opacity(0.07))

                Capsule()
                    .fill(color)
                    .frame(
                        width: geometry.size.width
                            * CGFloat(safeProgress)
                    )
            }
        }
        .frame(height: height)
        .accessibilityLabel("Progress")
        .accessibilityValue(
            safeProgress.formatted(
                .percent.precision(.fractionLength(0))
            )
        )
    }
}

// MARK: - Transaction Row

struct FinanceTransactionRow: View {

    let transaction: FinanceTransaction
    let categoryName: String
    let categoryIcon: String
    let accountName: String
    let formattedAmount: String

    private var color: Color {
        SaveUpStyle.color(for: transaction.kind)
    }

    private var signedAmount: String {

        switch transaction.kind {

        case .income, .refund:
            return "+" + formattedAmount

        case .expense:
            return "−" + formattedAmount

        case .transfer, .adjustment:
            return formattedAmount
        }
    }

    var body: some View {

        HStack(spacing: 13) {

            Image(systemName: categoryIcon)
                .font(.system(size: 19))
                .foregroundStyle(color)
                .frame(width: 46, height: 46)
                .background(color.opacity(0.10))
                .clipShape(
                    RoundedRectangle(cornerRadius: 13)
                )

            VStack(alignment: .leading, spacing: 5) {

                Text(transaction.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)

                Text(categoryName + " · " + accountName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HStack(spacing: 5) {

                    Text(
                        transaction.date.formatted(
                            .dateTime.day().month().year()
                        )
                    )

                    if transaction.recurrenceID != nil {
                        Image(systemName: "repeat")
                    }

                    if !transaction.receiptFileNames.isEmpty {
                        Image(systemName: "paperclip")
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Text(signedAmount)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Account Card

struct FinanceAccountCard: View {

    let account: FinanceAccount
    let formattedBalance: String

    var body: some View {

        HStack(spacing: 14) {

            Image(systemName: account.kind.icon)
                .font(.title2)
                .foregroundStyle(SaveUpStyle.accent)
                .frame(width: 48, height: 48)
                .background(
                    SaveUpStyle.accent.opacity(0.09)
                )
                .clipShape(
                    RoundedRectangle(cornerRadius: 14)
                )

            VStack(alignment: .leading, spacing: 6) {

                Text(account.name)
                    .font(.subheadline.weight(.semibold))

                Text(
                    account.institution.isEmpty
                        ? account.kind.rawValue
                        : account.institution
                )
                .font(.caption)
                .foregroundStyle(.secondary)

                Text(account.currency)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text(formattedBalance)
                .font(.headline)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .financeCard()
    }
}

// MARK: - Savings Goal Card

struct FinanceGoalCard: View {

    let goal: SavingsGoal
    let savedAmount: String
    let targetAmount: String
    let progress: Double

    var estimatedDate: Date? = nil

    private var safeProgress: Double {

        guard progress.isFinite else { return 0 }

        return min(max(progress, 0), 1)
    }

    var body: some View {

        VStack(alignment: .leading, spacing: 16) {

            HStack(spacing: 12) {

                Image(systemName: goal.icon)
                    .font(.title2)
                    .foregroundStyle(SaveUpStyle.accent)
                    .frame(width: 48, height: 48)
                    .background(
                        SaveUpStyle.accent.opacity(0.1)
                    )
                    .clipShape(
                        RoundedRectangle(cornerRadius: 14)
                    )

                VStack(alignment: .leading, spacing: 5) {

                    Text(goal.name)
                        .font(.headline)

                    if let date = goal.targetDate {

                        Text(
                            date.formatted(
                                .dateTime.month().year()
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                Text(
                    safeProgress.formatted(
                        .percent.precision(
                            .fractionLength(0)
                        )
                    )
                )
                .font(.title3.bold())
                .foregroundStyle(SaveUpStyle.accent)
            }

            FinanceProgressBar(
                progress: safeProgress,
                height: 10
            )

            HStack {

                VStack(alignment: .leading, spacing: 5) {

                    Text("Saved")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Text(savedAmount)
                        .font(.headline)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 5) {

                    Text("Target")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Text(targetAmount)
                        .font(.headline)
                }
            }

            if let estimatedDate {

                Divider()

                Label(
                    "Estimated: "
                    + estimatedDate.formatted(
                        .dateTime.month().year()
                    ),
                    systemImage: "calendar"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            if safeProgress >= 1 {

                Label(
                    "Goal achieved!",
                    systemImage: "checkmark.seal.fill"
                )
                .font(.subheadline.weight(.medium))
                .foregroundStyle(SaveUpStyle.income)
            }
        }
        .financeCard()
    }
}

// MARK: - Budget Card

struct FinanceBudgetCard: View {

    let title: String
    let spent: String
    let limit: String
    let remaining: String
    let progress: Double

    var warningPercentage: Double = 0.8

    private var progressColor: Color {

        if progress >= 1 {
            return SaveUpStyle.expense
        }

        if progress >= warningPercentage {
            return SaveUpStyle.warning
        }

        return SaveUpStyle.income
    }

    var body: some View {

        VStack(alignment: .leading, spacing: 14) {

            HStack {

                Text(title)
                    .font(.headline)

                Spacer()

                if progress.isFinite {

                    Text(
                        progress.formatted(
                            .percent.precision(
                                .fractionLength(0)
                            )
                        )
                    )
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(progressColor)
                }
            }

            HStack {

                Text(spent)
                    .font(.title3.bold())

                Spacer()

                Text("of " + limit)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            FinanceProgressBar(
                progress: progress,
                color: progressColor
            )

            Label(
                remaining,
                systemImage: progress >= 1
                    ? "exclamationmark.circle"
                    : "checkmark.circle"
            )
            .font(.caption)
            .foregroundStyle(progressColor)
        }
        .financeCard()
    }
}

// MARK: - Comparison Indicator

struct FinanceComparisonLabel: View {

    let percentage: Double?

    var lowerIsBetter: Bool = false

    var body: some View {

        if let percentage, percentage.isFinite {

            let positive = lowerIsBetter
                ? percentage <= 0
                : percentage >= 0

            HStack(spacing: 5) {

                Image(
                    systemName: percentage >= 0
                        ? "arrow.up.right"
                        : "arrow.down.right"
                )

                Text(
                    (abs(percentage) / 100).formatted(
                        .percent.precision(
                            .fractionLength(1)
                        )
                    )
                )
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(
                positive
                    ? SaveUpStyle.income
                    : SaveUpStyle.expense
            )

        } else {

            Text("No comparison available")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Empty State

struct FinanceEmptyState: View {

    let icon: String
    let title: String
    let message: String

    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {

        VStack(spacing: 16) {

            Image(systemName: icon)
                .font(.system(size: 36))
                .foregroundStyle(SaveUpStyle.accent)
                .frame(width: 80, height: 80)
                .background(
                    SaveUpStyle.accent.opacity(0.08)
                )
                .clipShape(Circle())

            Text(title)
                .font(.headline)

            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if let actionTitle, let action {

                FinancePrimaryButton(
                    title: actionTitle,
                    icon: "plus",
                    action: action
                )
                .frame(maxWidth: 250)
            }
        }
        .padding(30)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Smart Insight Card

struct FinanceInsightCard: View {

    let icon: String
    let title: String
    let message: String

    var color: Color = SaveUpStyle.accent

    var body: some View {

        HStack(alignment: .top, spacing: 14) {

            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 42, height: 42)
                .background(color.opacity(0.1))
                .clipShape(
                    RoundedRectangle(cornerRadius: 12)
                )

            VStack(alignment: .leading, spacing: 7) {

                Text(title)
                    .font(.subheadline.weight(.semibold))

                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(
                        horizontal: false,
                        vertical: true
                    )
            }

            Spacer(minLength: 0)
        }
        .financeCard()
    }
}

// MARK: - Filter Chip

struct FinanceFilterChip: View {

    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {

        Button(action: action) {

            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .foregroundStyle(
                    selected ? Color.white : Color.primary
                )
                .background(
                    selected
                        ? SaveUpStyle.accent
                        : Color.primary.opacity(0.06)
                )
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(
            selected ? .isSelected : []
        )
    }
}

// MARK: - Amount Parsing

enum SaveUpAmountParser {

    /// Reads a typed amount with either "," or "." as the decimal mark.
    /// "1.500" / "1,500" with three digits after a single mark is read as
    /// grouping unless that mark is the device's decimal separator;
    /// with both marks present, the last one is the decimal mark.
    static func parse(_ text: String) -> Decimal {

        let cleaned = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "")

        guard !cleaned.isEmpty else { return 0 }

        let isNegative = cleaned.hasPrefix("-")
        let localeDecimal = Locale.current.decimalSeparator ?? "."

        var decimalMark: Character?

        let lastComma = cleaned.lastIndex(of: ",")
        let lastDot = cleaned.lastIndex(of: ".")

        if let comma = lastComma, let dot = lastDot {

            // Both marks present: the last one is the decimal mark.
            decimalMark = comma > dot ? "," : "."

        } else if let mark: Character = lastComma != nil ? "," : (lastDot != nil ? "." : nil) {

            let parts = cleaned.split(
                separator: mark,
                omittingEmptySubsequences: false
            )

            // Several of the same mark (1.500.000) means grouping.
            if parts.count == 2 {

                let digitsAfter = parts[1].filter { $0.isNumber }.count

                if String(mark) == localeDecimal || digitsAfter != 3 {
                    decimalMark = mark
                }
            }
        }

        var normalized = ""

        for character in cleaned {

            if character.isNumber {
                normalized.append(character)
            } else if character == decimalMark {
                normalized.append(".")
            }
        }

        guard let value = Decimal(
            string: normalized,
            locale: Locale(identifier: "en_US_POSIX")
        ) else { return 0 }

        return isNegative ? -value : value
    }
}

// MARK: - Amount Input

struct FinanceAmountField: View {

    let title: String
    let currency: String

    @Binding var amount: Decimal

    var body: some View {

        VStack(alignment: .leading, spacing: 10) {

            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {

                Text(currency)
                    .font(.headline)
                    .foregroundStyle(.secondary)

                TextField(
                    "0.00",
                    value: $amount,
                    format: .number
                )
                .keyboardType(.decimalPad)
                .font(.system(size: 32, weight: .semibold))
                .monospacedDigit()
            }
        }
        .financeCard()
    }
}

// MARK: - Chart Container

struct FinanceChartCard<Content: View>: View {

    let title: String
    let subtitle: String?
    let content: Content

    init(
        title: String,
        subtitle: String? = nil,
        @ViewBuilder content: () -> Content
    ) {

        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {

        VStack(alignment: .leading, spacing: 18) {

            Text(title)
                .font(.headline)

            if let subtitle {

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            content
        }
        .financeCard()
    }
}


// MARK: - Weekday Picker

/// "Every Monday / Friday …" for weekly and every-two-weeks schedules.
/// Picking a day moves the start date forward to that weekday, so the
/// schedule, reminders and totals all follow the chosen day.
struct WeekdayPicker: View {

    @Binding var date: Date

    private var calendar: Calendar { .current }

    /// Weekdays in the order the calendar shows them (e.g. Monday first).
    private var weekdays: [Int] {
        let first = calendar.firstWeekday
        return (0..<7).map { (first - 1 + $0) % 7 + 1 }
    }

    var body: some View {
        Picker(
            "Day",
            selection: Binding<Int>(
                get: { calendar.component(.weekday, from: date) },
                set: { date = date.snapped(toWeekday: $0, calendar: calendar) }
            )
        ) {
            ForEach(weekdays, id: \.self) { weekday in
                Text("Every \(calendar.weekdaySymbols[weekday - 1])")
                    .tag(weekday)
            }
        }
        .accessibilityIdentifier("weekdayPicker")

        Text("First payment: \(date.formatted(.dateTime.weekday(.wide).day().month(.wide).year()))")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}
