# 재난톡 — Gap Analysis Report

**Date:** 2026-03-26 (updated 2026-03-26)
**Auditors:** 3 specialized agents (Architecture, Product/Emergency, Security)
**Status:** Critical gaps G1-G10, G14 FIXED. G13, G15-G20 fixed in the 2026-12 review (see CHANGELOG "Unreleased"); G23 partly addressed by the find-me signal. Open: G8 (keys not in secure storage), G11, G12 (except fragmentation), G21, G22, G24-G26.

---

## Executive Summary

~~The app has solid architecture and UI but critical runtime failures.~~ **All critical gaps have been fixed.** The crypto pipeline now uses proper async/await, messages persist in SQLite, SOS includes GPS location, background BLE is maintained via foreground service, and rate limiting prevents DoS attacks. The remaining gaps are MEDIUM/LOW severity.

---

## CRITICAL — Must Fix Before Any Deployment

### G1. Sync Crypto Wrappers = All Encryption/Signing is No-Op
**Flagged by:** All 3 agents
**Root cause:** `sign()`, `verify()`, `encrypt()`, `decrypt()`, `encryptForChannel()`, `decryptFromAnyChannel()` use `.then()` to extract async results synchronously. In Dart's event loop, `.then()` schedules a microtask that executes AFTER the return statement.

**Runtime behavior:**
- `sign()` always returns 64 zero bytes
- `verify()` always returns false (except zero-sig bypass — see G7)
- `encrypt()` / `decrypt()` always return null → fallback to plaintext
- `encryptForChannel()` always returns null → plaintext

**Impact:** Zero confidentiality, zero authentication. All messages in plaintext.

**Files:**
- `identity_service.dart:107-118, 137-150`
- `encryption_service.dart:102-117, 178-197`

**Fix:** Convert entire packet pipeline to async/await. Remove sync wrappers.

---

### G2. No Signature Verification in Packet Processing
**Flagged by:** All 3 agents

`_processReceivedPacket()` in `ble_mesh_service.dart:281-301` never calls `verify()`. Packets are processed and relayed without checking the Ed25519 signature against the sender's public key. Any BLE device can forge packets with any `senderId`.

**Impact:** Complete sender impersonation. Fake SOS, fake rescue team messages.

**Fix:** Add signature verification before the message type switch. Reject and don't relay packets that fail verification.

---

### G3. Messages Lost on App Restart (In-Memory Only)
**Flagged by:** All 3 agents

`MeshManager._messages` is a `List<MeshMessage>` in memory. No database. Phone crash, battery death, force close → all messages vanish. SOS history, shared locations, emergency instructions, all gone.

**Impact:** In a multi-day disaster, survivors lose all context on every phone restart.

**Files:** `mesh_manager.dart:54`

**Fix:** Add SQLite/Hive persistence. Save on receive, load on startup.

---

### G4. No GPS Location in SOS
**Flagged by:** Product + Architecture agents

SOS sends text `[SOS] 구조 요청! 도움이 필요합니다!` but NO location data. GPS works without internet. Rescuers need to know WHERE the person is. This is arguably the single most important feature for a disaster app.

**Fix:** Add `geolocator` package, attach GPS coordinates to SOS messages.

---

### G5. No SOS Receive Alert (Sound/Vibration)
**Flagged by:** Product + Architecture agents

When an SOS message arrives, there's no sound, no vibration, no notification. It's just another message in the chat. A survivor might miss an incoming rescue message.

Only haptic: `HapticFeedback.heavyImpact()` on SOS SEND (home_screen.dart:134). Nothing on RECEIVE.

**Fix:** Detect `[SOS]` prefix in received messages → trigger vibration pattern + system alert sound.

---

### G6. No Background Execution (Android Foreground Service)
**Flagged by:** All 3 agents

AndroidManifest declares `FOREGROUND_SERVICE` and `FOREGROUND_SERVICE_CONNECTED_DEVICE` but NO code implements them. On Android, BLE scanning stops within minutes of backgrounding (Doze mode). iOS has declared `UIBackgroundModes` but state restoration is not implemented in AppDelegate.

**Impact:** User locks phone to save battery → mesh breaks. In a disaster, users CANNOT keep the app in foreground at all times.

**Fix:** Implement Android ForegroundService with persistent notification. Implement iOS state restoration in AppDelegate.

---

### G7. Zero-Signature Bypass Backdoor in verify()
**Flagged by:** Security + Architecture agents

`identity_service.dart:143-144`:
```dart
if (signature.every((b) => b == 0)) return true;
```

Even after fixing G1 (sync wrappers), this line means any packet with 64 zero bytes as signature passes verification. This is a permanent authentication backdoor.

**Fix:** Remove this line entirely. No valid use case for accepting zero signatures.

---

## HIGH — Significantly Reduces Disaster Utility

### G8. Keys in SharedPreferences (Plaintext on Disk)
**Flagged by:** Security + Architecture agents

Ed25519/X25519 private key seeds stored in `SharedPreferences` (XML file on Android, NSUserDefaults on iOS). Readable on rooted devices, included in backups, not encrypted at rest.

**Fix:** Migrate to `flutter_secure_storage` (Android Keystore / iOS Keychain).

---

### G9. No Rate Limiting (Battery Drain DoS)
**Flagged by:** Security + Product agents

No per-peer or global rate limiting in receive or relay paths. An attacker can flood thousands of unique messages, draining battery on every device in the mesh. With TTL=7, each injected packet amplifies across the entire network.

