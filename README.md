# 재난톡 — JaenanTok `v1.0.1`

> Offline BLE mesh messaging for emergencies. No internet. No servers. Just Bluetooth.

JaenanTok lets nearby devices form a mesh network and exchange encrypted messages when infrastructure is down — earthquakes, floods, power outages, or anywhere off-grid.

## Features

| | |
|---|---|
| **Offline P2P** | Pure BLE mesh — no internet or servers required |
| **Multi-hop relay** | Messages hop between devices to reach beyond direct BLE range |
| **End-to-end encryption** | DMs via Noise XX · Channels via AES-256-GCM |
| **SOS broadcast** | One-tap emergency alert with GPS coordinates, sized to fit a single BLE write |
| **Text 119** | Opens your SMS app with the SOS and your coordinates prefilled — works with no peers nearby |
| **Find-me signal** | Full-screen siren and screen flash for people who are trapped (flash stays under 3 Hz) |
| **Open in Maps** | Coordinates in SOS and location messages open in the device's map app |
| **Long messages** | Messages larger than one BLE write are split into signed fragments and reassembled |
| **Channels** | Public and password-protected group channels |
| **Direct messages** | Encrypted 1:1 DM after Noise XX handshake |
| **Signed delivery** | Nothing is shown unless its Ed25519 signature verifies; peer keys are pinned |
| **Safety** | Keyword filter · block/report · relay opt-in · per-link rate limits |
| **Multilingual** | 한국어 · English · 日本語 · 中文 |
| **Accessible** | Screen-reader labels, 48 dp targets, large-text layouts, reduce-motion support |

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
- **Storage** — SQLite (schema v2, auto-migrated) + SharedPreferences, excluded from Android backup
- **l10n** — flutter_localizations + intl

## Getting Started

```bash
flutter pub get
flutter run              # debug
flutter run --release    # release (requires signing config)
flutter test             # all tests (unit + widget, no device needed)
flutter analyze          # lint
```

The BLE, Noise and storage layers are covered by unit tests that run without a radio. Radio behavior (MTU, reconnects, background modes) still needs testing on real devices.

## Compatibility with v1.0.1

> This section describes the code in this repository, which is based on v1.0.1. The App Store app is at 1.0.2 or later, whose long-message fragments use a different layout, so builds of this branch cannot exchange long messages with current store builds. Anything that fits in one write, including the SOS alert, is unaffected.

The wire format, GATT UUIDs and Noise handshake are unchanged, so new builds and v1.0.1 devices share one mesh:

- Packets that fit in one 182-byte write are sent exactly as before. Larger packets go out whole and as signed fragments; v1.0.1 devices relay fragments but cannot reassemble them, so they only see long messages over links that negotiated a large MTU.
- The new SOS text keeps the `[SOS]` tag, so v1.0.1 devices still raise an SOS alert.
- New builds require a valid signature on everything they display. Messages from a v1.0.1 peer are shown once that peer's announce has been received.

## Project Structure

```
lib/
├── core/
│   ├── ble/          # BLE scan, advertise, GATT, Android foreground service
│   ├── crypto/       # Noise XX, AES-GCM, Ed25519, key management
│   ├── mesh/         # MeshManager, multi-hop relay, deduplication
│   ├── protocol/     # Binary packet format, payload codec, fragmentation
│   ├── safety/       # Keyword filter, block, report, rate limiting
│   ├── storage/      # SQLite persistence
│   └── location/     # GPS for SOS and location sharing
├── features/
│   └── emergency/    # Text 119, find-me siren/strobe, emergency tools sheet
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
