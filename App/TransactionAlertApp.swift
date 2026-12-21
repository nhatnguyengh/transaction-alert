import SwiftUI

@main
struct TransactionAlertApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var model = MerchantModel()
    @State private var showSetup = false

    private struct MonitorKey: Equatable {
        let scene: ScenePhase
        let connection: UUID?
        let setupFinished: Bool
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if model.onboardingComplete {
                    MerchantHome(model: model) { showSetup = true }
                } else {
                    Onboarding(model: model)
                }
            }
            .tint(Palette.purple)
            .background(Palette.canvas.ignoresSafeArea())
            .environment(\.locale, model.language.locale)
            .fullScreenCover(isPresented: $showSetup) {
                Onboarding(model: model, fromHome: true) { showSetup = false }
                    .tint(Palette.purple)
                    .environment(\.locale, model.language.locale)
            }
            .task(id: MonitorKey(scene: scenePhase, connection: model.connection?.id, setupFinished: model.onboardingComplete && !showSetup)) {
                model.setActive(scenePhase == .active)
                guard scenePhase == .active else { return }
                model.restoreConnection()
                guard model.onboardingComplete, !showSetup else { return }
                await model.watch()
            }
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                await model.updateNotificationSettings()
            }
        }
    }
}
