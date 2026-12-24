<div align="center">

<img src="docs/logo.png" width="120" alt="Auvia logo">

# Auvia

**Your documents, intelligently organized.**

An AI document organizer for Android. Scan, convert and understand your documents,
with notes, tasks and reminders alongside them.

![Flutter](https://img.shields.io/badge/Flutter-3.47-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3.13-0175C2?logo=dart&logoColor=white)
![Platform](https://img.shields.io/badge/Platform-Android-3DDC84?logo=android&logoColor=white)
![AI](https://img.shields.io/badge/AI-Enabled-7C5CFC)

</div>

---

## Overview

Auvia turns receipts, tickets, contracts and screenshots into a searchable, organized
library. The phone reads the text of every document you add, and the AI titles it,
files it and pulls out the important details.

Everything you save is stored **locally on your device**. An account is needed to use
the app. If you turn on backup, an end-to-end encrypted copy is kept online under that
account. The text the AI needs is sent to an online AI service.

## Features

### AI Assistant
- Answers questions from the text of your documents, in the language you ask in
- Summarizes, explains and extracts the facts of any document
- Works online, with a daily limit per user and nothing to download or turn on
- *"Remind me to pay the bill on Friday"* creates a reminder and *"add task submit
  application"* creates a task

### Library
- Organized categories: Screenshots, Documents, Notes, Receipts, Tickets
- All files in one place as previews or a list, with sorting and an Important filter
- Create your own categories; remove any category you don't use, and add it back later
- Add photos or documents directly inside any category
- Every document has a summary, key facts and full-text search

### Screenshot & Document Scanning
- Scan up to 20 pages into one PDF, with edges cropped automatically
- Add a PDF or pick a picture from your gallery
- The phone reads the text itself, including Hindi, Chinese, Japanese and Korean
- AI adds a title, category and key details. Without AI, they come from the text
- Due dates and totals are found in the text, and one tap sets a reminder for the day
  before
- Imported files are copied into app-owned storage so they persist

### Spending
- Adds up receipts and bills per month and currency, with a six-month chart
- Totals by category, and any amount can be corrected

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
- Reminders with date, time and repeat options: an alert 5 minutes before, a silent one at
  the time, and *Snooze 5 min* and *Done* right on the notification
- Tasks with a time alert 5 minutes before and clear themselves a minute after
- Home screen widget with today's tasks and buttons to scan or add a task

### Backup & Sync
- Off until you turn it on and choose a backup password
- Library, files, tasks, reminders and categories are encrypted on the phone first
- Restores on any phone after signing in and entering the backup password
- Up to 100 MB per account. Chats are not included

### Plans
- Monthly, yearly or lifetime, sold through Google Play. Monthly and yearly start with a
  7-day free trial for new subscribers
- The plans page comes right after signing in, and Auvia opens once a trial or plan has
  started. A known plan also works offline
- The server confirms every purchase with Google Play, so the app cannot unlock itself
- A plan stays with the Auvia account that bought it and returns after signing in on any
  phone. Another account on the same phone cannot use it
- Setup is described in [docs/google-play.md](docs/google-play.md)

### Global Search
- One search across screenshots, documents, notes, tasks, reminders and metadata

### Personalization
- Seven themes: Light (default), Dark, Aurora, Midnight, Neon purple, Emerald and
  Electric blue, applied to every screen at once
- 20 languages with full RTL support (Arabic, Urdu, Hebrew, and more)
- Custom profile name and avatar

### Account
- Sign in with Google, or with an email address and password
- Guided sign-up: email, then password, then a confirmation link
- Password reset, sign-out and account deletion in the app

### Security
- **Encrypted on the phone** — documents' text, notes, tasks, reminders, chats and the
  backup key are stored with AES-256-GCM under a key held by the Android Keystore.
  Photos and PDFs are in the app's private storage
- **Separate accounts** — each account on a phone opens only its own data
- **Protected server** — verified sign-in on every request, limits per address and user,
  strict checks of size and format, and security headers
- **Android backups disabled** — notes, documents and AI history never leave the device
  through Android backup or device transfer
- **Encrypted sync** — AES-256-GCM with a random key, locked by the backup password
  through PBKDF2-SHA256. The server cannot read the contents, and a lost password
  cannot be reset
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
│  Encrypted storage      App documents/media     │
│  (items, tasks,         (imported images)       │
│   reminders, chats)                             │
│    ↓                                            │
│  Text recognition (on the phone)                │
│    ↓                                            │
│  Assistant: picks the matching passages         │
│    ↓                                            │
│  Auvia server → Dahl (online AI)                │
└─────────────────────────────────────────────────┘
```

**Persistence.** All data is stored as JSON in the app's private shared
preferences, with a validation layer that caps and sanitizes every write.
Imported images are copied out of the OS cache into app-owned storage.

**AI.** The assistant ranks documents and passages by the words in the question and
sends only the best matches, within the model's limit. Requests go
through a small Cloudflare Worker in `server/`, which holds the Dahl key, checks the
Firebase sign-in, limits each user per day and tries the next model when one fails.
It does not store or log messages. Without AI, scans are still read and filed from their own text.

**Security model.** Accounts use Firebase Authentication, so the app never stores
a password. The Android manifest disables Android's own backups, network security config forbids plaintext traffic, and
the app contains no AI key.

## Tech Stack

| Layer | Technology |
|-------|-----------|
| Framework | Flutter (Dart 3) |
| State | `ChangeNotifier` + InheritedWidget |
| Persistence | `shared_preferences`, `path_provider` |
| AI | Dahl through a Cloudflare Worker, ML Kit text recognition |
| Media | `image_picker`, ML Kit document scanner, `pdfrx`, app-owned file storage |
| Backup | `cryptography`, Cloudflare Durable Objects |
| Accounts | Firebase Authentication, `google_sign_in` |
| Plans | Google Play Billing through `in_app_purchase` |
| Localization | 20 locales via `flutter_localizations` |
| Android | R8, resource shrinking, Dart obfuscation, Network Security Config |

## Project Structure

```
lib/
├── main.dart                  # Entry point, global error handlers
├── app.dart                   # Root widget, routing, sign-in gate
├── core/
│   ├── theme.dart             # Theme palettes + typography
│   ├── l10n.dart              # 20-language translation maps
│   └── fmt.dart               # Date/time formatting helpers
├── data/
│   ├── app_state.dart         # Single source of truth + validation layer
│   ├── models.dart            # LifeItem, Task, Reminder, ChatMessage
│   └── scope.dart             # InheritedWidget state access
├── services/
│   ├── convert/               # File conversion: readers, writers, formats
│   ├── ai/                    # Assistant, online AI, text reading
│   ├── sync/                  # Encrypted backup and sync
│   ├── plans/                 # Plans and Google Play purchases
│   ├── auth_service.dart      # Accounts: Google and email sign-in
│   ├── document_facts.dart    # Due dates, totals and currencies in text
│   ├── document_import.dart   # Photos, scanned pages and PDFs
│   ├── phone_link.dart        # Notifications, widget and scanner on Android
│   └── update_service.dart    # GitHub release check
├── features/
│   ├── account/               # Welcome, log in, sign up, account settings
│   ├── shell/                 # Bottom nav
│   ├── home/                  # Dashboard, menu, recent activity
│   ├── ai/                    # AI chat
│   ├── library/               # Categories, item/document detail
│   ├── convert/               # File converter, results, preview
│   ├── notes/                 # Notes list + editor with multi-select
│   ├── tasks/                 # Tasks + mini calendar + creation
│   ├── reminders/             # Reminder list + creation
│   ├── screenshots/           # Scan + upload flow
│   ├── spending/              # Monthly totals
│   ├── plans/                 # Auvia Pro page
│   ├── search/                # Global search
│   └── profile/               # Profile, themes, languages, backup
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

### Server

The key for [Dahl](https://inference.dahl.global) is a secret of the Worker and is never
in the app or in this repository. New Dahl keys start with 0 tokens, so assign some to
the key on the account page.

```bash
cd server
npm test
npx wrangler deploy
npx wrangler secret put DAHL_KEY
```

In `server/wrangler.jsonc`, `DAILY_LIMIT` sets the questions per user per day and
`VAULT_LIMIT` the bytes of encrypted backup per user. `ratelimits` sets the requests per
minute for each address and user. `PLANS` switches paid plans on.

### Publish an update

**Profile → Check for updates** compares the installed version with the latest
GitHub release and offers its universal APK. The check runs only when tapped.

1. Raise both parts of `version` in `pubspec.yaml`, for example `1.2.0+5001`.
   The number after `+` must grow with every release.
2. Commit and push.
3. Run the script. It builds the APKs, then creates the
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

The full [privacy policy](https://shubhamf4x.github.io/Auvia/privacy.html) and the
[account deletion page](https://shubhamf4x.github.io/Auvia/delete-account.html) are in `docs/`.

Firebase Authentication (Google) stores your email address, name and
sign-in times. You can delete the account under **Profile → Delete account**.
Your documents, notes, conversations and images are stored on the device, and text in
photos is read there too. If you turn on backup, encrypted copies of your library,
files, tasks and reminders are stored on Cloudflare. The server sees only record ids,
sizes and times, not the contents. You can delete the copy under **Profile → Backup &
sync**, and deleting the account deletes it too.

Google Play handles payments and free trials, and Auvia never sees card details. The
server keeps the plan, the purchase token and its end date. Deleting the account removes
the plan from it and releases the purchase; its token stays on record. A subscription
must be canceled in Google Play.

When you ask the AI something, or scan or add a document, your questions, recent chat,
tasks, reminders and the text of scans and related documents go through Auvia's server to
Dahl. The same information is in the app in the AI chat under the info button. The server
checks your sign-in and keeps only a daily count of your questions. To stop abuse,
Cloudflare briefly counts requests per user and network address. Dahl runs AI models
on computers operated by independent companies, which may be able to see the text, and
its own [privacy policy](https://inference.dahl.global/privacy/) applies. Images are not
sent. ML Kit may send Google usage statistics, but never your images or text. Checking for
updates asks GitHub for the latest release and sends no personal data. Android's
own backups and device transfers are disabled.

## Roadmap

- [ ] iOS support

## License

All rights reserved. See repository settings for licensing updates.
