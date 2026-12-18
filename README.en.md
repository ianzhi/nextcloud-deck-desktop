# Deck Desktop

A desktop client for [Nextcloud Deck](https://github.com/nextcloud/deck) on macOS, written in Flutter.

It follows Deck's own model — Board → Stack → Card → Label — with no extra task-management
methodology bolted on. If you know the Deck web app, you already know this client.
It is simply faster, works offline, and does not need a browser tab.

> Status: personal-use maturity. Feature-complete on macOS; Windows / Linux are not ported yet.

## Features

- **Boards / Stacks / Cards / Labels** — full CRUD, archived filtering, open in web.
- **Drag & drop** — move cards across stacks or reorder inside a stack; drag a stack header to reorder columns.
- **Card detail with tabs** — details, attachments, comments, activity.
- **Login Flow v2** — authorize in the browser, the server issues the app password for you.
- **Multiple accounts** — several users or several servers, switch from the sidebar.
- **Local-first** — cached boards open instantly; writes are queued offline and replayed when online.
- **Desktop niceties** — persisted window bounds, follow-system/light/dark theme, tray icon, Keychain storage.

## Install

Download `Deck-Desktop-<version>-macos.dmg` from [Releases](../../releases), open it and drag
`Deck Desktop.app` onto the `Applications` shortcut.

The build is signed locally but not notarized, so the first launch needs a right-click → Open, or:

```bash
xattr -dr com.apple.quarantine "/Applications/Deck Desktop.app"
```

Requires macOS 11+, Nextcloud 16+ with Deck 1.x installed.

## Build from source

```bash
git clone https://github.com/ianzhi/nextcloud-deck-desktop.git
cd deck-desktop
flutter pub get
flutter build macos --release
```

## Development

```bash
flutter test                   # 58 tests
flutter analyze lib
node tools/mock-nextcloud.mjs  # local fake Nextcloud, no real server needed
```

## API gotchas worth knowing

The Deck REST API has several traps that cost real debugging time; all of them are documented in
[docs/deck-api-notes.md](docs/deck-api-notes.md). The highlights:

- `GET /boards/{id}` does **not** include stacks or cards — those live in `GET /boards/{id}/stacks`.
- Moving a card: the target stack must be in the **path** of
  `PUT /boards/{b}/stacks/{target}/cards/{card}/reorder`; a `stackId` in the body is silently ignored
  (the response is still `200`), and `order` is **0-based**.
- Updating a card requires `owner`, otherwise `400`; and it ignores `labels` —
  use `assignLabel` / `removeLabel`.
- Reordering stacks uses the **legacy** route without the `api/v1.0` prefix (`405` otherwise).

## Name and trademark

The repository is called `nextcloud-deck-desktop` so that people searching for a "Nextcloud Deck
client" can find it; the app itself is named **Deck Desktop** and does not use the Nextcloud name.

This is an unofficial, third-party client. It is not affiliated with or endorsed by Nextcloud GmbH.
"Nextcloud" and "Deck" are trademarks of Nextcloud GmbH and are used here only to describe
compatibility with that service.

## License

[GNU AGPL v3](LICENSE) (`AGPL-3.0-or-later`) — the same license as Nextcloud Deck itself.
Redistributing a modified build means keeping the license and publishing your changes.
