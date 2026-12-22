// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Foundation
import UserNotifications
import Text
import UI

/// The nudges and the session restore offer through the macOS notification centre. UNUserNotificationCenter needs an
/// app bundle; from a bare executable (swift run) the centre cannot be created, so the notifier stays silent and says so.
@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    typealias State = NotificationPermission
    var state: State { available ? reader.state : .unavailable }
    private let available: Bool
    /// The order of reads and answers (PermissionReader, tested); the centre and the preferences are reached only while
    /// available, so the reader is made at its first use, which needs the bundle.
    private lazy var reader = PermissionReader(
        questionOpen: Settings.bool(Settings.notificationQuestionOpen),
        read: { NotificationPermission.from(await UNUserNotificationCenter.current().notificationSettings().authorizationStatus) },
        ask: {
            do { return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) } catch { return nil }
        },
        remember: { Settings.set(Settings.notificationQuestionOpen, $0) })
    nonisolated static let reopenCategory = NotificationClick.reopenCategory
    nonisolated static let reopenAction = NotificationClick.reopenAction
    nonisolated static let endedCategory = NotificationClick.endedCategory
    /// Called on the main actor when the user clicks Reopen on the restore notification.
    var onReopen: (() -> Void)?
    /// Called with the notification's id when the user clicks Reopen on a session's end notification.
    var onReopenEnded: ((String) -> Void)?
    /// Called when the user clicks the restore or end notification itself: the panel opens, nothing starts.
    var onOpenPanel: (() -> Void)?

    override init() {
        available = Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
        super.init()
        if !available { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories(Self.categories)
    }

    /// The restart notice and the end notice, each with one button, Reopen.
    static var categories: Set<UNNotificationCategory> {
        let reopen = UNNotificationAction(identifier: Self.reopenAction, title: "Reopen", options: [])
        return [UNNotificationCategory(identifier: Self.reopenCategory, actions: [reopen], intentIdentifiers: []),
                UNNotificationCategory(identifier: Self.endedCategory, actions: [reopen], intentIdentifiers: [])]
    }

    var noteForSettings: String? { Self.note(for: state, questionOpen: available && reader.questionOpen) }

    /// The Settings note for a permission state: off is a link to System Settings; a question asked and not answered
    /// yet says so, plain, since the answer is macOS's alert (0.1.21, S2d); never asked says nothing.
    static func note(for state: State, questionOpen: Bool = false) -> String? {
        switch state {
        case .denied: return Grammar.notificationsOff
        case .unavailable: return "Notifications need the app bundle"
        case .undecided: return questionOpen ? Grammar.notificationsAsked : nil
        case .allowed: return nil
        }
    }

    /// Reads what the user decided, without asking: at launch, and each time the popover opens, so turning
    /// notifications on or off in System Settings counts at once (0.1.12 to 0.1.13 kept a denial until a restart).
    /// onChange runs when the state moved, for the Settings note.
    func refreshState(onChange: (() -> Void)? = nil) {
        guard available else { return }
        Task { @MainActor in
            // a reply that started before a newer read or a prompt's answer is stale: the reader drops it
            if await reader.refresh() { onChange?() }
        }
    }

    /// Posts, asking for permission first when the user never answered: the prompt comes with the first notification
    /// that is due, not at launch.
    func postAsking(title: String, body: String, id: String, category: String? = nil) {
        Task { @MainActor in
            await authorize()
            post(title: title, body: body, id: id, category: category)
        }
    }

    /// Posts without asking and says whether the notification centre took it: false while notifications are off,
    /// outside the bundle, or when the centre refused it. A nudge is spent only on true (NudgeLedger).
    func deliver(title: String, body: String, id: String) async -> Bool {
        guard available, state == .allowed else { return false }
        do { try await UNUserNotificationCenter.current().add(request(title: title, body: body, id: id, category: nil)) } catch { return false }
        return true
    }

    /// Whether a feed pass may read the permission now: once a minute while it is off (PermissionReader.mayRead).
    func mayRead(now: Date) -> Bool { available && reader.mayRead(now: now) }

    func requestIfNeeded() {
        Task { @MainActor in await authorize() }
    }

    /// Asks when the user never answered, once a launch; otherwise takes what System Settings says now, so a nudge after
    /// the user turned notifications back on is posted.
    func authorize() async {
        guard available else { return }
        await reader.authorize()
    }

    func post(title: String, body: String, id: String, category: String? = nil) {
        guard available, state == .allowed else { return }
        UNUserNotificationCenter.current().add(request(title: title, body: body, id: id, category: category))
    }

    func request(title: String, body: String, id: String, category: String?) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if let category { content.categoryIdentifier = category }
        return UNNotificationRequest(identifier: id, content: content, trigger: nil)
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let click = NotificationClick.decide(category: response.notification.request.content.categoryIdentifier,
                                             action: response.actionIdentifier, id: response.notification.request.identifier)
        if click != .nothing { Task { @MainActor in self.route(click) } }
        completionHandler()
    }

    /// A click to the handler it names: Reopen, Reopen on an end notice with its id, or the panel.
    func route(_ click: NotificationClick) {
        switch click {
        case .reopen: onReopen?()
        case .reopenEnded(let id): onReopenEnded?(id)
        case .openPanel: onOpenPanel?()
        case .nothing: break
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list])
    }
}
