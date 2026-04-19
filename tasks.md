
# Disciplo — Premium roadmap & task backlog

This is the editable master checklist for making Disciplo feel **professional / premium** (Titan-OS style cockpit) while also improving **product hardening** (stability, sync safety, security, a11y, performance).

Note: Disciplo no longer includes RPG-style systems like combat, inventory, or equipment. Related backlog items have been removed.

## Conventions

- Priority tags:
	- **[P0]** = highest impact / unblockers / foundational
	- **[P1]** = strong impact, next
	- **[P2]** = later / nice-to-have
- Checkbox meanings:
	- **[x]** = already implemented in repo (verified)
	- **[ ]** = planned / not done yet
	- **[-]** = optional idea (do only if it still feels worth it later)

Suggested workflow: pick **1× [P0] + 2× [P1]** per week and ship them as small PRs.

## Index

- [Done recently](#done-recently-already-implemented)
- [Design system (global)](#design-system-global)
- [Dashboard](#dashboard)
- [Missions (Quests)](#missions-quests)
- [Focus](#focus)
- [Habits](#habits)
- [Workout](#workout)
- [Analytics hub + graphs](#analytics-hub--graphs)
- [Skills](#skills)
- [Calendar](#calendar)
- [Settings](#settings)
- [Cloud sync + backups](#cloud-sync--backups)
- [AI Inbox](#ai-inbox)
- [Quality bar (a11y/perf/testing)](#quality-bar-a11yperftesting)

---


## Design system (global)

### Visual consistency (tokens, surfaces, spacing)


- [x] [P0] Standardize card padding variants: `cardPaddingDense` and `cardPaddingStandard` and use them everywhere

- [x] [P2] Formalize a surface ladder (`background`, `surface`, `surface2`) and remove custom gradients where unnecessary

### Typography

- [x] [P0] Pick and bundle a premium font family as assets (no runtime fetching) and set `ThemeData.fontFamily`
- [x] [P0] Normalize title casing + letterSpacing (avoid all-caps blocks)
- [x] [P1] Ensure tabular numerals are used for all KPI/timer/XP numeric displays
- [x] [P1] Standardize line-height and caption styles across analytics captions/tooltips
- [x] [P2] Add a “numeric emphasis” style helper (for big numbers, same weight/height across app)

### Components (reusable premium widgets)

- [x] [P0] Define a canonical “PanelCard” API and migrate analytics panels + key screens to it
- [x] [P1] Add skeleton loaders for cards/charts (no jarring empty pops)

- [x] [P2] Add a `PremiumToast/Snackbar` style with consistent colors + icon

### Motion & interaction polish


- [x] [P0] Ensure keyboard focus highlights are consistent across all interactive widgets (desktop/web)
- [x] [P1] Add subtle chart entrance animation wrapper (disabled when Reduce Motion)
- [x] [P2] Add haptic patterns (optional setting) for key actions (start/pause/complete) — verified: flutter test

---

## Dashboard

- [x] [P1] Make dashboard sections reorderable (simple up/down, persisted)
- [x] [P2] Add an optional “compact dashboard” toggle for desktop

Files to touch:

- `lib/features/dashboard/dashboard_screen.dart`

---

## Missions (Quests)

### Premium UX

- [x] [P0] Unify mission list tile visuals: title, tags, status chip, trailing actions (same layout everywhere)

- [x] [P1] Add a mission details panel with:
	- last 7 days focus minutes
	- sessions count
	- best hour/day
- [x] [P1] Add “Start Focus” and “Plan session” CTAs inside mission card
- [x] [P2] Add multi-select + bulk actions (archive, change skill, reprioritize) — verified: flutter test

### Product / robustness

- [x] [P2] Add export/share of a mission summary (copy to clipboard) — verified: flutter test

---

## Focus

### Premium timer experience

- [x] [P1] Add intent presets (Deep work / Study / Custom) and persist last-used preset
- [x] [P1] Add distraction log quick action (even if it’s just a local note list)
- [x] [P2] Add subtle ambient background that reacts to “running vs paused” (disabled on Reduce Motion) — verified: flutter test

### Product / hardening

- [x] [P0] Ensure focus session state is resilient to app resume/clock changes (tests for edge cases)
- [x] [P1] Add “lock focus controls” optional toggle (prevent accidental taps)
- [x] [P2] Add “Focus Shield” integrations UI (where supported) + safe fallbacks

---

## Habits

### Premium UX

- [x] [P0] Habit list: standardize row height, spacing, and completion affordance
- [x] [P0] Add habit details drawer/panel:
	- streak
	- last 30 days completion mini heatmap
	- best weekday
- [x] [P1] Add habit groups/tags and group headers
- [x] [P1] Add a “Coach tip” for habit (simple deterministic rules + user notes) — verified: flutter test
- [x] [P2] Add habit templates (common habit sets) — verified: flutter test

### Product / robustness

- [x] [P0] Add migration tests for any future habit schema changes (keep legacy JSON compatible)
- [x] [P1] Add reminders strategy (if notifications are enabled) + clear on/off per habit — verified: flutter test
- [x] [P2] Add habit export (CSV / copy summary) — verified: flutter test

---

## Workout

### Premium UX

- [x] [P0] Improve workout plan readability:
	- section headers (Warm-up / Main / Finisher / Recovery)
	- clear sets/reps typography
	- rest-day plan styling distinct from training day
- [x] [P0] Add “Start workout timer” mode (simple interval timer per exercise)
- [x] [P1] Add exercise substitution UI (“Swap this exercise”) — verified: flutter test
- [x] [P1] Add “weekly schedule view” (workout vs rest days) with quick edit — verified: flutter test
- [x] [P2] Add achievements/unlocks for consistency (streak milestones) — verified: flutter test

### Product / hardening

- [x] [P0] Add guardrails for calorie/ETA computations (avoid misleading numbers; add “estimate” labels)
- [x] [P1] Add unit tests for workout intensity deload logic edge cases
- [x] [P2] Add import/export for workout history (JSON/CSV) — verified: flutter test

---

## Analytics hub + graphs

### Premium cockpit density


- [x] [P0] Standardize chart styling helpers (axis labels, grid, colors, tooltips) used by Missions/Habits/Workout analytics
- [x] [P0] Add comparison deltas vs previous period for key KPIs (Focus time, Sessions, XP)
- [x] [P1] Add “What this means” tooltips on each KPI tile and chart
- [x] [P1] Add export options:
	- copy summary to clipboard
	- CSV export (at least for focus history)
- [x] [P2] Add snapshot image export of analytics (shareable card) — verified: flutter test

### More graphs (ideas bucket)

- [x] [P1] Add “rolling average” overlay option on trends (7-day rolling)
- [x] [P1] Add “session start time distribution” (by hour) with tooltip
- [x] [P2] Add “streak timeline” chart (calendar-style strip) — verified: flutter test
- [x] [P2] Add “missions vs custom sessions ratio” chart — verified: flutter test

---

## Skills

- [x] [P0] Make skill cards consistent: title, level/progress, related missions
- [x] [P1] Add “skill goals” panel (weekly target minutes per skill) — verified: flutter test
- [x] [P2] Add skill insights: best day/time for that skill — verified: flutter test

---

## Calendar

- [x] [P0] Standardize calendar event cards with premium layout and consistent iconography
- [x] [P1] Add filter chips (local/online/festivals/quests)
- [x] [P2] Add “focus plan for event” CTA (create mission from event) — verified: flutter test

---

## Settings

### Product / security

- [x] [P2] Add audit log viewer (sync actions, restores, critical changes) — verified: flutter test

---

## Cloud sync + backups

- [x] [P1] Add backup encryption onboarding:
	- set passphrase
	- confirm passphrase
	- test decrypt sample
- [x] [P1] Add “health checks” (Drive permissions, quota, token expiry) + clear user-facing actions
- [x] [P2] Add per-backup metadata (app version, schema version, device label) — verified: flutter test

---

## AI Inbox
- [x] [P0] Standardize inbox message cards (type icon, timestamp, severity accent)
- [x] [P1] Add message categories and filters (coach/system/unlocks/sync)
- [x] [P1] Add “pin/save” messages
- [x] [P2] Add search in inbox

---

## Quality bar (a11y/perf/testing)

### Accessibility

- [x] [P0] Keyboard navigation pass across desktop/web (focus order + visible focus)
- [x] [P0] Add semantics labels for icon-only buttons + charts (text summary below charts)
- [x] [P1] Contrast audit for dark theme (text, borders, charts) — verified: flutter test
- [x] [P2] Add a “high contrast” option (if needed) — verified: flutter test

### Performance

- [x] [P0] Cap chart points/buckets consistently across analytics screens (avoid huge data sets)
- [x] [P1] Memoize analytics aggregations by selected range (avoid recomputing on every build)
- [x] [P1] Reduce rebuild hotspots in large screens (split widgets, const, selectors) — verified: flutter test
- [x] [P2] Add a dev-only perf overlay toggle (FPS + rebuild counts) — verified: flutter test

### Testing

- [x] [P1] Add golden tests for key components (CyberCard, KPI tiles) if you want pixel-level stability — verified: flutter test
- [x] [P1] Add more migration tests whenever models change (habits/workout/focus) — verified: flutter test
- [x] [P2] Add smoke test that navigates all main routes and asserts no crashes

