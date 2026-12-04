import Foundation

/// Which days of the week an item applies to.
///
/// Hard days (Mon, Wed, Fri) carry both the sprint session and the gym session,
/// so the easy days stay genuinely easy and the legs recover between sprints.
enum RoutineDays: String, Codable, Hashable {
    case everyDay
    case hardDays
    case easyDays
    case sunday
    case notHardDays

    /// `Calendar` weekday numbers: 1 is Sunday, 7 is Saturday.
    var weekdays: [Int] {
        switch self {
        case .everyDay: [1, 2, 3, 4, 5, 6, 7]
        case .hardDays: [2, 4, 6]
        case .easyDays: [3, 5, 7]
        case .sunday: [1]
        case .notHardDays: [1, 3, 5, 7]
        }
    }

    func includes(weekday: Int) -> Bool {
        weekdays.contains(weekday)
    }
}

enum RoutineKind: String, Codable, Hashable {
    case wake
    case training
    case hygiene
    case meal
    case study
    case rest
    case sleep

    var symbolName: String {
        switch self {
        case .wake: "sunrise"
        case .training: "figure.run"
        case .hygiene: "drop"
        case .meal: "fork.knife"
        case .study: "book"
        case .rest: "cup.and.saucer"
        case .sleep: "moon.zzz"
        }
    }
}

/// One timed entry in the daily schedule.
struct RoutineItem: Identifiable, Hashable {
    let id: String
    let hour: Int
    let minute: Int
    let durationMinutes: Int
    let title: String
    let detail: String
    let kind: RoutineKind
    var days: RoutineDays = .everyDay
    /// Whether a reminder fires at the start of this item.
    var alarm: Bool = false

    var startMinute: Int { hour * 60 + minute }
    var endMinute: Int { startMinute + durationMinutes }
    var timeText: String { String(format: "%02d:%02d", hour, minute) }
    var isStudy: Bool { kind == .study }
}

/// An untimed daily habit, ticked once per day.
struct RoutineHabit: Identifiable, Hashable {
    let id: String
    let title: String
    let detail: String
}

/// A titled block of guidance shown in the Guide screen.
struct RoutineGuideSection: Identifiable, Hashable {
    var id: String { title }
    let title: String
    let points: [String]
}

/// The 10-day exam routine: 05:30 wake, 22:00 lights out, about 10.8 hours of
/// study blocks a day, sprints and gym on hard days.
///
/// Kept as plain values so the timetable can change without a schema migration.
enum RoutineCatalog {
    /// First day of the plan, 22 Nov 2026.
    static let planStart: DateComponents = DateComponents(year: 2026, month: 11, day: 22)
    static let planLengthDays = 10
    static let studyTargetHours: Double = 90

