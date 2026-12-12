//
//  Tour.swift
//  SaveUp
//
//  An interactive tour on the real screens: it switches to each tab,
//  dims the screen, highlights the actual control and explains it in a
//  callout box with an arrow. Shown once on first launch, skippable at
//  any step, and replayable from Settings → About.
//

import SwiftUI
import Combine

// MARK: - Anchors

/// Where each highlighted control is on screen, keyed by tour anchor id.
struct TourAnchorKey: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(
        value: inout [String: Anchor<CGRect>],
        nextValue: () -> [String: Anchor<CGRect>]
    ) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// Marks this view as a tour target. The id also lets scroll views
    /// scroll the target into view.
    func tourAnchor(_ id: String) -> some View {
        self
            .anchorPreference(key: TourAnchorKey.self, value: .bounds) { [id: $0] }
            .id(id)
    }
}

// MARK: - Steps

struct TourStep: Equatable {
    /// Tab to show: 0 Home, 1 Activity, 2 Plan, 3 Insights.
    let tab: Int
    /// Plan sub-tab: 0 Goals, 1 Budgets, 2 Tools.
    var planTab: Int? = nil
    /// Control to highlight; nil shows a centered card.
    let anchor: String?
    let title: String
    let text: String
    var offersReminders = false
}

@MainActor
enum TourContent {

    static var steps: [TourStep] {
        let t = SaveUpText.t
        return [
            TourStep(tab: 0, anchor: nil,
                     title: t("Welcome to SaveUp", "SaveUp'a hoş geldin"),
                     text: t("Let me show you around. It only takes a minute, and you can skip at any time.",
                             "Sana uygulamayı kısaca gezdireyim. Bir dakika sürer, istediğin an geçebilirsin.")),
            TourStep(tab: 0, anchor: "home.netWorth",
                     title: t("Total net worth", "Toplam net varlık"),
                     text: t("The sum of all your accounts. Tap the eye to hide your balances.",
                             "Tüm hesaplarının toplamı. Göz simgesine dokunarak bakiyelerini gizleyebilirsin.")),
            TourStep(tab: 0, anchor: "home.income",
                     title: t("Add income", "Gelir ekle"),
                     text: t("Salary, scholarship, private lessons… Pick a repeat (e.g. monthly) and turn on a reminder for payday.",
                             "Maaş, burs, özel ders… Tekrar (ör. aylık) seçip maaş günü için hatırlatma açabilirsin.")),
            TourStep(tab: 0, anchor: "home.expense",
                     title: t("Add expense", "Gider ekle"),
                     text: t("Record what you spend. Rent or subscriptions can repeat automatically.",
                             "Harcamalarını kaydet. Kira ya da abonelikler otomatik tekrarlanabilir.")),
            TourStep(tab: 0, anchor: "home.more",
                     title: t("Transfer and refund", "Transfer ve iade"),
                     text: t("Move money between your accounts or record a refund.",
                             "Hesapların arasında para aktar ya da bir iadeyi kaydet.")),
            TourStep(tab: 0, anchor: "home.month",
                     title: t("Choose a month", "Ay seçimi"),
                     text: t("Use the arrows to see income and spending for earlier months.",
                             "Oklarla geçmiş ayların gelir ve giderlerine bakabilirsin.")),
            TourStep(tab: 0, anchor: "home.settings",
                     title: t("Settings", "Ayarlar"),
                     text: t("Currency, dark mode, reminders, backups and this tour are here.",
                             "Para birimi, karanlık mod, hatırlatmalar, yedekleme ve bu tur burada.")),
            TourStep(tab: 1, anchor: "activity.summary",
                     title: t("Activity", "Hareketler"),
                     text: t("Your income and spending for the period you choose.",
                             "Seçtiğin dönemdeki gelir ve giderlerinin özeti.")),
            TourStep(tab: 1, anchor: "activity.period",
                     title: t("Period", "Dönem"),
                     text: t("Show today, this month, last month or a custom range.",
                             "Bugünü, bu ayı, geçen ayı ya da özel bir aralığı göster.")),
            TourStep(tab: 1, anchor: "activity.recurring",
                     title: t("Recurring payments", "Tekrarlı ödemeler"),
                     text: t("Salary, rent, subscriptions. Pause, edit or confirm them here.",
                             "Maaş, kira, abonelikler… Burada duraklat, düzenle ya da onayla.")),
            TourStep(tab: 1, anchor: "activity.list",
                     title: t("Transactions", "İşlemler"),
                     text: t("Swipe a transaction to edit, copy or delete it. Search at the top to find one.",
                             "Bir işlemi kaydırarak düzenle, kopyala ya da sil. Üstteki aramayla bulabilirsin.")),
            TourStep(tab: 2, planTab: 0, anchor: "plan.segments",
                     title: t("Plan", "Plan"),
                     text: t("Goals, budgets and calculators live under these tabs.",
                             "Hedefler, bütçeler ve hesaplayıcılar bu sekmelerde.")),
            TourStep(tab: 2, planTab: 0, anchor: "plan.addGoal",
                     title: t("Savings goal", "Birikim hedefi"),
                     text: t("Saving for a trip or a laptop? Create a goal here and add money to it as you save.",
                             "Tatil ya da bilgisayar için mi biriktiriyorsun? Hedefini buradan oluştur, biriktirdikçe para ekle.")),
            TourStep(tab: 2, planTab: 0, anchor: "plan.addDebt",
                     title: t("Track a debt", "Borç takibi"),
                     text: t("Add a loan or credit card here to follow the remaining balance and monthly payments.",
                             "Kredi ya da kredi kartı borcunu buradan ekle. Kalan tutarı ve aylık ödemeleri takip et.")),
            TourStep(tab: 2, planTab: 1, anchor: "plan.addBudget",
                     title: t("Budget", "Bütçe"),
                     text: t("Set a limit, e.g. 3,000 for food per month. SaveUp shows how much is left.",
                             "Bir sınır koy, ör. yemeğe ayda 3.000 TL. SaveUp ne kadar kaldığını gösterir.")),
            TourStep(tab: 2, planTab: 2, anchor: "plan.tools",
                     title: t("Calculators", "Hesaplayıcılar"),
                     text: t("Interest, loan and emergency fund calculators.",
                             "Faiz, kredi ve acil durum fonu hesaplayıcıları.")),
            TourStep(tab: 3, anchor: "insights.tabs",
                     title: t("Insights", "Analiz"),
                     text: t("Charts of your cash flow, spending by category and month-to-month comparison.",
                             "Nakit akışı, kategorilere göre harcama ve aylık karşılaştırma grafikleri.")),
            TourStep(tab: 0, anchor: nil,
                     title: t("You're all set!", "Hazırsın!"),
                     text: t("Want a notification on payday? Allow reminders, then turn on \"Remind me\" in a recurring income.",
                             "Maaş gününde bildirim ister misin? Hatırlatmalara izin ver, sonra tekrarlı bir gelirde \"Remind me\" seçeneğini aç."),
                     offersReminders: true),
        ]
    }
}

