import Foundation
import UserNotifications

/// Schedules the routine's reminders as repeating local notifications.
///
/// One request per (item, weekday), so items that only run on hard days only
/// remind on those days. The current catalog needs 45 requests, under iOS's
/// limit of 64 pending notifications per app.
///
/// These are notifications, not Clock alarms: they follow the ring/silent
/// switch and Focus modes. The 05:30 wake-up should also be set in the Clock app.
enum RoutineNotificationService {
    static let identifierPrefix = "routine."

    static func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    /// Replaces every routine reminder with a fresh set from the catalog.
    static func scheduleAll() async throws {
        let center = UNUserNotificationCenter.current()
        await removeAll()

        for item in RoutineCatalog.items where item.alarm {
            for weekday in item.days.weekdays {
                let content = UNMutableNotificationContent()
                content.title = "\(item.timeText) · \(item.title)"
                content.body = item.detail
                content.sound = .default

                var components = DateComponents()
                components.weekday = weekday
                components.hour = item.hour
                components.minute = item.minute

                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
                let request = UNNotificationRequest(
                    identifier: "\(identifierPrefix)\(item.id).\(weekday)",
                    content: content,
                    trigger: trigger
                )
                try await center.add(request)
            }
        }
    }

    static func removeAll() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let ids = pending.map(\.identifier).filter { $0.hasPrefix(identifierPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    static var requestCount: Int {
        RoutineCatalog.items.filter(\.alarm).reduce(0) { $0 + $1.days.weekdays.count }
    }
}
