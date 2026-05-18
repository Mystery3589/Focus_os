# Disciplo — App Functionalities (How they work)

This document is a practical “what the app does + how it works in code” overview for **Disciplo**.

The app is a Focus + Missions (quests) productivity game with light RPG progression, habits, and a workout system.

---

## High-level architecture

### Navigation (routes)
Routes are defined in `lib/config/routes.dart` and rendered inside `AppShell` (`lib/shared/widgets/app_shell.dart`).

Main routes you can navigate to:

- `/` — Dashboard
- `/quests` — Missions (quests)
- `/quests/analytics` — Missions analytics (entry that returns back to Missions)
- `/focus` — Focus sessions (can be opened with query params)
- `/stats` — Analytics hub (supports `?tab=missions|habits|workout`)
- `/habits` and `/habits/analytics`
- `/workout` and `/workout/analytics`
- `/inventory`, `/equipment`, `/skills`, `/combat`, `/calendar`
- `/settings`, `/settings/profile`, `/settings/instructions`, `/settings/sync`
- `/ai-inbox` — AI Inbox screen
- `/allocate-stats` — Manual stat allocation screen

### State + persistence
Most user data lives in a single state object: `UserStats` (`lib/shared/models/user_stats.dart`).

- Runtime state is managed by Riverpod via `userProvider` (`lib/shared/providers/user_provider.dart`).
- Persistence uses `SharedPreferences` (see `_saveUserStats()` in `UserNotifier`).
- Cloud restore/import operations create **local restore points** first (see Local Backups below).

### “AI” in this app
The app has an **AI Mentor / AI Inbox** system (not a full LLM by default):

- Messages are stored in `UserStats.pendingAiMessage` (one-shot banner) and `UserStats.aiInbox` (inbox history).
- The Dashboard listens for `pendingAiMessage` and displays a banner toast, then clears it.
  - Implementation: `lib/features/dashboard/dashboard_screen.dart`
- Many features generate AI messages when something meaningful happens (unlocks, schedule changes, workout completion, etc.).
  - Implementation: `lib/shared/providers/user_provider.dart`

---

## Dashboard

**Where:** `lib/features/dashboard/dashboard_screen.dart`

What it does:

- Shows your RPG status: level/XP, HP/MP, fatigue, gold, and core stats.
- Shows quick actions to jump into key areas.
- Shows an **AI Mentor** panel + banner-style messages.
- Shows preview sections:
  - **Active Missions** (link to `/quests`)
  - **Workout** (link to `/workout`, plus plan preview)
  - **Equipment** (link to `/equipment`)

Important behavior:

- First-time onboarding prompts for your name once.
  - Uses `prefHasOnboardedName` in `SharedPreferences` to avoid an Android race showing the prompt repeatedly.

---

## Missions (Quests)

**Where:** `lib/features/quests/quests_screen.dart`

What it does:

- Create and manage missions.
- Multi-sort and filter missions by:
  - skill, status (running/paused/abandoned/none), difficulty, priority, and mission type (daily/weekly/etc.).
- Missions can be started in Focus.

How it works:

- Missions are stored in `UserStats.quests`.
- Sorting/filtering uses `QuestSortingService` (`lib/shared/services/quest_sorting_service.dart`).
- “Session status” is derived from focus sessions linked to a mission.

### Missions analytics entry

**Route:** `/quests/analytics`

- This is a wrapper entry point so that **Back** returns to Missions.
- Implementation: `lib/features/quests/mission_analytics_screen.dart`

---

## Focus (Sessions + Pomodoro + breaks)

**Where:** `lib/features/focus/focus_screen.dart`

What it does:

- Start focus sessions either:
  - attached to a mission, or
  - as a custom session heading.
- Tracks time using **segments** (start/end slices) so pause/resume works correctly.
- Supports break offers and configurable break settings.
- Can play white noise / sounds (via shared services).

How it works:

- Focus state is stored in `UserStats.focus`.
- Session operations (start/pause/resume/abandon, break offers, etc.) are in `UserNotifier`.
- Break offers are computed by `offerBreakForSession(...)` and shown via a dialog in the screen.

Deep-link support:

- `/focus?missionId=...&heading=...&autostart=true` (see `routes.dart`).

---

## Habits

**Where:** `lib/features/habits/habits_screen.dart`

What it does:

- Add habits.
- View habits on a chosen day (date picker controls).
- Track streaks (current streak and “last N days” counts).
- Archive/unarchive habits.

Important rule:

- Once a habit is marked complete for a specific date, it **cannot be undone** for that date.
  - Enforced in provider logic.

How it works:

- Habits are stored in `UserStats.habits`.
- Completion uses dayKeys (`YYYYMMDD`) for stable date matching.

### Habit analytics

**Route:** `/habits/analytics`

- Full-screen analytics page, also embeddable inside the analytics hub.
- Implementation: `lib/features/habits/habit_analytics_screen.dart`

---

## Workout

**Where:**

- Workout page: `lib/features/workout/workout_screen.dart`
- Plan generation: `lib/shared/services/workout_plan_service.dart`
- Data model: `lib/shared/models/workout.dart`
- Completion/adaptation logic: `lib/shared/providers/user_provider.dart`

What it does:

- Shows today’s day + focus area (upper/lower/core/full), **or** a rest-day recovery plan.
- Shows warm-up and workout exercises with:
  - sets, reps/time per set
  - exercise descriptions (“coach tips”)
- Lets you log:
  - height/weight, goal weight
  - disability options (missing arms/legs) that adapt the plan
- Lets you mark a workout complete and rate difficulty:
  - Very easy / Easy / Normal / Difficult / Very difficult

### Workout schedule customization (workout days + rest days)

