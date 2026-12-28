# NimbusFox Privacy Policy

Effective date: December 28, 2026

NimbusFox is an open-source browser based on Mozilla Firefox (Release 162.0.1). This policy explains how NimbusFox handles user data, in particular the optional **Personal Sync** feature.

## Data collection

NimbusFox does **not** operate any developer-run servers, analytics, advertising, crash reporting, or telemetry. The developer does not collect, receive, sell, or share personal data.

## Personal Sync

Personal Sync is an optional end-to-end encrypted synchronization feature:

- All synchronized data (bookmarks, history, passwords, addresses, payment cards, settings, extensions/themes, tab groups, tabs and containers) is encrypted **on the user's device** before it is uploaded.
- Encryption keys and the passphrase never leave the user's device and are never sent to the developer or to cloud providers.
- Cloud providers only receive encrypted files (ciphertext) and basic file metadata (name, size, modification time). They cannot read the synchronized content.
- With **Yandex.Disk**, encrypted files are stored in the user's own app folder (`app:/personal-browser/sync/v1/`).
- With **Dropbox**, encrypted files are stored in the user's own app folder (`Apps/NimbusFox`).
- OAuth access and refresh tokens and an optional remembered master key are stored locally in the browser's Login Manager (`https://personal-sync.invalid` entries are internal and hidden from the password UI and export).
- Local sync state and the encrypted sync shadow are stored in the browser profile directory on the user's device.

Cloud providers process the encrypted files under their own terms and privacy policies. The developer of NimbusFox has no access to the user's cloud account or tokens.

## Browser data

Normal browsing data (history, cookies, cache, bookmarks, passwords, etc.) stays on the user's device in the browser profile unless the user explicitly enables Personal Sync or exports it. NimbusFox does not enable Mozilla telemetry, Firefox Accounts, or Mozilla Sync.

## Third-party extensions and websites

Extensions and websites installed or visited by the user are governed by their own privacy policies. Bundled third-party components and their licenses are listed in the repository documentation.

## Data deletion

Users can delete cloud sync data and disconnect cloud accounts from **Settings → Sync → Danger zone** in NimbusFox. Removing the browser profile deletes all locally stored NimbusFox data.

## Contact

Questions about this policy can be raised via GitHub Issues:
https://github.com/Val030/NimbusFox/issues

---

# Политика конфиденциальности NimbusFox (кратко, RU)

NimbusFox — открытый браузер на основе Mozilla Firefox (Release 162.0.1). Разработчик не имеет своих серверов, не собирает телеметрию, аналитику и не получает персональные данные.

**Personal Sync** — необязательная синхронизация со сквозным шифрованием: все данные шифруются на устройстве пользователя, ключи и парольная фраза не покидают устройство, облачный провайдер видит только зашифрованные файлы и метаданные. С Яндекс.Диском файлы лежат в папке приложения `app:/personal-browser/sync/v1/`, с Dropbox — в папке приложения `Apps/NimbusFox`. OAuth-токены и запомненный мастер-ключ хранятся локально в менеджере паролей браузера и скрыты из его интерфейса и экспорта. Удалить облачные данные и отключить аккаунты можно в «Настройки → Синхронизация → Опасная зона».

Вопросы: https://github.com/Val030/NimbusFox/issues