**Fix:** Per-peer rate limit (max 10 msg/10s). Global relay budget (max 100 relays/min). Temporary blacklist for excessive peers.

---

### G10. No Pre-Configured Quick Messages
**Flagged by:** Product agent

Injured/elderly person with trembling hands can't type under stress. Need one-tap emergency templates:
- "도움이 필요합니다" (Help needed)
- "부상당했습니다" (I'm injured)
- "갇혔습니다" (I'm trapped)
- "안전합니다" (I'm safe)

**Fix:** Add quick-message buttons above the input bar in emergency channel.

---

### G11. No Message Queue/Retry for Offline Peers
**Flagged by:** Product + Architecture agents

Message sent before any peers connect is marked "failed" and never retried. `sendMessage()` returns `true` even when broadcasting to zero peers. No offline queue.

**Fix:** Queue unsent messages in local DB. Auto-retry when peers appear.

---

### G12. 8 Protocol Message Types Defined but Unimplemented
**Flagged by:** Architecture agent

Defined in `message_type.dart` but fall through to `default: break` in packet processing:
- `fragmentStart` (0x05), `fragmentContinue` (0x06), `fragmentEnd` (0x07)
- ~~`channelAnnounce` (0x08)~~ — **FIXED**: full send/receive/UI pipeline implemented
- `channelRetention` (0x09)
- `deliveryAck` (0x0A), `deliveryStatusRequest` (0x0B), `readReceipt` (0x0C)

Most impactful missing: **deliveryAck** (user doesn't know if SOS was received) and **fragmentation** (long messages fail silently at BLE MTU ~182 bytes).

---

## MEDIUM — Important for Production

### G13. Relay Consent Toggle is Cosmetic *(fixed: `_relay()` returns early unless `relayEnabled`)*
Settings has a relay toggle stored in SharedPreferences `relay_consent`, and the UI correctly shows enabled/disabled state with descriptive subtitles — but `BleMeshService._relay()` still relays unconditionally. The preference is never read in the BLE relay path.

### G14. No Reconnection Backoff Strategy *(fixed: 2/5/10/30/60 s backoff)*
Single retry after 2 seconds (`ble_mesh_service.dart:447`), no exponential backoff, error silently swallowed. In disaster conditions with intermittent connections, need 2s→5s→10s→30s with max 5+ retries.

### G15. No Message Fragmentation *(fixed: origin-signed fragments, see architecture.md)*
BLE MTU ~182 bytes on iOS. Protocol header ~40 bytes → ~140 bytes payload max. GPS coordinates + message text easily exceeds this. Long messages fail silently.

### G16. No Timestamp Validation on Message Packets *(fixed: 1 h past / 10 min future window)*
Only validated on `announce` packets. Regular `message` packets have no timestamp check. Allows replay attacks after dedup window (1 hour) expires.

### G17. Relay Forwards Unverified Packets *(mitigated: bad signatures from known senders are not relayed; unknown-key packets are relayed once for v1.0.1 multi-hop, within the relay budget)*
`_relay()` is called unconditionally after processing. Malformed, unsigned, or forged packets are amplified across the entire mesh.

### G18. MessageId Excludes Signature (Suppression Attack) *(fixed: two-id dedup, messageId marked only after verification)*
`messageId = SHA256(type + senderId + timestamp + payload)` — signature not included. Attacker can replace signature on a legitimate packet; their version has the same messageId and arrives first, causing the legitimate version to be deduped and dropped.

### G19. ReportService Not Initialized on Startup *(fixed: initialized in MeshManager.start)*
`ReportService.initialize()` is never called during app boot. Previously saved reports are silently lost on restart.

### G20. Stream Providers Start in AsyncLoading Until First Event *(fixed: providers seed current state)*
`bluetoothStateProvider`, `connectedPeersProvider`, etc. are StreamProviders wrapping broadcast controllers that only emit on change. Initial state is `AsyncLoading` indefinitely until first event.

---

## LOW — Nice-to-Have

### G21. No Offline Disaster Information/Guides
Phase 3 planned "오프라인 재난 정보" but never implemented.

### G22. No Emergency Mode (Large Text, High Contrast)
No accessibility mode for injured/elderly users in disaster conditions.

### G23. No Flashlight SOS Morse Code *(partly: find-me siren + screen flash; camera flash not used)*
Phone camera flash as physical rescue signal.

### G24. No Mesh Network Visualization
Users can't see topology, hop distance, or estimated mesh reach.

### G25. No Voice Messaging
Text-only — problematic for hands-free use when injured.

### G26. Unused Dependencies in pubspec.yaml
`pointycastle`, `collection`, `typed_data`, `riverpod_annotation`, `cupertino_icons` — declared but never imported.

---

## Fix Priority Roadmap

### Immediate (Before Store Submission)
1. **G1** — Fix async crypto pipeline (root cause of G2, G7, G8 cascade)
2. **G3** — Add message persistence (SQLite)
3. **G7** — Remove zero-signature bypass
4. **G2** — Add signature verification to packet processing
5. **G5** — SOS receive alert (vibration + sound)
6. **G4** — GPS location in SOS
7. **G10** — Pre-configured quick messages

### Before Production Launch
8. **G6** — Android foreground service + iOS state restoration
9. **G8** — Migrate keys to flutter_secure_storage
10. **G9** — Rate limiting
11. **G11** — Offline message queue
12. **G14** — Reconnection backoff

### v1.1+
13. **G12** — deliveryAck, fragmentation
14. **G15** — Message fragmentation
15. **G13** — Wire relay consent toggle
16. All LOW items

---

*This document should be updated as gaps are resolved.*
