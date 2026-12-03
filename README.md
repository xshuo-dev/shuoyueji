# 烁悦纪 · Shuoyueji

[Chinese (Simplified)](README.zh-CN.md)

Shuoyueji (烁悦纪) is a private-first mobile app for two people in a relationship.
The current product direction is a lightweight shared life space: one place for
the couple to check home status, manage a calendar, keep plans and casual
notes, and maintain shared "we" settings.


## Screenshots

The following Android emulator captures show the four main app areas in light and dark themes. Image files are maintained in `docs/ui-2.3/screenshots/`.

| Home · Light | Calendar · Light |
| --- | --- |
| <img src="docs/ui-2.3/screenshots/home-light.png" width="320" alt="Shuoyueji home screen in light theme" /> | <img src="docs/ui-2.3/screenshots/calendar-light.png" width="320" alt="Shuoyueji calendar in light theme" /> |

| Plans & Notes · Light | We · Light |
| --- | --- |
| <img src="docs/ui-2.3/screenshots/plans-light.png" width="320" alt="Shuoyueji plans and notes in light theme" /> | <img src="docs/ui-2.3/screenshots/us-light.png" width="320" alt="Shuoyueji We screen in light theme" /> |

| Home · Dark | Calendar · Dark |
| --- | --- |
| <img src="docs/ui-2.3/screenshots/home-dark.png" width="320" alt="Shuoyueji home screen in dark theme" /> | <img src="docs/ui-2.3/screenshots/calendar-dark.png" width="320" alt="Shuoyueji calendar in dark theme" /> |

| Plans & Notes · Dark | We · Dark |
| --- | --- |
| <img src="docs/ui-2.3/screenshots/plans-dark.png" width="320" alt="Shuoyueji plans and notes in dark theme" /> | <img src="docs/ui-2.3/screenshots/us-dark.png" width="320" alt="Shuoyueji We screen in dark theme" /> |

More device captures, including narrow-screen, text-scaling, and motion settings, are available in the [UI 2.3 screenshots directory](docs/ui-2.3/screenshots/).

## Product Focus

- Build a real mobile app, not a web wrapper.
- Keep the MVP centered on four core surfaces: `Home`, `Calendar`,
  `Plans & Notes`, and `We`.
- Make the product feel like a calm shared life space instead of a heavy task
  tool or a pressure-driven diary.
- Default to Simplified Chinese for the real target users. The first
  multi-language infrastructure pass supports Simplified Chinese, Traditional
  Chinese, English, Japanese, and Korean.
- Support system, light, and dark themes as first-class product behavior.
- Validate retention before adding extra modules.
- Treat privacy, ownership, and deletion rules as product requirements.
- Defer lower-signal ideas until the shared foundation proves useful.

## Planned Tech Stack

- App: Flutter
- Backend: Supabase
- Database: PostgreSQL through Supabase
- Authentication: Supabase Auth
- Storage: Supabase Storage
- Target platform: Android first, iOS later

## Current Status

The repository currently contains an Android-first Flutter app with:

- Material 3 app shell
- Implemented primary navigation: `Home`, `Calendar`, `Plans & Notes`, and
  `We`
- Email OTP login with separated login and registration flows; Phone OTP login
  and registration entries keep the Supabase Auth call chain reserved, but real
  SMS delivery is not configured in development
- Post-registration profile setup for display name, gender, and optional
  birthday
- Shared Alpha on Supabase: calendar events, plans, notes, and invitations are
  wired to couple-space sync
- `AppController` as the single owner of profile state, auth state, and the
  current `spaceId`
- A unified visual system rolled out across the main app pages
- Widget tests for navigation, calendar behavior, couple-space guarding, and
  auth/session state

Run locally:

```powershell
flutter pub get
flutter test
flutter run
```

## Current MVP Definition

The current MVP centers on the logged-in shared life-space loop:

- Home shows real names, the couple overview, the latest activity preview, the
  next important date, and quick entry points.
- Calendar shows dated content such as anniversaries, date plans, and reminders.
- Plans & Notes shows undated plans and casual shared notes, backed by the
  shared couple space.
- We contains profile entry points, partner/invite entry points, shared-space
  information, and a secondary settings page.
- Solo mode can use the core content flow before pairing, then move into paired
  mode through invite codes.

