import Foundation
import UserNotifications

/// A rest ends in a notification, not just on screen.
///
/// The countdown in ContentView is driven by a timer, and timers stop when the app
/// is suspended — so with the screen off, nothing used to fire. Scheduling the
/// notification the moment a set is ticked means the phone buzzes on time whether
/// the app is open, in the background, or locked.
final class RestAlerts: NSObject, UNUserNotificationCenterDelegate {
    static let shared = RestAlerts()

    private let id = "gain.rest"

    /// Ask once, on first appearance. Safe to call every launch.
    func ask() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// One notification, at the moment the rest is due to end.
    func schedule(at date: Date, label: String) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])

        let seconds = date.timeIntervalSinceNow
        guard seconds > 0.5 else { return }

        let content = UNMutableNotificationContent()
        content.title = "Rest over"
        content.body = label
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    /// Pull the alert back — the strap is still high, or the rest was cancelled.
    func cancel() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }

    /// In the foreground the banner is the alert, so the old system ding is gone.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler:
                                    @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
