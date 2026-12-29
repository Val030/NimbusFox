# Local extensions developer guide

NimbusFox can load **unpacked WebExtensions** directly from folders on your computer. This is meant for developing, testing and using your own extensions without signing or publishing them.

The same quick guide is built into the browser: **Settings → NimbusFox → Local extensions → How to make an extension for NimbusFox**.

## Requirements

- A folder with a `manifest.json` file and your extension files: scripts, styles, icons, popup, and so on.
- The manifest must define `manifest_version`, `name`, `version` and a unique extension ID in `browser_specific_settings.gecko.id` (the legacy `applications.gecko.id` is also accepted).
- Standard Firefox WebExtension APIs supported by Firefox 162 (Manifest V2 and Manifest V3 manifests are accepted).

## Minimal manifest.json

```json
{
  "manifest_version": 3,
  "name": "My NimbusFox Extension",
  "version": "1.0.0",
  "browser_specific_settings": {
    "gecko": {
      "id": "my-extension@example.com"
    }
  },
  "action": {
    "default_title": "My extension"
  }
}
```

Example folder layout:

```text
my-extension/
├── manifest.json
├── background.js      # optional
├── content.js         # optional
├── popup.html         # optional
└── icons/
    └── icon.svg
```

To add a background script, extend the manifest with:

```json
{
  "background": {
    "scripts": ["background.js"]
  }
}
```

## Loading in NimbusFox

1. Open **Settings → NimbusFox → Local extensions**.
2. Press **Add folder…** and choose the folder that contains `manifest.json`.
3. The extension appears in the list with its name, version, ID and path.

Folders are loaded on every browser start as temporary add-ons, so **no signing is required**. The list of folders is stored locally in the profile (`personal-local-extensions.json`) and is not synced between computers.

## Updating and removing

- **Update:** replace the files in the folder and press **Reload** in the extension card (or restart the browser). The manifest and files are re-read, and `storage.local` is preserved.
- **Missing folder or manifest:** if a folder or `manifest.json` disappears, the card shows an error and offers **Choose folder…** so you can point to the new location of the same extension (same `gecko.id`). Settings are preserved.
- **Remove:** press **Remove**. The extension is unloaded and its `storage.local` data is cleared. Adding the folder again starts with clean storage.
- Changing the `gecko.id` inside `manifest.json` of an already-added folder is rejected — remove the entry and add the folder again.

## Storage and background

- `storage.local` is kept across **Reload** and browser restarts, and is cleared when the extension is removed.
- Background pages of local extensions are **persistent**: they are not unloaded by the idle timeout, including Manifest V3 event pages. Timers, in-memory state and background workers keep running. Still keep important state in `storage.local` so it survives reloads.
- NimbusFox has no Firefox Accounts sync, so do not rely on `storage.sync`; use `storage.local` or your own backend instead.

## Restricting an extension to tab groups

Each extension card has an **Only in selected groups** checkbox (available for local extensions only).

When enabled, you can select one or more NimbusFox tab groups. In all other groups:

- content scripts and injected CSS are not applied (manifest content scripts, `scripting` injections and main-world injections);
- `webRequest` events for those tabs are ignored;
- the `tabs` API does not see or modify tabs in other groups (`query`, events, `sendMessage`, `connect`, `executeScript`, `insertCSS`);
- extension context menus are hidden;
- tabs moved out of an allowed group are reloaded so scripts are removed, and tabs are reloaded when you change the scope.

The following still work everywhere: background code, `storage.local`, timers, sound and notifications, the toolbar button, badge, popup, settings and sidebar.

> **This is a convenience scope, not a security sandbox.** Background code and browser-wide APIs (for example `cookies`, `history` and global declarativeNetRequest rules) remain unrestricted. Use it to keep an extension's page integration inside selected groups, not to isolate untrusted code.

If none of the selected groups exist anymore (or no groups are checked), the extension is disabled until you select an existing group. Group IDs are local to each profile, so the selection is not synced.

## Notes

- Local extensions are local to this computer and profile; they are not included in Personal Sync.
- Extensions are installed as temporary add-ons and loaded again from their folders on every start.
- Only Firefox/NimbusFox WebExtensions with a Gecko ID are supported; Chrome-only extensions may need adjusting.