// MARK: - Controller

@MainActor
final class TourController: ObservableObject {

    @Published private(set) var isActive = false
    @Published private(set) var index = 0
    /// Set by Settings; ContentView starts the tour once Settings closes.
    @Published var replayRequested = false

    let steps = TourContent.steps
    var onFinish: () -> Void = {}

    var current: TourStep? { isActive ? steps[index] : nil }
    var isLast: Bool { index == steps.count - 1 }

    func start() {
        index = 0
        withAnimation(.easeInOut(duration: 0.25)) { isActive = true }
    }

    func next() {
        guard isActive else { return }
        if isLast { finish(); return }
        withAnimation(.easeInOut(duration: 0.3)) { index += 1 }
    }

    func finish() {
        withAnimation(.easeInOut(duration: 0.25)) { isActive = false }
        onFinish()
    }
}

// MARK: - Overlay

struct TourOverlay: View {

    @EnvironmentObject private var store: FinanceStore
    @ObservedObject var tour: TourController
    let anchors: [String: Anchor<CGRect>]

    @State private var remindersOn = false

    var body: some View {
        if let step = tour.current {
            GeometryReader { proxy in
                let target = step.anchor
                    .flatMap { anchors[$0] }
                    .map { proxy[$0].insetBy(dx: -8, dy: -8) }
                    .flatMap { visible($0, in: proxy.size) }

                ZStack(alignment: .topLeading) {
                    dimming(cutout: target, size: proxy.size)

                    if let target {
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(SaveUpStyle.accent, lineWidth: 3)
                            .frame(width: target.width, height: target.height)
                            .position(x: target.midX, y: target.midY)
                            .allowsHitTesting(false)
                    }

                    callout(step, target: target, size: proxy.size)
                }
            }
            .ignoresSafeArea()
            .transition(.opacity)
            .onAppear { remindersOn = store.preferences.notificationsEnabled }
        }
    }