    static let items: [RoutineItem] = [
        RoutineItem(id: "wake", hour: 5, minute: 30, durationMinutes: 10, title: "Wake up",
                    detail: "500 ml water, then outdoor light. No phone in bed.", kind: .wake, alarm: true),
        RoutineItem(id: "sprints", hour: 5, minute: 40, durationMinutes: 60, title: "Sprints and jumps",
                    detail: "10 min warm-up and drills, 4 build-ups, 6–8 × 30 m all-out with 2 min rest, 3 × 5 broad jumps, 3 × 5 pogo hops, 10 min easy jog, 10 min stretch.",
                    kind: .training, days: .hardDays),
        RoutineItem(id: "cardio", hour: 5, minute: 40, durationMinutes: 50, title: "Easy cardio and mobility",
                    detail: "35 min jog or brisk walk at a pace where you can still talk, then 15 min hips, hamstrings and upper-back mobility.",
                    kind: .training, days: .easyDays),
        RoutineItem(id: "sunday-walk", hour: 5, minute: 40, durationMinutes: 50, title: "Walk and long stretch",
                    detail: "30 min walk, 20 min full-body stretch. Recovery day.", kind: .training, days: .sunday),
        RoutineItem(id: "bath", hour: 6, minute: 40, durationMinutes: 25, title: "Bath and morning skincare",
                    detail: "Gentle cleanser, moisturiser, sunscreen SPF 50. Ketoconazole shampoo on Mon and Thu.", kind: .hygiene),
        RoutineItem(id: "breakfast", hour: 7, minute: 5, durationMinutes: 25, title: "Breakfast",
                    detail: "Idli or dosa with eggs. Protein first.", kind: .meal),
        RoutineItem(id: "b1", hour: 7, minute: 30, durationMinutes: 90, title: "Block 1",
                    detail: "Hardest subject, new material.", kind: .study, alarm: true),
        RoutineItem(id: "b2", hour: 9, minute: 15, durationMinutes: 90, title: "Block 2",
                    detail: "Same subject or the next hardest. Tea at the 9:00 break.", kind: .study),
        RoutineItem(id: "snack-am", hour: 10, minute: 45, durationMinutes: 15, title: "Snack",
                    detail: "30 g peanuts and a boiled egg.", kind: .meal),
        RoutineItem(id: "b3", hour: 11, minute: 0, durationMinutes: 90, title: "Block 3",
                    detail: "Problems and worked examples.", kind: .study),
        RoutineItem(id: "lunch", hour: 12, minute: 30, durationMinutes: 40, title: "Lunch",
                    detail: "Mini meals with a guava, amla or orange. No rice refill.", kind: .meal),
        RoutineItem(id: "nap", hour: 13, minute: 10, durationMinutes: 20, title: "Power nap",
                    detail: "20 minutes, alarm set.", kind: .rest),
        RoutineItem(id: "b4", hour: 13, minute: 30, durationMinutes: 90, title: "Block 4",
                    detail: "Second subject. Test yourself before re-reading.", kind: .study, alarm: true),
        RoutineItem(id: "tea-pm", hour: 15, minute: 0, durationMinutes: 15, title: "Break, last tea",
                    detail: "No caffeine after this.", kind: .rest),
        RoutineItem(id: "b5", hour: 15, minute: 15, durationMinutes: 90, title: "Block 5",
                    detail: "Previous-year papers against a timer.", kind: .study),
        RoutineItem(id: "gym", hour: 16, minute: 45, durationMinutes: 45, title: "Gym: strength",
                    detail: "Dumbbell full-body session A or B. See Guide.", kind: .training, days: .hardDays, alarm: true),
        RoutineItem(id: "walk-pm", hour: 16, minute: 45, durationMinutes: 30, title: "Snack and 20-minute walk",
                    detail: "Sundal or roasted chana with buttermilk.", kind: .meal, days: .notHardDays),
        RoutineItem(id: "b6", hour: 17, minute: 30, durationMinutes: 90, title: "Block 6",
                    detail: "Mixed practice across subjects.", kind: .study, alarm: true),
        RoutineItem(id: "dinner", hour: 19, minute: 0, durationMinutes: 40, title: "Dinner and 10-minute walk",
                    detail: "Chapati with chicken, fish, egg, chana or dal.", kind: .meal),
        RoutineItem(id: "b7", hour: 19, minute: 40, durationMinutes: 90, title: "Block 7",
                    detail: "Weak topics and your doubts list.", kind: .study),
        RoutineItem(id: "recall", hour: 21, minute: 10, durationMinutes: 20, title: "Night recall",
                    detail: "Blank page: write everything from today, then check gaps.", kind: .study),
        RoutineItem(id: "skincare-pm", hour: 21, minute: 30, durationMinutes: 30, title: "Night skincare, phone out of the room",
                    detail: "Cleanse, wait 20 min, tretinoin on its nights, moisturiser. Write tomorrow's Block 1 goal.", kind: .hygiene, alarm: true),
        RoutineItem(id: "sleep", hour: 22, minute: 0, durationMinutes: 450, title: "Lights out",
                    detail: "7½ hours to 05:30.", kind: .sleep, alarm: true),
    ]

    static let habits: [RoutineHabit] = [
        RoutineHabit(id: "habit.water", title: "3 L water", detail: "A 1 L bottle refilled three times."),
        RoutineHabit(id: "habit.protein", title: "Protein at every meal", detail: "Eggs, chicken, fish, chana or dal."),
        RoutineHabit(id: "habit.nofried", title: "Nothing deep-fried", detail: "No vada, bajji, parotta, puffs or chicken 65."),
        RoutineHabit(id: "habit.sunscreen", title: "Sunscreen on", detail: "SPF 50 every morning, more so on tretinoin."),
        RoutineHabit(id: "habit.urges", title: "Urge plan held", detail: "Phone out of the bedroom, blocker on, urges met with a walk or 20 push-ups."),
    ]

    static func items(for date: Date, calendar: Calendar = .current) -> [RoutineItem] {
        let weekday = calendar.component(.weekday, from: date)
        return items.filter { $0.days.includes(weekday: weekday) }
    }

    static var fullDayStudyMinutes: Int {
        items.filter(\.isStudy).reduce(0) { $0 + $1.durationMinutes }
    }

    static func studyMinutes(completed ids: [String]) -> Int {
        let done = Set(ids)
        return items.filter { $0.isStudy && done.contains($0.id) }.reduce(0) { $0 + $1.durationMinutes }
    }

    /// The item running at `date`, and the one after it.
    static func nowAndNext(at date: Date, calendar: Calendar = .current) -> (now: RoutineItem?, next: RoutineItem?) {
        let today = items(for: date, calendar: calendar)
        let minute = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
        let current = today.last { $0.startMinute <= minute }
        let following = today.first { $0.startMinute > minute }
        return (current ?? today.last, following ?? today.first)
    }

    static func planDates(calendar: Calendar = .current) -> ClosedRange<Date>? {
        guard let start = calendar.date(from: planStart),
              let end = calendar.date(byAdding: .day, value: planLengthDays - 1, to: start) else { return nil }
        return calendar.startOfDay(for: start)...calendar.startOfDay(for: end)
    }

