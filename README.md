# NimbusFox

NimbusFox is a personal browser fork based on **Mozilla Firefox Release 162.0.1**, focused on convenient tab/group management, a clean NimbusFox UI and end-to-end encrypted multi-cloud **Personal Sync**.

## Features

- **Personal tab groups**: horizontal group rail, tab folders and stacks, drag-and-drop reordering, pinned-tab rail and group pins.
- **Tab tools**: tab suspension with placeholder pages, emergency memory guard (auto 10% RAM or custom threshold, commit-space safety, off by default), lazy cloud tab restore, split view, container-bound groups, private tabs, vertical tab mode.
- **UI and productivity**: NimbusFox settings pane, custom context menus, mouse gestures, visual pinch-like Alt+wheel zoom, local QR scanner, custom browser icon picker.
- **Local unpacked extensions**: load WebExtensions from folders on your computer without signing, with optional per-group scoping — see [EXTENSIONS.md](EXTENSIONS.md).
- **Personal Sync (optional, end-to-end encrypted)**:
  - one master key/vault (AES-256-GCM, PBKDF2-SHA-256) and optional recovery code;
  - syncs bookmarks, history, passwords, addresses, payment cards, settings, extensions/themes, tab groups, tabs and containers;
  - **multi-cloud mirrors**: connect **Yandex.Disk** and **Dropbox** at the same time; if one drive is unavailable, sync continues through the others and catches the lagging drive up later;
  - Yandex.Disk app folder `app:/personal-browser/sync/v1/`, Dropbox App Folder `Apps/NimbusFox`;
  - LWW merge with tombstones, full-cloud reset and full local/cloud reset.
- **Privacy**: no telemetry, analytics, Mozilla Sync/Firefox Accounts or developer-run servers. See [PRIVACY.md](PRIVACY.md).
- **Russian localization** files are included in `locales/ru/`.

## Repository layout

| Path | Contents |
|---|---|
| `patches/release-162/` | 161 cumulative patches against Firefox `FIREFOX_162_0_1_RELEASE` and `series` (apply in order) |
| `scripts/` | patch/build/langpack/add-on/browser helper scripts (PowerShell, relative paths) |
| `configs/mozconfig` | artifact build configuration (official branding, `obj-artifact-build`) |
| `locales/ru/` | Russian langpack override files |
| `vendor/addons/` | bundled third-party add-ons (uBlock Origin, Voice Over Translation, Russian spellcheck dictionary) and their license texts |
| `EXTENSIONS.md` | developer guide for local unpacked extensions and group scoping |
| `PRIVACY.md`, `LICENSE` | privacy policy and MPL 2.0 license |

Third-party add-ons in `vendor/addons/` are distributed under their own licenses — see `vendor/addons/LICENSE-*.txt`.

## Building on Windows

Prerequisites: Windows, Git, Python 3, [MozillaBuild](https://wiki.mozilla.org/MozillaBuild) (default `C:\mozilla-build`) and an artifact-build-capable Firefox source checkout.

1. Clone Firefox and check out the release base:

   ```powershell
   git clone https://github.com/mozilla-firefox/firefox.git D:\mozilla-source\firefox
   cd D:\mozilla-source\firefox
   git checkout FIREFOX_162_0_1_RELEASE
   ```

2. Copy `configs/mozconfig` to the Firefox source root as `mozconfig`.

3. Apply the NimbusFox patches (clean worktree required):

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\apply-patches.ps1 -Stage release-162 -SourceRepo D:\mozilla-source\firefox
   ```

   If the repository is not located in the default `<parent>\mozilla-source\firefox` layout, pass `-SourceRepo` explicitly (and `-PatchesRoot` if needed).

4. Build Firefox with artifact mode:

   ```powershell
   $env:MOZILLABUILD = 'C:\mozilla-build'
   $env:MSYSTEM = 'MSYS'
   $env:MSYS2_PATH_TYPE = 'inherit'
   & 'C:\mozilla-build\msys2\usr\bin\bash.exe' -lc "cd '/d/mozilla-source/firefox' && ./mach build faster"
   ```

5. Build and install the Russian language pack (writes into `obj-artifact-build/dist/bin/distribution/extensions`):

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\build-langpack.ps1 -Locale ru -SourceRepo D:\mozilla-source\firefox
   ```

6. Install bundled distribution add-ons:

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\install-distro-addons.ps1 -SourceRepo D:\mozilla-source\firefox
   ```

7. Start NimbusFox with a profile (creates/starts a dedicated profile or pass `-Profile`):

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\start-browser.ps1 -SourceRepo D:\mozilla-source\firefox -Profile D:\mozilla-source\profiles\release-main
   ```

## Personal Sync providers

- **Yandex.Disk** — OAuth PKCE, public client ID, app folder `app:/personal-browser/sync/v1/`.
- **Dropbox** — OAuth PKCE (`App folder` access, folder `Apps/NimbusFox`); the public App key is built in, no App secret is required.

All synced content is encrypted on the device before upload; cloud providers only see ciphertext and file metadata.

## Local extensions

NimbusFox can load unpacked WebExtensions from folders on your computer without signing them, and optionally scope them to selected tab groups. See [EXTENSIONS.md](EXTENSIONS.md) for the developer guide, minimal `manifest.json` and group-scoping details.

## License

NimbusFox modifications and scripts are licensed under the **Mozilla Public License 2.0** (`LICENSE`). NimbusFox is based on Mozilla Firefox; Firefox and the Firefox logo are trademarks of the Mozilla Foundation. This project is an independent fork and is not affiliated with or endorsed by Mozilla.
