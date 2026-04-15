# 재난톡 — JaenanTok `v1.0.1`

> Offline BLE mesh messaging for emergencies. No internet. No servers. Just Bluetooth.

JaenanTok lets nearby devices form a mesh network and exchange encrypted messages when infrastructure is down — earthquakes, floods, power outages, or anywhere off-grid.

## Features

| | |
|---|---|
| **Offline P2P** | Pure BLE mesh — no internet or servers required |
| **Multi-hop relay** | Messages hop between devices to reach beyond direct BLE range |
| **End-to-end encryption** | DMs via Noise XX · Channels via AES-256-GCM |
| **SOS broadcast** | One-tap emergency alert with GPS coordinates |
| **Channels** | Public and password-protected group channels |
| **Direct messages** | Encrypted 1:1 DM after Noise XX handshake |
| **Safety** | Keyword filter · block/report · relay opt-in |
| **Multilingual** | 한국어 · English · 日本語 · 中文 |

## Screenshots

<p align="center">
  <img src="screenshots/home.PNG" width="30%" alt="Home — channels and peers" />
  <img src="screenshots/emergency.PNG" width="30%" alt="Emergency channel with SOS" />
  <img src="screenshots/settings.PNG" width="30%" alt="Settings" />
</p>

## Tech Stack

- **Flutter** — iOS 14+ / Android 8.0+
- **State** — Riverpod
- **BLE** — Dual-role Central + Peripheral simultaneously
- **Crypto** — Noise XX, AES-256-GCM, Ed25519
- **Storage** — SQLite + SharedPreferences
- **l10n** — flutter_localizations + intl

## Getting Started

```bash
flutter pub get
flutter run              # debug
flutter run --release    # release (requires signing config)
flutter test             # all tests
flutter analyze          # lint
```

## Project Structure

```
lib/
├── core/
│   ├── ble/          # BLE scan, advertise, GATT, Android foreground service
│   ├── crypto/       # Noise XX, AES-GCM, Ed25519, key management
│   ├── mesh/         # MeshManager, multi-hop relay, deduplication
│   ├── protocol/     # Binary packet format, payload codec
│   ├── safety/       # Keyword filter, block, report, rate limiting
│   ├── storage/      # SQLite persistence
│   └── location/     # GPS for SOS and location sharing
├── screens/          # 9 screens
├── widgets/          # Reusable UI components
├── providers/        # Riverpod providers
├── models/           # Data models
├── l10n/             # ARB translation files (ko/en/ja/zh)
└── theme/            # Material 3 design system
```

For detailed architecture, encryption design, data flows, and known issues see [docs/architecture.md](docs/architecture.md).

## Changelog

See [CHANGELOG.md](CHANGELOG.md) for version history.

## Contributing

Contributions are welcome. Please open an issue before submitting a large pull request.

## License

MIT
