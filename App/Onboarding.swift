import SwiftUI
import UIKit

struct Onboarding: View {
    private enum Step: Int {
        case welcome, connection, alerts
    }

    let model: MerchantModel
    var fromHome = false
    var onFinish: (() -> Void)? = nil

    @State private var step = Step.welcome
    @State private var token = ""
    @State private var environment = SePayEnvironment.production
    @State private var accounts: [BankAccount]?
    @State private var selection: BankAccount?
    @State private var busy = false
    @State private var error: String?
    @FocusState private var tokenFocused: Bool

    private var language: AppLanguage { model.language }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                header
                if let storageIssue = model.storageIssue {
                    Text(language.text(storageIssue))
                        .font(.callout)
                        .foregroundStyle(Palette.danger)
                        .accessibilityAddTraits(.updatesFrequently)
                }
                switch step {
                case .welcome: welcome
                case .connection: connection
                case .alerts: alerts
                }
            }
            .frame(maxWidth: 480)
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 26)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Palette.canvas.ignoresSafeArea())
        .onAppear {
            if model.connection != nil && !model.onboardingComplete {
                step = .alerts
            } else if fromHome {
                step = .connection
            }
        }
    }

    private var header: some View {
        HStack(spacing: 11) {
            if step == .connection || (step == .welcome && fromHome) {
                Button {
                    error = nil
                    if accounts != nil {
                        accounts = nil
                        selection = nil
                    } else if fromHome {
                        onFinish?()
                    } else {
                        step = .welcome
                    }
                } label: {
                    IconTile(symbol: "arrow.left", color: Palette.ink, fill: Palette.panel)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(language.text("action.back"))
                .disabled(busy)
            } else {
                BrandMark()
            }
            Text("Transaction Alert")
                .font(.headline.weight(.bold))
                .foregroundStyle(Palette.ink)
            Spacer(minLength: 4)
            Menu {
                ForEach(AppLanguage.allCases, id: \.self) { item in
                    Button {
                        model.language = item
                    } label: {
                        if item == language { Label(item.name, systemImage: "checkmark") }
                        else { Text(item.name) }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "globe")
                    Text(language.rawValue.uppercased())
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.purple)
                .frame(minHeight: 44)
                .padding(.horizontal, 12)
                .background(Palette.lilac, in: Capsule())
            }
            .accessibilityLabel(language.text("settings.language"))
            .accessibilityValue(language.name)
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 24) {
            PaymentIllustration(amount: "+" + language.money(120_000))
            VStack(alignment: .leading, spacing: 11) {
                SectionTitle(title: language.text("welcome.title"))
                Text(language.text("welcome.body"))
                    .font(.body)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 12) {
                PrimaryButton(title: language.text("welcome.start"), disabled: model.storageIssue != nil) { step = .connection }
                Button(language.text("welcome.demo")) { model.enterDemo(); onFinish?() }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Palette.purple)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .buttonStyle(.plain)
            }
        }
    }

    private var connection: some View {
        VStack(alignment: .leading, spacing: 22) {
            progress
            IconTile(symbol: "building.columns.fill", size: 60)
            SectionTitle(
                title: language.text(accounts == nil ? "connection.title" : "account.title"),
                subtitle: language.text(accounts == nil ? "connection.body" : "account.body")
            )
            if let accounts {
                if accounts.isEmpty {
                    Text(language.text("account.empty"))
                        .foregroundStyle(Palette.muted)
                }
                ForEach(accounts) { option in
                    Button { selection = option } label: {
                        HStack(spacing: 12) {
                            IconTile(symbol: "building.columns")
                            VStack(alignment: .leading, spacing: 4) {
                                Text(option.bank + "  " + option.maskedNumber)
                                    .font(.headline)
                                    .foregroundStyle(Palette.ink)
                                if let holder = option.holder, !holder.isEmpty {
                                    Text(holder).font(.footnote).foregroundStyle(Palette.muted)
                                }
                            }
                            Spacer()
                            Image(systemName: selection == option ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(Palette.purple)
                                .accessibilityHidden(true)
                        }
                        .padding(13)
                        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 19))
                        .overlay {
                            RoundedRectangle(cornerRadius: 19)
                                .strokeBorder(selection == option ? Palette.purple : Palette.line)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selection == option ? .isSelected : [])
                    .disabled(busy)
                }
                feedback
                PrimaryButton(title: language.text("account.confirm"), busy: busy, disabled: selection == nil) {
                    guard let selection else { return }
                    run {
                        try await model.connect(token: token, environment: environment, account: selection)
                        token = ""
                        step = .alerts
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 13) {
                    Text(language.text("connection.token"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.ink)
                    SecureField(language.text("connection.placeholder"), text: $token)
                        .focused($tokenFocused)
                        .textContentType(.password)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .foregroundStyle(Palette.ink)
                        .padding(15)
                        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 15))
                        .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(Palette.line) }
                    Picker(language.text("connection.environment"), selection: $environment) {
                        Text(language.text("connection.live")).tag(SePayEnvironment.production)
                        Text(language.text("connection.sandbox")).tag(SePayEnvironment.sandbox)
                    }
                    .pickerStyle(.segmented)
                    Link(language.text("connection.help"), destination: URL(string: "https://docs.sepay.vn/tao-api-token.html")!)
                        .font(.footnote.weight(.semibold))
                        .frame(minHeight: 44)
                }
                .disabled(busy)
                feedback
                PrimaryButton(
                    title: language.text("connection.check"),
                    busy: busy,
                    disabled: token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ) {
                    tokenFocused = false
                    run {
                        token = token.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard token.utf8.allSatisfy({ (33...126).contains($0) }) else { throw SePayError.unauthorized }
                        accounts = try await model.discover(token: token, environment: environment)
                        if let accounts, accounts.count == 1 { selection = accounts.first }
                    }
                }
            }
        }
    }

    private var alerts: some View {
        VStack(alignment: .leading, spacing: 21) {
            progress
            IconTile(symbol: "speaker.wave.2.fill", color: Palette.purple, fill: Palette.blush, size: 60)
            SectionTitle(title: language.text("alerts.title"), subtitle: language.text("alerts.body"))
            AlertControls(model: model)
            PrimaryButton(title: language.text("alerts.finish"), symbol: "checkmark") {
                model.onboardingComplete = true
                onFinish?()
            }
        }
    }

    private var progress: some View {
        HStack(spacing: 7) {
            ForEach(0..<2) { item in
                Capsule()
                    .fill(item <= step.rawValue - 1 ? Palette.purple : Palette.line)
                    .frame(width: 27, height: 4)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private var feedback: some View {
        if let error {
            Label(language.text(error), systemImage: "exclamationmark.circle")
                .font(.subheadline)
                .foregroundStyle(Palette.danger)
                .accessibilityAddTraits(.updatesFrequently)
        }
    }

    private func run(_ work: @escaping @MainActor () async throws -> Void) {
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do { try await work() }
            catch { self.error = MerchantModel.message(for: error) }
        }
    }
}
