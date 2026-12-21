<div align="center">

# Auvia

**Your life. Organized intelligently.**

A private, local-first personal organizer for Android — notes, documents, screenshots,
tasks and reminders in one place, with an AI assistant that can find, summarize,
explain and understand everything you save.

![Flutter](https://img.shields.io/badge/Flutter-3.47-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3.13-0175C2?logo=dart&logoColor=white)
![Platform](https://img.shields.io/badge/Platform-Android-3DDC84?logo=android&logoColor=white)
![AI](https://img.shields.io/badge/AI-Enabled-7C5CFC)

</div>

---

## Overview

Auvia turns everyday information — screenshots, receipts, tickets, documents and
quick notes — into a searchable, organized library. Every item you import is read
by an AI vision pipeline that titles it, categorizes it and extracts the important
details, so you never have to scroll through your gallery looking for one bill again.

Everything you save is stored **locally on your device**. Signing in is optional,
and your notes and files are never uploaded to your account.

## Features

### AI Assistant
- Conversational assistant with full access to your library context
- Automatic multi-model fallback — if a provider is busy or unavailable, requests
  are retried across verified free models, then a keyless service, then on-device
- AI vision: scanned photos and documents are analyzed for title, category,
  transcribed text and key information
- Natural-language actions — *"remind me to pay the bill on Friday"* creates a real
  reminder; *"add task submit application"* creates a real task

### Library
- Organized categories: Screenshots, Documents, Notes, Receipts, Tickets
- Create your own categories; delete any category you don't use
- Add photos or documents directly inside any category
- Every item carries an AI summary, extracted key facts and full-text search

### Screenshot & Document Scanning
- Point the camera or pick from your gallery
- AI reads the image and files it with a title, category and key details
- Imported images are copied into secure app-owned storage so they persist

### File Converter
- Works on the device: files are never uploaded
- **Images** (JPG, PNG, WebP, HEIC, GIF, BMP, TIFF) to PDF, JPG, PNG, WebP or Word
- **PDF** to Word, JPG, PNG or text, plus splitting into pages
- **Word, PowerPoint, text, Markdown and HTML** to PDF and other document formats
- **Excel and CSV** to PDF or HTML, and to each other
- Combine photos, PDFs and documents into one PDF, in the order you choose
- Zip any files, then save them to the phone or share them

Documents keep their text, headings, lists, tables and pictures. Complex layouts
are simplified, and older `.doc`, `.xls` and `.ppt` files are not supported.

### Notes
- Fast, minimal note editor
- Long-press to enter multi-select mode and delete in bulk

### Tasks & Reminders
- Today / Upcoming / Completed sections with priorities and due times
- Mini week calendar with task indicators and per-day filtering
- Reminders with date, time and repeat options

### Global Search
- One search across screenshots, documents, notes, tasks, reminders and metadata

### Personalization
- Light (default) and Dark themes, applied to every screen and the launch screen
- 20 languages with full RTL support (Arabic, Urdu, Hebrew, and more)
- Custom profile name and avatar

### Account
- Sign in with Google, or with an email address and password
- Guided sign-up: email, then password, then a confirmation link
- Password reset, sign-out and account deletion in the app
- Optional: "Continue without an account" keeps every feature

### Security
- AI credentials stored in Android **Keystore-backed encrypted storage**
- **Backups disabled** — notes, documents and AI history never leave the device
  through Android backup or device transfer
- **HTTPS enforced** via Android Network Security Configuration; cleartext traffic
  and user-installed CA interception are rejected
- R8 code shrinking and Dart obfuscation in release builds

## How It Works

```
┌─────────────────────────────────────────────────┐
│                     Auvia                       │
│                                                 │
│  UI (Flutter)                                   │
│    ↓                                            │
│  AppState (ChangeNotifier, local-first)         │
│    ↓                    ↓                       │
│  SharedPreferences      App documents/media     │
│  (items, tasks,         (imported images)       │
│   reminders, chats)                             │
│    ↓                                            │
│  AiService                                      │
│    ├─ 1. Selected model      (free)             │
│    ├─ 2. Verified fallbacks  (free)             │
│    ├─ 3. Keyless service     (no API key)       │
│    └─ 4. On-device heuristics (offline)         │
│         ↓                                       │
│  Vision pipeline → JSON → Library item          │
└─────────────────────────────────────────────────┘
```

**Persistence.** All data is stored as JSON in the app's private shared
preferences, with a validation layer that caps and sanitizes every write.
Imported images are copied out of the OS cache into app-owned storage.

**AI chain.** Chat and document analysis go through the selected free model.
On failure, the service walks a verified fallback list, then a keyless endpoint,
and finally local heuristics — so the app stays usable with no network at all.

**Security model.** Accounts use Firebase Authentication, so the app never stores
a password. Notes and files are not linked to the account or uploaded. The Android manifest
disables all backups, network security config forbids plaintext traffic, and the
AI key lives in Keystore-backed encrypted storage, never in plaintext prefs.

## Tech Stack

| Layer | Technology |
|-------|-----------|
| Framework | Flutter (Dart 3) |
| State | `ChangeNotifier` + InheritedWidget |
| Persistence | `shared_preferences`, `flutter_secure_storage`, `path_provider` |
| AI | OpenRouter-compatible chat API, multimodal vision, keyless fallback |
| Media | `image_picker` (camera / gallery), app-owned file storage |
| Accounts | Firebase Authentication, `google_sign_in` |
| Localization | 20 locales via `flutter_localizations` |
| Android | R8, resource shrinking, Dart obfuscation, Network Security Config |

## Project Structure

```
lib/
├── main.dart                  # Entry point, global error handlers
├── app.dart                   # Root widget, routing, sign-in gate
├── core/
│   ├── theme.dart             # Light and Dark palettes + typography
│   ├── l10n.dart              # 20-language translation maps
│   ├── secrets.dart           # Credential constants (--dart-define overridable)
│   └── fmt.dart               # Date/time formatting helpers
├── data/
│   ├── app_state.dart         # Single source of truth + validation layer
│   ├── models.dart            # LifeItem, Task, Reminder, ChatMessage
│   └── scope.dart             # InheritedWidget state access
├── services/
│   ├── convert/               # File conversion: readers, writers, formats
│   ├── auth_service.dart      # Accounts: Google and email sign-in
│   ├── update_service.dart    # GitHub release check
│   └── ai_service.dart        # Provider abstraction, fallback chain, vision
├── features/
│   ├── account/               # Welcome, log in, sign up, account settings
│   ├── shell/                 # Bottom nav, drawer
│   ├── home/                  # Dashboard, recent activity
│   ├── ai/                    # AI chat
│   ├── library/               # Categories, item/document detail
│   ├── convert/               # File converter, results, preview
│   ├── notes/                 # Notes list + editor with multi-select
│   ├── tasks/                 # Tasks + mini calendar + creation
│   ├── reminders/             # Reminder list + creation
│   ├── screenshots/           # Scan + upload flows
│   ├── search/                # Global search
│   └── profile/               # Profile, themes, languages
└── widgets/                   # Reusable cards, bars, buttons, sheets
```

## Getting Started

### Prerequisites
- Flutter 3.22+ (Dart 3)
- Android SDK (min API 23) with licenses accepted

### Run

```bash
flutter pub get
flutter run
```

### Build a release APK

```bash
# Installable on any modern Android phone
flutter build apk --release --obfuscate --split-debug-info=build/symbols --split-per-abi
# Output: build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

### Configuration

Auvia works out of the box on the keyless AI tier. To use your own OpenRouter
key, create a **gitignored** local config file (see `config/auvia.local.json`
on your machine, excluded via `.gitignore` — never commit it):

```bash
# config/auvia.local.json
{ "AUVIA_AI_KEY": "sk-or-v1-your-key" }
```

then build an APK **for yourself only** with (the key can be extracted from any APK
built this way, so never publish one):

```bash
flutter build apk --release --dart-define-from-file=config/auvia.local.json
# or simply: build_local.cmd
```

| Define | Description |
|--------|-------------|
| `AUVIA_AI_KEY` | Optional AI gateway key (kept in Keystore-encrypted storage at runtime) |

You can also change the AI quality profile in-app under **Profile → AI Connection**
(Best quality / Fastest / Balanced / Lightweight — all free tiers).

### Sign-in

Without a Firebase config the app still builds, and sign-in stays hidden. To turn
it on:

1. Create a project at <https://console.firebase.google.com>.
2. Add an Android app with the package name `com.auvia.app`, plus the SHA-1 and
   SHA-256 fingerprints of the signing key.
3. Under **Authentication → Sign-in method**, enable **Google** and
   **Email/Password**.
4. Download `google-services.json` to `android/app/` (gitignored). Download it after
   step 3, because that step adds the Google client to the file.

An app published on Google Play is signed by Google, so also add the fingerprints
from **Play Console → App integrity**.

### Publish an update

**Profile → Check for updates** compares the installed version with the latest
GitHub release and offers its universal APK. The check runs only when tapped.

1. Raise both parts of `version` in `pubspec.yaml`, for example `1.2.0+5001`.
   The number after `+` must grow with every release.
2. Commit and push.
3. Run the script. It builds without any private AI key, then creates the
   `v1.2.0` release with the APKs attached:

```powershell
powershell -ExecutionPolicy Bypass -File tool/release.ps1 -Notes "What changed"
```

Releases are signed with the key described by `~/.auvia-signing/key.properties`
(`storeFile`, `storePassword`, `keyAlias`, `keyPassword`). Android only installs an
update signed with the same key as the installed app, so back that folder up.

For Google Play, run it with `-Play` to build an app bundle instead. It hides
the update check, because Play does not allow apps to update themselves.

## Privacy

If you sign in, Firebase Authentication (Google) stores your email address, name and
sign-in times. You can delete the account under **Profile → Delete account**.
Everything else stays with you. Notes, documents, AI conversations and images stay on the
device. AI requests contain only the content you choose to ask about. Checking for
updates asks GitHub for the latest release and sends no personal data. Android
backups and device transfers are fully disabled so private data can never be
restored elsewhere.

## Roadmap

- [ ] Scheduled system notifications for reminders
- [ ] Optional cloud sync with end-to-end encryption
- [ ] PDF import and full-text extraction
- [ ] iOS support
- [ ] Widgets

## License

All rights reserved. See repository settings for licensing updates.
