# Docs index — what to trust first

Last updated 8 December 2026.

Anything in `docs/archive/` is superseded and kept only as a record. Read it
for history, not for how the app works today.

## Start here

| Doc | What it answers |
|---|---|
| [`RESPONSIVE.md`](RESPONSIVE.md) | How sizing works. **Read before touching any layout** — every widget sizes in design units, and the tablet/landscape behaviour is not obvious. |
| [`ARCHITECTURE.md`](ARCHITECTURE.md) | Project structure, controllers, routing. |
| [`DESIGN_SYSTEM.md`](DESIGN_SYSTEM.md) | Colours, typography, shared widgets. |
| [`SCREENS.md`](SCREENS.md) | The screen inventory and what each one is for. |

## Current state — 8 December 2026

* Toolchain: Flutter **3.50.1 via FVM** (`fvm flutter ...`).
* Live backend on Railway (`Dan_D_Backend`); code is on GitHub
  (`Muhammad-Faizkhan/Dand`). Sections below that say "no backend" / "no git"
  are out of date.
* `fvm flutter analyze` has no errors or warnings. **`fvm flutter test` is
  137 passed / 72 failed** — causes in
  [`../SESSION-2026-12-16.md`](../SESSION-2026-12-16.md).

## Session logs

Newest first. The most recent doubles as the current state of play.

| Date | |
|---|---|
| [`../SESSION-2026-12-16.md`](../SESSION-2026-12-16.md) | 1.0.1 (4) build, button loader, Stripe check, test fixes |
| [`../SESSION-2026-12-08.md`](../SESSION-2026-12-08.md) | OTP removed from screen, iOS Maps key, test triage |
| [`../SESSION-2026-12-04.md`](../SESSION-2026-12-04.md) | Android release, Play subscriptions, Windows → Mac handoff |
| [`SESSION-2026-09-15.md`](SESSION-2026-09-15.md) | Responsive/tablet support; goldens regenerated |
| [`../archive/SESSION-2026-09-09.md`](../archive/SESSION-2026-09-09.md) | Camera, onboarding Skip, chip artwork rebuild, avatar, logout confirm |
| [`../archive/SESSION-2026-09-03.md`](../archive/SESSION-2026-09-03.md) | Earlier build-out |

## Known issues

Carried in the latest session log; the ones most likely to bite:

1. **No version control.** There is no `.git` — nothing is recoverable. See
   `CLAUDE.md`.
2. **Release signs with the debug key** (`android/app/build.gradle.kts`).
3. **Chip artwork** is repaired screen grabs — 11 distinct chips across 26
   filenames, several misnamed. Needs real photography.
4. **Throwaway `TextEditingController`s** in `payment_screens.dart`,
   `item_form_screen.dart`, `edit_profile_screen.dart`.
