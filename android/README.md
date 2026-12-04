# Health Timeline: Android

A native Android app (Kotlin, Jetpack Compose, Room) for tracking daily
wellbeing and health records, with reminders that let you log straight from the
notification. Anyone can use it: everything personal (routine, habits,
counters, reminders, guide) is data in the app's own database, loaded from a
template or a setup file and editable in the app.

> **Build status:** builds cleanly (`gradlew assembleDebug`) and all 7 unit
> tests pass (`gradlew testDebugUnitTest`). The debug APK is at
> `app/build/outputs/apk/debug/app-debug.apk`.
>
> Command-line build on this laptop: JDK 17 is in `%USERPROFILE%\.jdks`, the
> SDK is in `%LOCALAPPDATA%\Android\Sdk`. Set `JAVA_HOME` to the JDK, then run
> `gradlew.bat assembleDebug`.

## What it does

| Tab | |
|---|---|
| **Today** | Check-in (mood, energy, stress, how connected you felt), sleep, exercise, time with people, daydreaming, screen time, body measurements, "caught it" counters, habits, medication ticks, next appointment, today's win and notes. A supportive message appears after several low-mood days. |
| **Routine** | Your daily schedule with a "now" highlight and tick-offs, optional study-hours plan, and your own guide notes. |
| **Mind** | Thought records (CBT-style, with thinking-pattern tags), WOOP plans, 7-day counter totals, your most common patterns. |
| **Records** | Medications (with dose reminder times), appointments (auto reminder), symptoms, lab results, notes. |
| **Trends** | Charts for every daily measure, lab-result trends with your reference range, and comparisons from your own data ("mood after 7h+ sleep vs shorter nights"). |

**Notifications** (Settings → Customise → Logging reminders):

- **Mood:** Low / Okay / Good buttons on the notification. One tap logs it.
- **Sleep:** type the hours ("7.5", "7:30") into the notification.
- **Win:** type today's win into the notification.
- **Daily log:** tapping it opens Today.
- **Routine items** marked 🔔 send a notification with a **Done** button when they start.
- **Medications** send a notification with a **Taken** button at each reminder time.
- **Appointments** remind you ahead of time (2 h before by default).

Only one alarm is ever set: the next moment something is due. Changing any
setting re-plans it, and it survives reboots, time-zone changes and app updates.

## Project layout

```
app/src/main/java/app/healthtimeline/
├── HealthApp.kt              application: database, repository, setup manager
├── data/                     Room entities, DAO, database, Repo (all writes go through it)
├── model/                    record schemas (drive the generic editor), insights
├── notify/                   ReminderPlanner (pure), ReminderScheduler (AlarmManager),
│                             Notifications (channels, actions, typed replies), receivers
├── setup/                    setup files, templates, import/export, full backup
└── ui/                       Compose screens, components, charts
app/src/main/assets/templates/    templates every user sees (starter, blank)
app/src/debug/assets/templates/   personal.json: only in debug builds
app/src/test/                     JVM unit tests for the reminder planner
```

**Data model.** Daily data (`day_log`, `completion`, `counter_value`), the
user's setup (`routine_item`, `habit`, `counter`, `guide_section`,
`reminder`), records in one `record` table (fields as JSON, described by
`model/Schemas.kt`), and `setting` key-values. Every row carries `updatedAt`,
and records use a `deleted` flag instead of being removed, so a sync layer can
be added later without changing the schema.

**Templates and setup files.** A setup file (`format: health-timeline-setup`)
holds routine, habits, counters, guide, reminders, settings and optionally
medications, but never logged data. New users pick a template on first launch
or import a file. Settings → Templates & files exports your setup to share. A
**backup** (`format: health-timeline-backup`) holds everything, and restoring it
keeps whichever copy of each row is newer.

**Your personal setup** is in `app/src/debug/assets/templates/personal.json`.
A debug build from Android Studio pre-selects it on first launch. A release
build doesn't contain it; to use it there, import the same file from
Settings → Import file.

## First build

1. Install **Android Studio** (it includes the JDK and Android SDK).
2. **File → Open** this `android/` folder. Studio downloads Gradle 8.11.1 and
   the libraries on the first sync, which needs a good connection.
3. If Studio reports the Gradle wrapper jar is missing, run
   `gradle wrapper --gradle-version 8.11.1` from its terminal, or let Studio
   fix it when it offers.
4. Run the `app` configuration on your phone (USB debugging on) or an emulator.
5. Run the unit tests: right-click `app/src/test` → Run tests.

On the phone, when asked, allow **notifications**. Then in **Settings →
Reminders & permissions**, allow **exact alarms**. On Xiaomi, Oppo, Vivo,
Realme or Samsung phones, also set battery use to **Unrestricted**, or reminders
may be killed.

## Permissions

| Permission | Why |
|---|---|
| `POST_NOTIFICATIONS` | Reminders (asked at first launch on Android 13+). |
| `SCHEDULE_EXACT_ALARM` | Reminders on the minute; without it they can run a few minutes late. |
| `RECEIVE_BOOT_COMPLETED` | Re-arm reminders after a restart. |
| `VIBRATE` | Notification vibration. |

Future hardware features (step counter, Health Connect, heart rate from a
watch, a home-screen widget) slot in as new permissions plus a source writing
into `day_log`.