Authentication, invitations, shared sync, Row Level Security, the profile loop,
solo-mode capability boundaries, first-pass multi-language infrastructure, and
the couple-space exit MVP are now part of the foundation. Phone OTP can
currently verify UI, state flow, mainland China phone validation, `+86`
normalization, and the Supabase Auth API boundary only; real SMS delivery needs
a Supabase SMS Provider or Send SMS Hook before private Beta. Before moving into
sensitive data or private beta work, use two real accounts to manually verify
invite pairing, space exit, and language preference recovery.

## Shared Foundation Rules

Shared data work must respect:

- Who creates a couple space and how the second person is invited.
- How more complex unlinking rules work, including rejection, cancellation,
  forced exit, timeout handling, and notifications.
- What happens to shared data after unlinking or deletion requests.
- How export, retention, and permanent deletion are handled.
- How notifications and previews avoid leaking private content.

Those decisions now live in [docs/architecture/ARCHITECTURE.md](docs/architecture/ARCHITECTURE.md) and
[docs/architecture/DATABASE.md](docs/architecture/DATABASE.md).

## Backlog Modules

These are explicitly outside the focused MVP until the core loop proves useful:

- Gift ideas / wishlist
- Shared photo memories
- Reminder notifications
- Travel plans
- Home menu
- Conflict cooldown
- Personal preference notes

## Project Structure

```text
lib/
  app/          app shell, routing, theme, localization, Supabase config
  data/         repositories, models, local outbox and sync
  features/     home, calendar, plans & notes, we, auth, onboarding
  shared/       shared widgets, scene art, design tokens
supabase/
  migrations/   PostgreSQL schema, RLS policies and RPC functions
  functions/    Edge Functions (account deletion, recovery email OTP)
test/           widget, unit and golden tests
tool/           local build and device-acceptance scripts
docs/           architecture, guides, UI acceptance evidence
assets/         fonts and icon artwork
```

## Local Setup

Prerequisites: Flutter SDK (Dart `^3.12.0`) and, for a real backend, a Supabase
project.

```powershell
flutter pub get
flutter test
```

Debug builds fall back to the local Supabase stack (`http://10.0.2.2:54321`), so
`flutter run` works on an emulator without extra flags.

Release builds refuse to start without an explicit backend. Both values must be
supplied at compile time:

```powershell
flutter build apk --release `
  --dart-define=SUPABASE_URL=https://<project-ref>.supabase.co `
  --dart-define=SUPABASE_ANON_KEY=<publishable-or-anon-key>
```

`lib/app/supabase_config.dart` enforces this through `assertReleaseReady()`.
Only the client-side publishable/anon key belongs in a build; the
`service_role` key must never be shipped or committed.

The database schema lives in `supabase/migrations/` and is applied with the
Supabase CLI (`supabase db push` for a linked project, or
`supabase start` / `supabase db reset` for the local Docker stack).

## Known Limitations

- Android is the only target with real device acceptance. iOS has not been
  packaged or signed.
- Phone OTP covers the UI, state flow, mainland-China phone validation, `+86`
  normalization and the Supabase Auth call boundary only. Real SMS delivery
  needs a Supabase SMS Provider or a Send SMS Hook before private beta.
- Supabase Storage is wired but the app is still an early alpha; multi-device
  behavior has been verified on emulators, not on a broad device matrix.
- The project is an early-stage MVP. No compatibility or data-migration
  guarantee is offered between pre-1.0 versions.

## Contributing

This is currently a single-maintainer project, so there is no formal external
contribution process. Issues and pull requests are reviewed on a best-effort
basis. Before proposing a change, read
[docs/guides/WORKFLOW.md](docs/guides/WORKFLOW.md) and keep the shared
foundation rules in `docs/architecture/` intact.

## Working Docs

- [docs/architecture/ROADMAP.md](docs/architecture/ROADMAP.md): phase plan and delivery checkpoints
- [docs/architecture/ARCHITECTURE.md](docs/architecture/ARCHITECTURE.md): product structure and rules
- [docs/architecture/DATABASE.md](docs/architecture/DATABASE.md): shared schema and access boundaries
- [docs/guides/WORKFLOW.md](docs/guides/WORKFLOW.md): development workflow for this repo

## License

This project is licensed under the MIT License.
