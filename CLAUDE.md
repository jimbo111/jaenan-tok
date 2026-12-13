# CLAUDE.md — 재난톡 (JaenanTok)

> BLE mesh emergency messaging app — no server, no internet, fully offline.

For detailed architecture, see [architecture.md](docs/architecture.md).

## Project Overview

- **Platform:** Flutter (iOS 14+ / Android 8.0+ API 26)
- **State Management:** Riverpod (StreamProvider from singleton services)
- **BLE:** Dual-role — Central (scanner) + Peripheral (advertiser) simultaneously
- **Crypto:** Noise Protocol XX (peer DM) + AES-256-GCM (channel encryption) + Ed25519 (signing)
- **Storage:** SQLite (messages) + SharedPreferences (identity, settings, blocklist)
- **Backend:** None. Fully offline P2P over BLE.
- **Store Category:** Utilities (primary) / Communication (secondary)
- **Legal pages:** `https://your-domain.com/jaenan-tok/`

## Directory Structure

```
jaenan_tok/
  lib/
    main.dart                    # App entry, lifecycle, SOS alert handler
    core/
      ble/
        ble_mesh_service.dart    # Central mesh coordinator (scan, connect, relay)
        ble_peripheral_service.dart  # GATT server (advertise, notify)
        foreground_task_service.dart  # Android Doze protection
      crypto/
        identity_service.dart    # Peer ID, X25519/Ed25519 keys
        encryption_service.dart  # Noise XX sessions + channel AES-GCM
        noise_handshake.dart     # Noise XX state machine + transport
      mesh/
        mesh_manager.dart        # High-level API (send, receive, channels, peers)
        deduplication.dart       # Exact, insertion-ordered id map with expiry
      protocol/
        packet.dart              # Binary packet serialization
        payload_codec.dart       # Message/announce/channelAnnounce payload encoding
        fragmentation.dart       # Signed fragments for packets over 182 bytes + bounded reassembler
        message_type.dart        # Protocol message type enum
      storage/
        message_db.dart          # SQLite persistence
      safety/
        keyword_filter.dart      # Korean profanity filter + evasion detection
        block_service.dart       # Peer blocklist
        rate_limiter.dart        # Per-link verification, per-peer, relay + emergency relay budgets
        report_service.dart      # Abuse report queue (local only)
      location/
        location_service.dart    # GPS for SOS/location sharing
      constants.dart             # BLE UUIDs, protocol params, timeouts
    features/emergency/          # Text 119 SMS, find-me siren/strobe, emergency tools sheet
    screens/                     # 9 screens (home, chat, peers, settings, etc.)
    widgets/                     # Reusable widgets (bubbles, tiles, status, toasts, sheets)
    providers/                   # Riverpod providers (mesh_providers, safety_providers)
    models/                      # Data models (message, peer, channel, BLE state)
    theme/                       # Material 3 design system (light/dark)
  docs/
    architecture.md              # Detailed architecture reference
    appstore/                    # App Store review PDFs + generator script
    PHASE_1-5 specs              # Phase specs with checklists
  test/                          # Unit + widget tests
```

## Key Architecture Decisions

1. **Singleton services** — `MeshManager`, `BleMeshService`, `EncryptionService`, `IdentityService` are singletons. Riverpod wraps them as `Provider<T>` for UI access.
2. **Immutable stream snapshots** — All `StreamController.add()` calls emit `List.unmodifiable(List.of(...))` to prevent concurrent modification.
3. **Two-id dedup** — `markProcessed(packet.signedId)` (signed fields + signature) runs synchronously before any `await` to prevent dual-path (Central+Peripheral) duplicate delivery. `messageId` does not cover the signature and is marked only after the signature verifies, so a forged copy cannot shadow the genuine packet.
4. **Relay opt-in** — Users must consent to relay. Each packet is relayed at most once. Budget: 300 relays/min global plus a 60/min reserve for `#긴급`, 30 verified msgs/peer/10s (counted after signature verification), signature checks (content and announces) 150/arrival link/10s and 500/10s global; over-budget content is held for the sender's next announce, not dropped. A signedId is relayed at most once.
5. **No plaintext DM** — DMs require completed Noise XX handshake. No fallback.
6. **Scan stability** — `_isScanning` flag prevents stop/start loops. Only `_forceRestartScanning()` (on resume) resets the scan. Heartbeat every 30s via cleanup timer.
7. **Channel sync** — Channels broadcast via `channelAnnounce` packets. Discovered channels shown with "참여" button. Password-protected status preserved across mesh.
8. **Default-deny crypto** — Unregistered peers rejected at handshake completion. `sign()` throws on uninitialized state.

