import SwiftUI
import UIKit

struct AlertControls: View {
    @Bindable var model: MerchantModel

    @State private var permissionError = false
    @State private var requestingPermission = false

    private var language: AppLanguage { model.language }

    var body: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 13) {
                HStack(spacing: 12) {
                    IconTile(symbol: "waveform", fill: Palette.blush)
                    Toggle(isOn: $model.voiceEnabled) {
                        Text(language.text("voice.title")).font(.headline)
                    }
                    .tint(Palette.purple)
                }
                Text(language.text("voice.body"))
                    .font(.subheadline)
                    .foregroundStyle(Palette.muted)
                Button {
                    model.testVoice()
                } label: {
                    Label(language.text("voice.test"), systemImage: "play.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 44)
                }
                if !model.canSpeak || model.voiceIssue != nil {
                    Text(language.text(model.voiceIssue ?? "error.voice"))
                        .font(.footnote)
                        .foregroundStyle(Palette.danger)
                }
            }
            .padding(16)
            .background(Palette.panel, in: RoundedRectangle(cornerRadius: 23))

            VStack(alignment: .leading, spacing: 13) {
                HStack(spacing: 12) {
                    IconTile(symbol: "bell.badge")
                    VStack(alignment: .leading, spacing: 4) {
                        Text(language.text("notification.title")).font(.headline)
                        Text(language.text(status))
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Palette.muted)
                    }
                }
                Text(language.text("notification.body"))
                    .font(.subheadline)
                    .foregroundStyle(Palette.muted)

                if model.notificationPermission == .notDetermined {
                    Button {
                        requestingPermission = true
                        permissionError = false
                        Task {
                            defer { requestingPermission = false }
                            do { try await model.askForNotifications() }
                            catch { permissionError = true }
                        }
                    } label: {
                        Label(language.text("notification.allow"), systemImage: "bell")
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: 44)
                    }
                    .disabled(requestingPermission)
                } else if !model.canNotify || !model.notificationAlertsEnabled {
                    Link(destination: URL(string: UIApplication.openNotificationSettingsURLString)!) {
                        Label(language.text("notification.systemSettings"), systemImage: "arrow.up.right")
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: 44)
                    }
                }

                if model.canNotify {
                    Button {
                        Task { await model.testNotification() }
                    } label: {
                        Label(language.text("notification.test"), systemImage: "bell.badge")
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: 44)
                    }
                }

                if let error = model.notificationIssue ?? (permissionError ? "error.notificationPermission" : nil) {
                    Text(language.text(error))
                        .font(.footnote)
                        .foregroundStyle(Palette.danger)
                }
            }
            .padding(16)
            .background(Palette.panel, in: RoundedRectangle(cornerRadius: 23))
        }
        .foregroundStyle(Palette.ink)
    }

    private var status: String {
        if model.notificationPermission == .notDetermined { return "notification.permissionNeeded" }
        if !model.canNotify { return "notification.permissionOff" }
        return model.notificationAlertsEnabled ? "notification.ready" : "notification.limited"
    }
}
