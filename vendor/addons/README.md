# Vendor add-ons (bundled distribution add-ons)

These exact signed XPI files are copied into
`dist/bin/distribution/extensions/<addon-id>.xpi` by
`scripts/install-distro-addons.ps1` (also invoked by `start-browser.ps1`).

| Add-on ID | Version | Source | License |
|---|---|---|---|
| `uBlock0@raymondhill.net` | 1.77.4 | https://addons.mozilla.org/firefox/addon/ublock-origin/ | GNU GPL v3.0 (`LICENSE-uBlock-Origin.txt`, extracted from the XPI) |
| `ru@dictionaries.addons.mozilla.org` | 0.4.5.2resigned1 | https://addons.mozilla.org/ru/firefox/addon/russian-spellchecking-dic-3703/ | BSD-2-Clause (`LICENSE-ru-dictionary.txt`, Alexander I. Lebedev) |
| `vot-ext-store@firefox` | 1.12.10 | https://addons.mozilla.org/ru/firefox/addon/voice-over-translation/ | MIT (`LICENSE-voice-over-translation.txt`) |

SHA-256 checksums are pinned in `scripts/install-distro-addons.ps1`:

- `uBlock0@raymondhill.net.xpi`: `5ffd52b863d5a02a639423e90252f7a7f8866c5599e360970f4d1f69dfc4b74a`
- `ru@dictionaries.addons.mozilla.org.xpi`: `1aff851a43ebfd0740a1f0d4ab354ea770e813144f288e6270efdd031a550283`
- `vot-ext-store@firefox.xpi`: `c16dbdc9379c5dde2c04740568272f9acc8d2d498a458992ee1b937c16b8ac24`

VOT (`vot-ext-store@firefox`) provides the built-in video translation button
on supported video sites. Its "translate on open" option is intentionally left
off by default; the extension sends audio/text through Yandex Translate servers
and needs an internet connection (videos up to 4 hours).

The English (US) spell-checking dictionary (`dictionaries/en-US.aff/.dic`) is
already built into Firefox and is not duplicated here. The NimbusFox Chrome
theme is built into the browser (`browser/themes/addons/nimbusfox-chrome`) and
is not distributed as an XPI.

AMO auto-updates for extensions, dictionaries and themes are enabled. The local
Russian langpack keeps the official `langpack-ru@firefox.mozilla.org` ID and is
protected from AMO replacement by `ExtensionSettings.updates_disabled` in
`browser/app/distribution/policies.json`.

When bumping a bundled add-on version, replace the XPI and its license file,
update `Version`/`Sha256`/`Url` in `scripts/install-distro-addons.ps1`, and
update the table above.
