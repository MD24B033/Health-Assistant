import Foundation
import SwiftData

/// One day of the daily routine: which schedule items and habits were ticked,
/// and what was spent on food.
///
/// The schedule itself is not stored. It lives in `RoutineCatalog` as value
/// types, so changing the timetable never needs a migration; a log only keeps
/// the stable string ids of what was completed. An id that the catalog no
/// longer contains is simply ignored when counting.
@Model
final class RoutineDayLog {
    var id: UUID = UUID()
    /// Start of the logged day in the user's calendar.
    var day: Date = Date()
    /// Ids from `RoutineCatalog.items` and `RoutineCatalog.habits`.
    var completedItemIDs: [String] = []
    /// Food spend for the day, in rupees. Nil until entered.
    var spentRupees: Int?
    var notes: String = ""
    var updatedAt: Date = Date()

    init(day: Date, calendar: Calendar = .current) {
        self.id = UUID()
        self.day = calendar.startOfDay(for: day)
        self.completedItemIDs = []
        self.spentRupees = nil
        self.notes = ""
        self.updatedAt = Date()
    }
}

extension RoutineDayLog {
    func isDone(_ itemID: String) -> Bool {
        completedItemIDs.contains(itemID)
    }

    func toggle(_ itemID: String) {
        if let index = completedItemIDs.firstIndex(of: itemID) {
            completedItemIDs.remove(at: index)
        } else {
            completedItemIDs.append(itemID)
        }
        updatedAt = Date()
    }

    /// Minutes of study ticked off on this day.
    var studyMinutes: Int {
        RoutineCatalog.studyMinutes(completed: completedItemIDs)
    }
}
