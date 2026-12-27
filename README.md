# Deck Desktop

**English** · [简体中文](README.zh.md)

An unofficial desktop client for [Nextcloud Deck](https://github.com/nextcloud/deck), built with
Flutter. macOS, Windows, Linux and Android today; iOS is the target.

It follows Deck's own data model — Board → Stack → Card → Label — with no extra task-management
methodology layered on top and no invented concepts like "Today / Inbox / This week". If you know
the Deck web app, you already know this client. It is just faster, works offline, and does not need
a browser tab.

> Status: personal-use maturity. Feature-complete on macOS, runnable on Windows, Linux and Android.
> iOS is not ported yet.
> If you just want a Deck client that works, this one does. If you want to change it, issues and
> PRs are welcome.

## Features

| Area | What you get |
| --- | --- |
| Boards | List, switch, create, rename, delete, archive, open in browser |
| Stacks | Horizontal layout, drag headers to reorder, create, rename, archive, delete, horizontal scrolling (plain mouse wheel works too) |
| Cards | Create (type and press Enter), drag across stacks or reorder within one, edit title / description / due date / color / labels / stack, archive, delete, open in browser |
| Card detail | Four tabs: details, attachments, comments, activity |
| Labels | Colored chips on cards, multi-select in the detail sheet (`assignLabel` / `removeLabel`) |
| Auth | Nextcloud **Login Flow v2**: click once in the browser and the server issues the app password for you; manual app password as a fallback |
| Accounts | Multiple accounts — several users on one instance or several servers — switch from the sidebar; each remembers its last board |
| Local-first | Works offline: cache and write queue live in one SQLite file, so a crash never splits them; boards render from cache first, network second |
| Desktop niceties | Persisted window bounds, follow-system / light / dark theme, Chinese & English UI, tray icon, app password stored with the config (log in once and stay logged in) |
| Mobile | Phone / tablet build: the board list becomes a drawer, stacks scroll horizontally, card detail uses the same four tabs |

## Install

Grab the latest `Deck-Desktop-<version>-macos.dmg` from [Releases](../../releases), open it and drag
`Deck Desktop.app` onto the `Applications` shortcut.

The build is signed locally but not notarized, so the first launch needs a right-click → Open, or:

```bash
xattr -dr com.apple.quarantine "/Applications/Deck Desktop.app"
```

Requires macOS 11+, Nextcloud 16+ with Deck 1.x installed.

### Android

Grab `Deck-Desktop-<version>-android.apk` from the same release page and open it on the phone
(allowing installs from your browser / file manager when asked). Requires Android 5.0+ (API 21).

### Windows

Download `Deck-Desktop-<version>-windows-x64.zip`, unpack it and run `flutter_nc_deck.exe`
(SmartScreen may ask once: "More info" → "Run anyway"). Requires Windows 10 or newer.
Local due-date reminders are not available on Windows yet — the notification plugin has no
Windows implementation at the version we can use; server notifications and the Due view work.

### Linux

Download `Deck-Desktop-<version>-linux-amd64.deb` and install it:

```bash
sudo apt install ./Deck-Desktop-<version>-linux-amd64.deb
```

Needs GTK3, libsqlite3 and an AppIndicator library (`libayatana-appindicator3-1`); the tray icon
uses it. Runs on GNOME, KDE, XFCE — anywhere GTK3 runs. Updates come through the package manager
(`apt`), not the in-app updater, which stays macOS-only.

Release APKs from this repository are signed with the maintainer's own key: they can be installed
over earlier releases of the same key, but not over debug-signed builds (uninstall those first).
F-Droid builds and signs the APK itself from source, so its signature differs from the release APK.

## Privacy and update checks

The app talks only to the Nextcloud server you sign in to. It contains no analytics, advertising,
crash-reporting, or tracking SDKs; your boards, credentials and app password stay on your device and
your own server.

**How update checks actually work:** currently only the macOS build contacts GitHub Releases
(`api.github.com` and the download URLs) after launch to look for a newer version. It only queries
and shows a hint in Settings/About — it never interrupts with a popup and never downloads or installs
an update without your confirmation. The request carries no server address, account, or board data.
The Windows, Linux and Android builds do not perform in-app update checks (Windows/Linux update
through the package manager; on Android, update via GitHub Releases or F-Droid). Links to the
repository, issue tracker, or release page are handed to your system browser only when you click
them.

## Download channels and package safety

Official installers are published directly by this project on the
[GitHub Releases page](../../releases). Download sites, mirrors, or shared files elsewhere are not
official channels; packages there may have been repackaged or tampered with, so do not install them
unless you explicitly trust the source. Verify signatures where possible: release APKs are signed
with the maintainer's key, and the macOS app is locally signed (not notarized). The F-Droid build is
built and signed independently by F-Droid from source and has a different signature — it is a
separate distribution channel.

## Signing in

1. The first launch opens the login screen; enter your server address (e.g. `https://cloud.example.com`).
2. Click "Log in with browser", sign in to Nextcloud and click "Grant access".
3. Back in the app the login completes automatically; the server generates and stores the app password.

You can also paste an app password manually: Nextcloud → Settings → Security → Create new app password.

## Build from source

```bash
git clone https://github.com/ianzhi/nextcloud-deck-desktop.git
cd nextcloud-deck-desktop
flutter pub get
flutter build macos --release
open "build/macos/Build/Products/Release/Deck Desktop.app"

flutter build apk --release        # Android, needs the Android SDK + JDK 17

flutter build windows --release    # Windows, needs Visual Studio 2022 with the desktop C++ workload
pwsh tools/prepare-windows-bundle.ps1 -Version 0.4.0   # adds sqlite3.dll and zips the bundle

flutter build linux --release      # Linux (GTK3 + ninja-build)
bash tools/make-deb.sh build/linux/x64/release/bundle 0.4.0 build   # builds the .deb
```

Requires Flutter 3.22+ and the Xcode command line tools (Android: Android SDK 34/35 + JDK 17;
Windows: Visual Studio 2022 with "Desktop development with C++"; Linux: `clang cmake ninja-build
pkg-config libgtk-3-dev liblzma-dev libayatana-appindicator3-dev`).

### Android release signing

Release builds pick the signing config up from `android/key.properties` (git-ignored, copy
`android/key.properties.example`) or from environment variables, which is what CI uses:

| Variable | Meaning |
| --- | --- |
| `DECK_KEYSTORE_FILE` | absolute path to the `.jks` |
| `DECK_KEYSTORE_PASSWORD` | store password |
| `DECK_KEY_ALIAS` | key alias |
| `DECK_KEY_PASSWORD` | key password |

Without either source Gradle falls back to the debug key and prints a warning — that APK runs fine
but must not be published. The GitHub release workflow expects `DECK_KEYSTORE_BASE64`
(`base64 -i deck-release.jks`) plus the three password/alias secrets.

### Releasing

Tags are annotated and their message must spell out everything that changed since the
previous tag — not just the version number:

```bash
tools/release-notes.sh v0.2.1        # grouped commit list since the last tag
git tag -a v0.2.3 -F /tmp/tagmsg.txt # version, then 新功能 / 修复 / 工程 sections
```

The changelog is written for users (what they can now do, what got fixed), not a copy of
the commit subjects.

## Development

```bash
flutter test                   # unit / widget tests
flutter analyze lib            # static analysis
node tools/mock-nextcloud.mjs  # local fake Nextcloud, no real server needed
```

`tools/mock-nextcloud.mjs` implements every endpoint the client uses. Point the settings screen at
`http://127.0.0.1:8899` and you can walk the whole chain — browser login → app password → boards /
stacks / cards — without a server.

## API gotchas worth knowing

These were all found the hard way against a real instance (Deck answers many wrong routes with
`405`, so you can only narrow things down by elimination):

- `GET /boards/{id}` does **not** include stacks or cards — those live in `GET /boards/{id}/stacks`.
  You have to merge both responses.
- Moving a card goes through `PUT /boards/{b}/stacks/{target}/cards/{card}/reorder`, and the target
  stack must be in the **path**: the route declares `{stackId}`, so the framework overwrites any
  same-named body field. A `stackId` in the body is silently ignored — and the call still returns
  `200`, which is the easiest way to misread this as a race condition.
- `order` is **0-based**, not 1-based.
- Updating a card requires `owner` (missing it is a hard `400`), and it **ignores `labels`** —
  labels only change through `assignLabel` / `removeLabel`.
- Reordering stacks uses the **legacy route without the `api/v1.0` prefix**
  (`PUT /index.php/apps/deck/stacks/{id}/reorder`); with the prefix you get `405`.
- Comments live in the OCS namespace and activity comes from the activity app; mismatched routes
  return `405` rather than `404`.

## Project layout

```
lib/
  main.dart                     startup: kernel boot → window → tray → theme → first screen
  src/
    di/deck_kernel.dart         service providers: config / local store / client / migrations
    core/
      app_identity.dart         product name, version, User-Agent
      login_flow.dart           Login Flow v2 (browser authorization → app password)
      config.dart               multi-account persistence, legacy migration, theme & language prefs
      deck_client.dart          Deck REST v1.0 client (boards / stacks / cards / comments / attachments)
      local_store.dart          SQLite cache + offline write queue (PendingOp)
      models.dart               Board / Stack / Card / Label / Comment / Attachment
      secret_store.dart         Keychain access (only used to migrate old entries out)
    providers/                  Riverpod providers by domain (core / board / cards / my_day /
                                notifications / sync / account / actions / ui): declarations only
    state/                      controllers and services: DeckActions, SyncController, CardFilters …
                                (core services come from providers; owns state only)
    i18n/                       string tables (DeckStrings + en/zh implementations + context.s)
    ui/                         board view, card detail, settings, sidebar, theme
    window/shell.dart           window and tray lifecycle
tools/                          mock server, dmg packaging, icon generation
tools/mock-nextcloud.mjs        local fake Nextcloud (two fake accounts, no server needed)
```

## Known limitations

- Only macOS and Android are wired up; Windows / Linux / iOS still need their platform folders
  plus the platform-specific code.
- Android uses the system SQLite through `sqflite` (no bundled native library) and allows cleartext HTTP (self-hosted servers often run
  on `http://` inside a LAN). Both match the desktop build's behaviour.
- Attachments can be viewed and deleted but **uploading has to happen in the web app**: Deck
  attachments must reference a file in the Nextcloud file storage, which needs a file picker.
- Member assignment and dependent cards are not implemented.
- No code signing / notarization, so the first macOS launch needs a manual allow (see Install).

## Roadmap

- [ ] Windows / Linux support (same interactions across the three desktop platforms)
- [x] Android (board list collapses into a drawer on narrow screens, stacks scroll horizontally)
- [ ] iOS
- [ ] Card member assignment, dependent cards
- [ ] Attachment upload (pick a file from the cloud storage)
- [ ] Global search and a due-date view (Deck exposes `/dashboard/due`)
- [ ] More languages

## License

[GNU AGPL v3](LICENSE) (`AGPL-3.0-or-later`) — the same license as Nextcloud Deck itself. The client
has to follow Deck's data model, so it follows the license too; that makes it easiest to give
changes back.

If you redistribute a modified build, keep the license and copyright notices and publish your
changes under the same terms.

## Name and trademark

The repository is called `nextcloud-deck-desktop` so that people searching for a "Nextcloud Deck
client" can find it; the app itself is named **Deck Desktop** and does not use the Nextcloud name.

This is an unofficial, third-party client. It is not affiliated with or endorsed by Nextcloud GmbH.
"Nextcloud" and "Deck" are trademarks of Nextcloud GmbH and are used here only to describe
compatibility with that service.

## Acknowledgements

- [Nextcloud Deck](https://github.com/nextcloud/deck) — the data model and API this client follows
- [Nextcloud Login Flow v2](https://docs.nextcloud.com/server/latest/developer_manual/client_apis/LoginFlow/index.html)
- The Flutter packages doing the heavy lifting: `dio`, `riverpod`, `window_manager`, `tray_manager`
  (plus `flutter_secure_storage`, kept only to migrate old Keychain entries)
