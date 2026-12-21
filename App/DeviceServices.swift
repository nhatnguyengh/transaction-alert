import AVFAudio
import Foundation
import UIKit
import UserNotifications

@MainActor
final class VoiceAnnouncer: NSObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var pending: [AVSpeechUtterance] = []

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func voice(for language: AppLanguage) -> AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice(language: language.voiceCode)
    }

    @discardableResult
    func speak(_ amount: Int64, language: AppLanguage) -> Bool {
        guard let voice = voice(for: language) else { return false }

        if pending.isEmpty {
            do {
                let audio = AVAudioSession.sharedInstance()
                try audio.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
                try audio.setActive(true)
            } catch {
                return false
            }
        }

        let utterance = AVSpeechUtterance(string: language.speech(amount))
        utterance.voice = voice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.94
        utterance.postUtteranceDelay = 0.15
        pending.append(utterance)
        synthesizer.speak(utterance)
        return true
    }

    func stop() {
        guard !pending.isEmpty else { return }
        pending.removeAll()
        synthesizer.stopSpeaking(at: .immediate)
        deactivateAudio()
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in complete(id) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in complete(id) }
    }

    private func complete(_ id: ObjectIdentifier) {
        guard let index = pending.firstIndex(where: { ObjectIdentifier($0) == id }) else { return }
        pending.remove(at: index)
        if pending.isEmpty { deactivateAudio() }
    }

    private func deactivateAudio() {
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }
}

enum LocalPaymentNotifications {
    static let identifierPrefix = "transaction-alert."

    @MainActor
    static func show(id: String, title: String, message: String, sound: Bool) async throws {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = message
        if sound { content.sound = .default }

        let request = UNNotificationRequest(
            identifier: identifierPrefix + id,
            content: content,
            trigger: nil
        )
        try await UNUserNotificationCenter.current().add(request)
    }
}

@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        guard notification.request.identifier.hasPrefix(LocalPaymentNotifications.identifierPrefix) else {
            return []
        }
        return [.banner, .list, .sound]
    }
}