You can customize your weekly schedule inside the Workout Profile dialog:

- Choose **training days** (Mon–Sun)
- Choose **rest days** (Mon–Sun)
- “Rest wins” if both are selected
- Safety:
  - at least 1 workout day
  - at least 1 rest day

There is also an **“AI Auto-setup schedule”** button that selects a baseline schedule based on whether your goal weight implies losing, gaining, or maintaining.

How it works:

- Schedule lives in `WorkoutProfile.workoutDays` / `WorkoutProfile.restDays`.
- `WorkoutPlanService.generateTodayPlan(...)` checks whether today is a rest day:
  - Rest day → “active recovery” plan (mobility/walk/breathing)
  - Workout day → normal plan (upper/lower/core/full)
- Rest-day completions do not change intensity progression.

### Workout analytics

**Route:** `/workout/analytics`

Tracks and visualizes:

- calories (last 30 days)
- difficulty trends
- streaks and best streak
- best hours (time buckets when you complete workouts)
- weight trend slope + goal ETA (best-effort)
- 7-day and 30-day consistency
- “burnout risk” heuristic

Implementation: `lib/features/workout/workout_analytics_screen.dart`

---

## Analytics hub (switcher)

**Route:** `/stats`

**Where:** `lib/features/analytics/analytics_hub_screen.dart`

What it does:

- Provides a single analytics “hub” with a segmented switch for:
  - Missions
  - Habits
  - Workout

How it works:

- The hub embeds other analytics pages using an `embed: true` mode so they render without their own Scaffold.
- Deep-linking works via:
  - `/stats?tab=missions|habits|workout`

---

## Inventory & Equipment

**Routes:** `/inventory`, `/equipment`

What it does:

- Inventory shows items you own.
- Equipment shows items you have equipped (and/or previews them on the dashboard).

How it works:

- Stored in `UserStats.inventory` and `UserStats.equipment`.
- UI is in `lib/features/inventory/` and `lib/features/equipment/`.

---

## Skills

**Route:** `/skills`

What it does:

- Track skill goals.

How it works:

- Stored in `UserStats.skills`.
- UI is in `lib/features/skills/skills_screen.dart`.

---

## Combat

**Route:** `/combat`

What it does:

- Provides a lightweight combat/progression experience tied into the RPG layer.

How it works:

- Combat models/services live under `lib/shared/models/` and `lib/shared/services/`.
- UI is in `lib/features/combat/combat_screen.dart`.

---

## Calendar

**Route:** `/calendar`

What it does:

- Shows events/festivals (online/local sources) and related tracking.

How it works:

- UI is in `lib/features/calendar/calendar_screen.dart`.
- Supporting services live in `lib/shared/services/`.

---

## Settings

**Routes:**

- `/settings`
- `/settings/profile`
- `/settings/instructions`
- `/settings/sync`

What it does:

- Profile editing (name, job/title selection, stats management).
- Instructions/help.
- Cloud storage / Drive sync settings.

---

## Cloud storage (Google Drive) + backups

**Where:**

- UI: `lib/features/settings/cloud_sync_screen.dart`
- Drive sync engine: `lib/shared/services/drive_sync_service.dart`
- Local restore points: `lib/shared/services/local_backup_service.dart`
- Encryption: `lib/shared/services/backup_crypto_service.dart`

### Google Drive sync behavior

Drive uses the hidden **AppData** folder and stores:

- `focus_flutter_latest.json` (the latest full user data)
- optional daily snapshots

Key options:

- **Drive is primary storage**: treat Drive as the main source of truth; local is a cache.
- **Auto-upload**: best-effort debounced uploads.
- **Auto-download on open**: best-effort “pull remote changes”.

### Conflict protection

If the app detects that:

- local changed since last successful upload, **and**
- remote changed since last successful upload

…it sets a **conflict pending** flag and pauses auto-sync to avoid data loss.

You then resolve it from the Cloud Storage screen by choosing whether to overwrite local or upload local.

### Local restore points

Before destructive operations (like overwriting local via a cloud restore), the app stores a small history of restore points in `SharedPreferences`:

- Implementation: `LocalBackupService`
- Stored with a max history (default 6).

### Optional encryption

Backup encryption is passphrase-based AES-GCM with PBKDF2 key derivation:

- Encrypted payloads start with a marker prefix: `FOCUS_ENC_V1|...`
- Passphrase is stored per-device in secure storage (not on web).

Implementation: `BackupCryptoService`

### Desktop OAuth (Windows/Linux)

Desktop sign-in uses a loopback OAuth flow and requires:

- `GOOGLE_OAUTH_DESKTOP_CLIENT_ID`
- `GOOGLE_OAUTH_DESKTOP_CLIENT_SECRET`

Common practice in this repo is to keep them in `.env` and use `--dart-define-from-file=.env`.

---

## AI Inbox

**Route:** `/ai-inbox`

**Where:** `lib/features/ai_inbox/ai_inbox_screen.dart`

What it does:

- Stores coach/mentor messages and system guidance.
- The bell icon (`AiInboxBellAction`) appears on many pages and opens the inbox.

How it works:

- Messages are stored in `UserStats.aiInbox`.
- A one-shot banner is triggered via `UserStats.pendingAiMessage`.

Examples of messages:

- achievement unlock summaries
- workout schedule updates
- workout completion summaries

---

## Notes for contributors

- Prefer adding new behavior through `UserNotifier` in `lib/shared/providers/user_provider.dart` so it’s persisted and sync-safe.
- Any changes to models in `lib/shared/models/` should preserve legacy JSON compatibility.
- When adding new screens, wire routes in `lib/config/routes.dart` and ensure tab highlighting remains correct in `AppShell`.