## Data Flow Summary

```
Send: UI → MeshManager (block+filter+save) → BleMeshService (encrypt+sign) → BLE radio
Recv: BLE radio → BleMeshService (dedup+verify+decrypt) → MeshManager (block+filter+save) → UI
Relay: recv packet → dedup → verify sig → TTL-1 → re-broadcast (exclude source on Central path)
DM:   ChatScreen detects @peerId → sendDirectMessage() → Noise XX encrypt → BLE
Channel: joinChannel() → announceChannel broadcast → peers see discovered channel → join
```

## Build & Run

```bash
cd jaenan_tok
flutter pub get
flutter run                    # debug
flutter run --release          # release (needs signing config for Android)
flutter build ipa              # App Store archive
flutter test                   # all tests
flutter analyze                # lint
```

## App Store Submission

- **Privacy Policy:** `https://your-domain.com/privacy-policy`
- **Support URL:** `https://your-domain.com/support`
- **Category:** Utilities (primary), Communication (secondary)
- **Review attachments:** `docs/appstore/` (test guide, architecture, compliance PDFs)
- **Export compliance:** Uses encryption (Noise XX, AES-256-GCM, Ed25519) — handle in App Store Connect during upload
- **App Privacy:** "Data Not Collected" — no server, no analytics, no tracking

## Known Constraints

- **MTU / fragmentation:** Fragments and single-write packets are sized for 182 bytes (v1.0.1 Android links). Packets over that are sent whole and as origin-signed fragments; v1.0.1 relays fragments but cannot reassemble them. SOS text must stay within `LocationService.sosMaxBytes` (87 UTF-8 bytes) and keep the `[SOS]` tag.
- **Compatibility:** Never change the packet header, GATT UUIDs or Noise message sizes (32/94/62) without a protocol version plan; v1.0.1 peers drop unknown versions and types.
- **iOS background:** BLE scan throttled, `localName` stripped — peers in background are less discoverable. Advertising force-restarted on resume.
- **Max connections:** 7 simultaneous BLE connections (hardcoded)
- **In-memory messages:** 2000 max, oldest trimmed — no lazy-load from SQLite yet
- **Channel keys:** Derived once from password, no rotation mechanism
- **No forward secrecy:** Noise transport keys don't rotate within a session
- **Peripheral relay:** Central writes skip the arrival link and the origin's link, but Peripheral `notifyAll` reaches every subscriber (device ID != peer ID); echoes are dropped by dedup on the receiver
- **Signature cost:** Ed25519 verification is pure Dart on the UI isolate (about 1.4 ms on desktop); verification budgets are sized from that

## Convention Notes

- Multilingual UI — KO / EN / JA / ZH via `AppLocalizations`. All user-facing strings must use `l10n` keys (no hardcoded literals). ARB source: `lib/l10n/app_ko.arb`. Run `flutter gen-l10n` after editing ARBs.
- Channel IDs prefixed with `#`, DM channels prefixed with `@`
- Emergency channel `#긴급` cannot be left, SOS only sent there
- System messages use `messageType: ContentType.system`. Join/leave rows have `senderId` `'system:join'` / `'system:leave'` and the peer nickname as content; `messageDisplayText()` words them per locale. Older rows (`senderId: 'system'`, Korean content) render as stored
- Reserved channel names: `lobby`, `긴급`, names starting with `@` or `#`
- BLE logging: `[BLE]` prefix via `dart:developer` — visible in Xcode console
