import SwiftUI

struct MerchantHome: View {
    private enum Tab { case today, activity, settings }

    let model: MerchantModel
    let startSetup: () -> Void

    @State private var tab = Tab.today
    @State private var detail: BankTransfer?
    @State private var todayOnly = false
    @State private var confirmingDisconnect = false
    @State private var disconnectFailure: String?

    private var language: AppLanguage { model.language }

    var body: some View {
        TabView(selection: $tab) {
            page { dashboard }
                .refreshable { await model.refresh() }
                .tabItem { Label(language.text("nav.today"), systemImage: "square.grid.2x2") }
                .tag(Tab.today)

            page { history }
                .refreshable { await model.refresh() }
                .tabItem { Label(language.text("nav.activity"), systemImage: "clock.arrow.circlepath") }
                .tag(Tab.activity)

            page { settings }
                .tabItem { Label(language.text("nav.settings"), systemImage: "gearshape") }
                .tag(Tab.settings)
        }
        .sheet(item: $detail) { payment in
            TransferDetail(payment: payment, language: language, isTest: model.isTest)
        }
        .confirmationDialog(language.text("settings.disconnectTitle"), isPresented: $confirmingDisconnect, titleVisibility: .visible) {
            Button(language.text("settings.disconnect"), role: .destructive) {
                do {
                    try model.disconnect()
                    tab = .today
                } catch { disconnectFailure = MerchantModel.message(for: error) }
            }
            Button(language.text("action.cancel"), role: .cancel) {}
        } message: {
            Text(language.text("settings.disconnectBody"))
        }
    }