    static let guide: [RoutineGuideSection] = [
        RoutineGuideSection(title: "Gym A (Mon, Fri), 45 min", points: [
            "Goblet or dumbbell front squat 4 × 6",
            "Dumbbell Romanian deadlift 3 × 8",
            "Dumbbell bench or floor press 4 × 6",
            "One-arm dumbbell row 3 × 8 each side",
            "Rest 2 min on the first two lifts. When every set hits the top of the range, go heavier.",
        ]),
        RoutineGuideSection(title: "Gym B (Wed), 45 min", points: [
            "Bulgarian split squat 3 × 6 each leg",
            "Dumbbell push press 4 × 5, driven fast from the legs",
            "Pull-ups or band rows 3 × as many as you can",
            "Single-leg Romanian deadlift 3 × 8 each leg",
            "Plank 3 × 40 s",
        ]),
        RoutineGuideSection(title: "Acceleration and explosiveness", points: [
            "Sprint all-out for 30 m, then rest fully. Tired sprints train you to be slow.",
            "Start from a 3-point or falling start, low body angle, short powerful first steps.",
            "Jumps before lifting, never when exhausted: broad jumps and pogo hops.",
            "Getting stronger in the squat and Romanian deadlift directly feeds acceleration.",
            "Losing fat improves sprint speed more than any drill: less mass to move.",
        ]),
        RoutineGuideSection(title: "Height", points: [
            "At 20, growth plates are usually closed or closing, so sprints and hanging will not add bone length.",
            "What you can gain: 1–2 cm of standing height from posture (upper-back and hip-flexor mobility, strong glutes) and sleep.",
            "If you want a definite answer, a doctor can order a hand and wrist X-ray for bone age.",
        ]),
        RoutineGuideSection(title: "Fat loss and hormones (174 cm, 78 kg)", points: [
            "Aim for 0.5 kg a week: mini meals instead of full meals, no fried food, protein at every meal.",
            "Protein target about 110–125 g; eggs, chicken, fish, chana and dal are the cheap sources.",
            "Testosterone is mostly protected by sleep (7½ h), strength training, losing excess fat and sunlight. Skip 'test booster' supplements.",
            "Weigh yourself on the same morning each week, after the toilet, before food.",
        ]),
        RoutineGuideSection(title: "Tretinoin, used without wrecking your skin", points: [
            "It is a prescription retinoid in India (for example Retino-A 0.025%). Get a dermatologist to confirm it suits your acne first.",
            "Start at 0.025%. Weeks 1–2: 2 nights a week. Weeks 3–4: 3 nights. Then alternate nights if your skin is calm.",
            "Wash, pat dry and wait 20 minutes. Use a pea-sized amount for the whole face, keeping away from eyes, nostrils and lips.",
            "If it stings or peels, put moisturiser on first and tretinoin over it.",
            "Same night: no scrubs, acids, benzoyl peroxide or vitamin C. Use those in the morning or not at all.",
            "A purge in weeks 2–8 is normal and cannot be fully avoided; a slow start keeps it mild. Results take 8–12 weeks.",
            "Sunscreen SPF 50 every morning is non-negotiable. Never use tretinoin in the groin.",
            "Gentler alternative to start with: adapalene 0.1% gel, available without the same strength.",
        ]),
        RoutineGuideSection(title: "Finding root causes", points: [
            "Blood tests to ask for: CBC, ferritin, vitamin D, vitamin B12, fasting insulin with glucose, and morning (8–10 am) total testosterone. TSH is already normal.",
            "Hair fall: low ferritin, low vitamin D or B12, last summer's raised TSH, exam stress, or pattern hair loss (temples and crown, family history). A dermatologist's scalp check separates these.",
            "Dandruff: usually seborrhoeic dermatitis from Malassezia yeast. Ketoconazole 2% shampoo twice a week, lathered 5 minutes. Don't leave oil on the scalp.",
            "Acne: hormones, high-sugar food and skim milk, sweat and friction, picking. Itchy identical bumps on the forehead or chest may be fungal instead.",
            "Groin darkening: friction and sweat from tight underwear, fungal infection (itchy, ring-shaped edge, common in Chennai's humidity), or acanthosis nigricans (velvety dark folds at neck or armpits, a sign of insulin resistance). Avoid steroid mix creams sold over the counter.",
            "Masturbation does not cause hair fall, acne or low testosterone. It matters only when it eats sleep or study time.",
        ]),
        RoutineGuideSection(title: "Urge control", points: [
            "Phone and laptop out of the bedroom from 21:30. Porn blocked at DNS or with an app blocker.",
            "Notice the trigger: late night, boredom, a stuck study block, scrolling.",
            "When an urge hits: stand up, leave the room, 20 push-ups or cold water on the face, then the next small task.",
            "Track it in the daily habits, without punishing a slip; the trend over 10 days is what counts.",
        ]),
    ]
}