    /// Only highlight targets that are actually on screen.
    private func visible(_ rect: CGRect, in size: CGSize) -> CGRect? {
        let screen = CGRect(origin: .zero, size: size)
        guard rect.width > 1, rect.height > 1,
              screen.intersects(rect) else { return nil }
        return rect.intersection(screen.insetBy(dx: 4, dy: 4))
    }

    private func dimming(cutout: CGRect?, size: CGSize) -> some View {
        Path { path in
            path.addRect(CGRect(origin: .zero, size: size))
            if let cutout {
                path.addRoundedRect(in: cutout, cornerSize: CGSize(width: 16, height: 16))
            }
        }
        .fill(Color.black.opacity(0.62), style: FillStyle(eoFill: true))
        // Blocks taps on the app while the tour is running.
        .contentShape(Rectangle())
        .onTapGesture {}
    }

    @ViewBuilder
    private func callout(_ step: TourStep, target: CGRect?, size: CGSize) -> some View {
        let width = min(size.width - 32, 360)
        let x = (size.width - width) / 2

        if let target {
            // Below the target when it sits in the top half, else above.
            let below = target.midY < size.height * 0.5
            let arrowX = min(max(target.midX - x, 28), width - 28)

            VStack(spacing: 0) {
                if below { Arrow(up: true).frame(width: 26, height: 13).offset(x: arrowX - width / 2) }
                card(step)
                if !below { Arrow(up: false).frame(width: 26, height: 13).offset(x: arrowX - width / 2) }
            }
            .frame(width: width)
            .fixedSize(horizontal: false, vertical: true)
            .alignmentGuide(.top) { d in
                below ? -(target.maxY + 6) : -(target.minY - 6 - d.height)
            }
            .alignmentGuide(.leading) { _ in -x }
        } else {
            card(step)
                .frame(width: width)
                .position(x: size.width / 2, y: size.height / 2)
        }
    }

    private func card(_ step: TourStep) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(tour.index + 1)/\(tour.steps.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if !tour.isLast {
                    Button(SaveUpText.t("Skip tour", "Turu geç")) { tour.finish() }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("tourSkip")
                }
            }

            Text(step.title)
                .font(.title3.bold())
                .accessibilityIdentifier("tourTitle")

            Text(step.text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if step.offersReminders {
                Button {
                    Task { remindersOn = await store.enableReminders() }
                } label: {
                    Label(
                        remindersOn
                            ? SaveUpText.t("Reminders are on", "Hatırlatmalar açık")
                            : SaveUpText.t("Allow reminders", "Hatırlatmalara izin ver"),
                        systemImage: remindersOn ? "checkmark" : "bell"
                    )
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(remindersOn)
                .accessibilityIdentifier("tourAllowReminders")
            }

            Button {
                tour.next()
            } label: {
                Text(tour.index == 0
                     ? SaveUpText.t("Start the tour", "Tura başla")
                     : tour.isLast
                        ? SaveUpText.t("Finish", "Bitir")
                        : SaveUpText.t("Next", "İleri"))
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(SaveUpStyle.accent)
            .accessibilityIdentifier("tourNext")
        }
        .padding(18)
        .background(SaveUpStyle.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.25), radius: 16, y: 6)
    }
}

/// The little triangle that points from the callout to the target.
private struct Arrow: View {
    let up: Bool
    var body: some View {
        Path { p in
            if up {
                p.move(to: CGPoint(x: 0, y: 13)); p.addLine(to: CGPoint(x: 13, y: 0)); p.addLine(to: CGPoint(x: 26, y: 13))
            } else {
                p.move(to: CGPoint(x: 0, y: 0)); p.addLine(to: CGPoint(x: 13, y: 13)); p.addLine(to: CGPoint(x: 26, y: 0))
            }
            p.closeSubpath()
        }
        .fill(SaveUpStyle.cardBackground)
    }
}

// MARK: - Scrolling targets into view

extension View {
    /// Scrolls this tab's scroll view to the current tour target.
    func tourScrolls(_ proxy: ScrollViewProxy, tour: TourController, tab: Int) -> some View {
        onChange(of: tour.index) { _, _ in
            guard let step = tour.current, step.tab == tab, let anchor = step.anchor else { return }
            // Wait for tab and segment switches to settle first.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                withAnimation(.easeInOut(duration: 0.3)) {
                    proxy.scrollTo(anchor, anchor: .center)
                }
            }
        }
    }
}