    private func page<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22, content: content)
                .frame(maxWidth: 540)
                .padding(.horizontal, 22)
                .padding(.top, 12)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity)
        }
        .background(Palette.canvas.ignoresSafeArea())
        .toolbarBackground(Palette.canvas, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
    }

    @ViewBuilder private var dashboard: some View {
        HStack(spacing: 11) {
            BrandMark()
            VStack(alignment: .leading, spacing: 3) {
                Text("Transaction Alert").font(.headline.weight(.bold)).foregroundStyle(Palette.ink)
                Text(accountLabel).font(.caption.weight(.medium)).foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 4)
            if model.connection != nil {
                Button {
                    Task { await model.refresh() }
                } label: {
                    if model.isRefreshing {
                        ProgressView().frame(width: 44, height: 44)
                    } else {
                        IconTile(symbol: "arrow.clockwise", color: Palette.ink, fill: Palette.panel)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(language.text("action.refresh"))
                .disabled(model.isRefreshing)
            }
        }

        SectionTitle(title: language.text("today.title"), subtitle: language.day(.now))

        if model.isTest {
            Label(language.text(model.demo ? "today.demo" : "connection.sandbox"), systemImage: "info.circle.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.purple)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Palette.lilac, in: Capsule())
        }

        if model.connection != nil || model.demo {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                let items = model.ledger.todaysTransfers(now: context.date)
                amountCard(items: items)
            }
            soundCard
            if case .failed(let key) = model.syncState {
                Label(language.text(key), systemImage: "exclamationmark.circle")
                    .font(.footnote)
                    .foregroundStyle(Palette.danger)
            }
            if model.demo {
                Button {
                    withAnimation(.easeOut(duration: 0.24)) { model.demoPayment() }
                } label: {
                    Label(language.text("today.simulate"), systemImage: "plus.circle")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 46)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.purple)
                .background(Palette.lilac, in: RoundedRectangle(cornerRadius: 17))
            }
            HStack(alignment: .firstTextBaseline) {
                Text(language.text("today.recent"))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button(language.text("today.viewAll")) { tab = .activity }
                    .font(.footnote.weight(.semibold))
                    .frame(minHeight: 44)
            }
            transactionList(Array(model.ledger.transfers.prefix(4)))
        } else {
            emptyPanel(symbol: "building.columns", title: "connection.title", caption: "today.connectBody")
            PrimaryButton(title: language.text("welcome.start"), action: startSetup)
        }
    }

    private var accountLabel: String {
        if let account = model.connection?.account { return account.bank + "  " + account.maskedNumber }
        return language.text(model.demo ? "today.demoAccount" : "today.connectBody")
    }

    private func amountCard(items: [BankTransfer]) -> some View {
        let total = items.reduce(Decimal.zero) { $0 + Decimal($1.amount) }
        let formatted = total.formatted(.number.locale(language.locale)) + " ₫"
        return VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .top) {
                Label(language.text("today.total"), systemImage: "arrow.down.left")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.rgb(0xF3DDFF))
                Spacer(minLength: 6)
                if !model.demo { status }
            }
            Text(formatted)
                .font(.system(.largeTitle, design: .default, weight: .bold))
                .monospacedDigit()
                .tracking(-1.1)
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .contentTransition(.numericText())
            HStack(spacing: 6) {
                Text(items.count.formatted(.number.locale(language.locale)))
                    .font(.footnote.weight(.bold).monospacedDigit())
                Text(language.text("today.payments"))
                    .font(.footnote)
            }
            .foregroundStyle(Palette.rgb(0xF0D9F8))
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .trailing) {
            ZStack(alignment: .trailing) {
                LinearGradient(colors: [Palette.rgb(0x32194B), Palette.rgb(0x592D78)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().strokeBorder(.white.opacity(0.13), lineWidth: 1)
                    .frame(width: 186).offset(x: 71, y: 36)
                Circle().strokeBorder(.white.opacity(0.14), lineWidth: 1)
                    .frame(width: 147).offset(x: 52, y: 37)
                Circle().strokeBorder(.white.opacity(0.16), lineWidth: 1)
                    .frame(width: 106).offset(x: 32, y: 38)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .accessibilityElement(children: .combine)
    }

    private var status: some View {
        let key: String
        let ready: Bool
        switch model.syncState {
        case .ready: (key, ready) = ("sync.ready", true)
        case .checking: (key, ready) = ("sync.checking", false)
        case .failed: (key, ready) = ("sync.failed", false)
        case .paused: (key, ready) = ("sync.paused", false)
        }

        return HStack(spacing: 5) {
            Circle()
                .fill(ready ? Palette.rgb(0xACF1CB) : Palette.rgb(0xFFCEA8))
                .frame(width: 6, height: 6)
            Text(language.text(key)).font(.caption2.weight(.semibold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(.white.opacity(0.15), in: Capsule())
    }

    private var soundCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                IconTile(symbol: model.voiceEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill", fill: Palette.panel)
                VStack(alignment: .leading, spacing: 3) {
                    Text(language.text("voice.title")).font(.headline).foregroundStyle(Palette.ink)
                    Text(language.text(model.voiceEnabled ? (model.canSpeak ? "voice.on" : "error.voice") : "voice.off"))
                        .font(.footnote)
                        .foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 3)
                Button {
                    model.testVoice()
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Palette.purple)
                        .frame(width: 44, height: 44)
                        .background(Palette.panel, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(language.text("voice.test"))
            }
            if let issue = model.voiceIssue {
                Text(language.text(issue)).font(.footnote).foregroundStyle(Palette.danger)
            }
        }
        .padding(13)
        .background(Palette.blush, in: RoundedRectangle(cornerRadius: 22))
    }

    @ViewBuilder private var history: some View {
        SectionTitle(title: language.text("nav.activity"), subtitle: language.text("activity.body"))
        Picker(language.text("activity.filter"), selection: $todayOnly) {
            Text(language.text("activity.all")).tag(false)
            Text(language.text("nav.today")).tag(true)
        }
        .pickerStyle(.segmented)
        TimelineView(.periodic(from: .now, by: 60)) { context in
            transactionList(todayOnly ? model.ledger.todaysTransfers(now: context.date) : model.ledger.transfers)
        }
    }

    @ViewBuilder private var settings: some View {
        SectionTitle(title: language.text("nav.settings"))
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                IconTile(symbol: "building.columns")
                VStack(alignment: .leading, spacing: 4) {
                    Text(language.text("settings.account")).font(.headline)
                    Text(accountLabel).font(.footnote).foregroundStyle(Palette.muted)
                }
                Spacer()
            }
            if let lastSync = model.lastSync {
                Text(language.text("settings.lastSync") + " " + language.time(lastSync))
                    .font(.footnote)
                    .foregroundStyle(Palette.muted)
            }
            if model.connection != nil {
                Button(language.text("settings.disconnect"), role: .destructive) { confirmingDisconnect = true }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.danger)
                    .frame(minHeight: 44)
                    .disabled(model.changingConnection)
                if let disconnectFailure {
                    Text(language.text(disconnectFailure)).font(.footnote).foregroundStyle(Palette.danger)
                }
            } else {
                Button(language.text("welcome.start"), action: startSetup)
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 23))

        AlertControls(model: model)

        HStack(spacing: 12) {
            IconTile(symbol: "globe")
            Picker(language.text("settings.language"), selection: Binding(get: { model.language }, set: { model.language = $0 })) {
                ForEach(AppLanguage.allCases, id: \.self) { item in Text(item.name).tag(item) }
            }
            .pickerStyle(.menu)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 23))
        .foregroundStyle(Palette.ink)
    }

    @ViewBuilder private func transactionList(_ payments: [BankTransfer]) -> some View {
        if payments.isEmpty {
            emptyPanel(symbol: "tray", title: "activity.empty", caption: "activity.emptyBody")
        } else {
            LazyVStack(spacing: 8) {
                ForEach(payments) { payment in
                    Button {
                        detail = payment
                    } label: {
                        TransferRow(payment: payment, language: language, isDemo: model.demo)
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func emptyPanel(symbol: String, title: String, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            IconTile(symbol: symbol)
            Text(language.text(title)).font(.headline).foregroundStyle(Palette.ink)
            Text(language.text(caption)).font(.subheadline).foregroundStyle(Palette.muted)
        }
        .padding(17)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 19))
    }
}

private struct TransferRow: View {
    let payment: BankTransfer
    let language: AppLanguage
    let isDemo: Bool

    var body: some View {
        HStack(spacing: 10) {
            IconTile(symbol: "arrow.down.left", color: Palette.green, fill: Palette.mint, size: 40)
            VStack(alignment: .leading, spacing: 4) {
                Text(isDemo ? language.text("activity.sample") : language.text("activity.transfer"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.ink)
                Text(language.day(payment.date) + " · " + language.time(payment.date))
                    .font(.caption)
                    .foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 4)
            Text("+" + language.money(payment.amount))
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(Palette.green)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .padding(10)
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(Palette.line) }
    }
}

private struct TransferDetail: View {
    let payment: BankTransfer
    let language: AppLanguage
    let isTest: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    IconTile(symbol: "arrow.down.left", color: Palette.green, fill: Palette.mint, size: 59)
                    SectionTitle(
                        title: "+" + language.money(payment.amount),
                        subtitle: language.day(payment.date) + " · " + language.time(payment.date)
                    )
                    if isTest {
                        Text(language.text("activity.testDetails"))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Palette.purple)
                    }
                    if let content = payment.content, !content.isEmpty {
                        detailLabel("detail.content", value: content)
                    }
                    if let reference = payment.reference, !reference.isEmpty {
                        detailLabel("detail.reference", value: reference)
                    }
                }
                .padding(24)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
            .background(Palette.canvas.ignoresSafeArea())
            .navigationTitle(language.text("activity.transfer"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(language.text("action.done")) { dismiss() }
                }
            }
        }
    }

    private func detailLabel(_ key: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(language.text(key)).font(.caption.weight(.semibold)).foregroundStyle(Palette.muted)
            Text(value).foregroundStyle(Palette.ink).textSelection(.enabled)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 16))
    }
}
