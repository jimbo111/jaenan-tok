# Architecture — 재난톡 (JaenanTok)

> Companion to [../CLAUDE.md](../CLAUDE.md). This document covers detailed architecture, data flows, and component interactions.

---

## System Architecture

```
┌──────────────────────────────────────────────────────────┐
│                        UI LAYER                          │
│  Screens → Widgets → Riverpod Providers                  │
│  (Flutter Material 3, KO/EN/JA/ZH via AppLocalizations)  │
└────────────────────────┬─────────────────────────────────┘
                         │ ref.watch / ref.read / ref.listen
                         ▼
┌──────────────────────────────────────────────────────────┐
│                    STATE LAYER (Riverpod)                 │
│  StreamProviders ← MeshManager streams                   │
│  StateNotifiers for permission, onboarding               │
│  Family providers for per-channel message filtering      │
│  discoveredChannelsProvider for channel sync              │
└────────────────────────┬─────────────────────────────────┘
                         │ singleton access
                         ▼
┌──────────────────────────────────────────────────────────┐
│                   MESH MANAGER (Orchestrator)             │
│  send/receive messages, channel management, peer lifecycle│
│  Channel announcement broadcast + discovery              │
│  Delegates to: BleMeshService, EncryptionService,        │
│  BlockService, KeywordFilter, MessageDb                  │
└────────┬──────────────┬──────────────┬───────────────────┘
         │              │              │
         ▼              ▼              ▼
┌────────────┐  ┌──────────────┐  ┌──────────────┐
│ BLE LAYER  │  │ CRYPTO LAYER │  │ SAFETY LAYER │
│ Scan+Adv   │  │ Noise XX     │  │ Block+Filter │
│ Connect    │  │ AES-GCM      │  │ Rate Limit   │
│ Relay      │  │ Ed25519 Sign │  │ Report Queue │
│ Heartbeat  │  │ Key Verify   │  │              │
└────────────┘  └──────────────┘  └──────────────┘
         │
         ▼
┌──────────────────────────────────────────────────────────┐
│                    STORAGE LAYER                         │
│  SQLite (messages, channels) + SharedPreferences (keys)  │
└──────────────────────────────────────────────────────────┘
```

---

## App Startup Flow

```
main() → ProviderScope(JaenanTokApp)
  └─ _AppShell watches 3 providers:
     1. onboardingCompleteProvider → false? → OnboardingScreen (3 pages)
        → AsyncError? → ErrorScreen (not onboarding)
     2. blePermissionProvider → false? → PermissionScreen
     3. meshInitProvider → loading? → splash; error? → retry screen
        └─ MeshManager.start():
           a. IdentityService.initialize() (Completer-guarded, load/generate keys)
           b. BlockService.initialize()
           c. MessageDb: restore saved messages (filter blocked senders)
           d. BlePeripheralService.initialize() (GATT server setup)
           e. If BLE powered on: startScanning() + startAdvertising()
           f. ForegroundTaskService.start() (Android only)
           g. announcePresence() + announceAllChannels() after 1s delay
     4. All ready → HomeScreen
```

---

## Navigation Graph

```
HomeScreen (bottom nav: Channels | Peers)
├─ Channels tab
│  ├─ Joined channels → tap → ChatScreen(channelId)
│  ├─ Discovered channels → "참여" button (password prompt if protected)
│  ├─ Long-press channel → leave dialog (disabled for lobby/#긴급)
│  ├─ FAB → create channel dialog (name + optional password)
│  └─ AppBar → SettingsScreen
│
├─ Peers tab
│  ├─ tap peer → bottom sheet (info + "DM 보내기" button)
│  │  └─ DM button → ChatScreen(channelId: '@peerId')
│  └─ FAB → SOS dialog (with location, sends to #긴급 only)
│
├─ SettingsScreen
│  ├─ LegalScreen (privacy/terms/guidelines)
│  └─ BlockedUsersScreen
│
└─ ChatScreen
   ├─ DM mode (@peerId) → sendDirectMessage() (Noise XX encrypted)
   ├─ Channel mode (#name) → sendBroadcast() (AES-GCM if protected)
   ├─ Message bubbles (long-press → copy/report/block)
   ├─ Quick message chips (emergency channel only)
   └─ Location share button
```

---

## Provider Dependency Graph

```
meshManagerProvider (Provider<MeshManager> — singleton)
  ├─ bluetoothStateProvider (StreamProvider)
  ├─ connectedPeersProvider (StreamProvider)
  ├─ messagesProvider (StreamProvider)
  │  ├─ channelMessagesProvider (Provider.family<channelId>)
  │  └─ channelLastMessageProvider (Provider.family<channelId> — channel-row preview)
  ├─ joinedChannelsProvider (StreamProvider)
  │  ├─ discoveredChannelsProvider (Provider<Map<String, bool>>)
  │  └─ protectedHintProvider (joined open channels that peers announce as protected)
  └─ sosAlertProvider (StreamProvider)

Every StreamProvider seeds the current state on subscribe, so screens built
after MeshManager.start() do not miss events emitted during startup.

blePermissionProvider (StateNotifier<bool>)
  └─ meshInitProvider (FutureProvider — gates on permission)

onboardingCompleteProvider (AsyncNotifier<bool>)
myPeerIdProvider / myNicknameProvider
blockServiceInitProvider → blockedPeersProvider
```

---

## BLE Mesh Topology

Each device operates as **both Central and Peripheral** simultaneously:

- **Central role:** Scans for nearby peripherals, connects, reads characteristics
- **Peripheral role:** Advertises service UUID + peer ID, accepts connections, sends notifications

**Connection limits:** Max 7 simultaneous links. Only a neighbor's own announce binds its peer ID to a link, so peers reached through relays do not use up connection slots.

**MTU:** `connect()` requests 512; the app no longer issues a second, smaller request. Links to v1.0.1 Android peers may still run at 185 (182 usable bytes per write). A write larger than a link's MTU is reported as a failed send, and the Peripheral path skips notifications that exceed a subscriber's MTU instead of truncating them.

**Reconnect:** One connect attempt per peer at a time, with backoff of 2 / 5 / 10 / 30 / 60 seconds shared by the scan and reconnect paths. Scan results older than 5 seconds are ignored. Link state is released only on a real disconnect, not after a silence timeout.

**Scan stability:** `_isScanning` flag prevents stop/start loops. Only `_forceRestartScanning()` (called on foreground resume) stops then restarts. The 30 s cleanup timer restarts a scan that the platform stopped on error, and on Android refreshes the scan every 25 minutes so it is never downgraded to opportunistic mode.

**Heartbeat:** Every 30 seconds, the cleanup timer sends `announcePresence()` (prevents 60s idle peer eviction) and re-announces all joined channels (so late-joining peers discover existing channels).

**Advertising:** Deferred until `_handleAdapterState(on)`. `startAdvertising(force: true)` on resume stops and restarts to clear stale iOS background state.

**Dual-path dedup:** `_broadcast()` sends via both Central (write) and Peripheral (notify) paths. Receiver may get the same packet from both. The packet's `signedId` is marked immediately (before any `await`) to prevent the race; see [Message Deduplication](#message-deduplication).

**Relay:** A packet is relayed at most once (tracked by `signedId` in a set that is never unmarked). Relay skips both the link the packet arrived on and the origin's link, and never relays packets addressed to this device.

---

## Binary Packet Format

```
Offset  Size  Field
0       1     version (0x01)
1       1     type (MessageType enum)
2       1     ttl (hop limit, default 7)
3       8     timestamp (ms since epoch, big-endian)
11      1     flags (bit0: hasRecipient, bit1: hasSig, bit2: compressed)
12      2     payloadLength (big-endian)
14      8     senderId
22      8?    recipientId (if flags & 0x01)
?       N     payload
?       64?   Ed25519 signature (if flags & 0x02)
```

**Signed data** = version + type + timestamp + senderId + [recipientId] + payload (excludes TTL for relay compatibility).

---

## Encryption Architecture

### Peer-to-Peer (Noise XX → ChaChaPoly)

```
Initiator                         Responder
────────                         ─────────
Msg 1: → e (ephemeral pubkey)
                                  Msg 2: ← e, ee, s, es
                                  (ephemeral + encrypted static + DH)
Msg 3: → s, se
(encrypted static + DH)
────── Session Ready ──────
Transport: ChaChaPoly with counter-based nonce
  - Replay protection: each nonce accepted once inside a 1000-message window
  - Post-handshake: remote static key verified against announce-provided key
  - Default-deny: unregistered peers rejected at handshake completion
  - Strict turn order; a failed read rolls the handshake state back
  - Simultaneous initiation settles on the lower peer ID as initiator; the
    higher-ID side initiates itself if no session completes within 20 s
  - The first static key seen for a peer ID is pinned until the session ends
```

### Channel (PBKDF2 → AES-256-GCM)

```
Password + channelId
  → PBKDF2-HMAC-SHA256 (100k iterations, salt = SHA256(channelId))
  → 256-bit AES key
  → AES-256-GCM encrypt/decrypt with random 12-byte nonce
```

Key derivation runs in a background isolate so joining a channel does not block the UI. A message decrypted with a channel key must name that same channel.

### Packet Signing (Ed25519)

- Nothing is delivered without a verified signature. Announces are verified with the key they carry; every other packet type (except keyExchange, which the Noise handshake authenticates and which is processed only when addressed to this device) is verified against the sender's announced key.
- A packet from a sender whose key is not yet known is held (32 entries, at most 4 per sender, 120 s) and still relayed; it is verified and delivered when the sender's announce arrives.
- Unsigned announces are rejected. A peer's signing key is pinned while the peer is tracked; an announce with a different key is dropped.
- Messages and channel announces must carry a timestamp within 1 hour in the past and 10 minutes in the future (announces: 10 minutes either way). The timestamp is part of the signed data and relays do not rewrite it.
- `sign()` throws `StateError` if IdentityService not initialized (fail-fast, no silent empty bytes)

---

## Channel Sync

```
Device A creates #shelter
  → MeshManager.joinChannel('#shelter', password: '1234')
  → BleMeshService.announceChannel('#shelter', isProtected: true)
  → BLE broadcast channelAnnounce packet

Device B receives channelAnnounce
  → _handleChannelAnnounce() → PayloadCodec.decodeChannelAnnounce()
  → MeshManager.onChannelAnnounced(channel)
  → _discoveredChannels['#shelter'] = true (isProtected)
  → UI shows "#shelter" with a lock and a join button

Device B taps join
  → Password dialog → joinChannel('#shelter', password: '1234')
  → PBKDF2 key derivation → can now decrypt channel messages
  → Re-announces channel to other peers (preserves isProtected flag)

Heartbeat: Every 30s + on resume, all joined channels re-announced
```

The protected flag is advisory: any peer can announce any channel name as protected. Joining without a password is allowed after a warning that messages will not be encrypted. If a joined open channel is later announced as protected (for example a protected channel restored from a v1.0.1 database), the chat shows a dismissible banner offering to enter the password. Channel keys live only in memory, so after a restart protected channels move to the Discovered list and ask for the password again. The discovered list is capped at 100 entries.

---

## Message Deduplication

`DeduplicationService` is an exact, insertion-ordered map of processed ids. Entries expire after the replay window (1 hour + 10 min future tolerance) and the map is capped at 30,000 ids (two per packet); at the cap, expired ids are dropped first, then the oldest.

The receive path keeps two ids per packet:

1. **`signedId`** — hash of the signed fields plus the signature. Marked synchronously on receipt, before any `await`, so the Central and Peripheral receive paths cannot both process (or relay) the same packet.
2. **`messageId`** — does not cover the signature, so anyone can produce a packet with a given `messageId`. Marked only after the signature verifies (direct path, release from the unverified hold, announces). A forged or tampered copy therefore never makes the genuine packet look like a duplicate.

A packet is dropped if either id is already marked.

---

## Safety Pipeline

### Inbound (receive path)
```
BLE packet → (1) Replay window → (2) Dedup (signedId mark) → (3) Sender blacklisted?
  → (4) Signature verify (150 checks/arrival link/10s, 500/10s global, announces included; over-budget content → held until the sender's next announce) → (5) Per-peer rate limit (30 verified/10s) + messageId mark
  → (6) Block check → (7) Keyword filter → (8) Channel membership → UI
Relay: 300/min global
```

### Outbound (send path)
```
Broadcast: User text → (1) Keyword filter → BLE broadcast
DM:        User text → (1) Block check → (2) Keyword filter → Noise XX encrypt → BLE
```

---

## SQLite Schema

```sql
-- Schema version 2. v1 databases are upgraded in place without data loss.
CREATE TABLE messages (
  id TEXT PRIMARY KEY,
  channel_id TEXT NOT NULL,
  sender_id TEXT NOT NULL,
  sender_nickname TEXT NOT NULL,
  content TEXT NOT NULL,
  timestamp INTEGER NOT NULL,
  recipient_id TEXT,
  delivery_status TEXT NOT NULL,
  message_type TEXT NOT NULL
);
CREATE INDEX idx_messages_channel ON messages(channel_id, timestamp DESC);
CREATE INDEX idx_messages_timestamp ON messages(timestamp);  -- v2

CREATE TABLE joined_channels (
  channel_id TEXT PRIMARY KEY,
  is_protected INTEGER NOT NULL DEFAULT 0                    -- v2
);
```

- Startup loads the newest 1,000 messages in time order (the in-memory list is capped at 2,000).
- The table is pruned to the newest 50,000 rows each time the database opens.
- Joined channels are written in one transaction. Messages left in `sending` by a killed app are restored as `failed`.
- The database file and SharedPreferences are excluded from Android cloud backup and device-to-device transfer.

---

## Localization (l10n)

- **Locales:** Korean (`ko`), English (`en`), Japanese (`ja`), Chinese Simplified (`zh`)
- **Infrastructure:** `flutter_localizations` + `intl`; ARB source files in `lib/l10n/`
- **Template:** `app_ko.arb` is the source of truth; `flutter gen-l10n` auto-generates Dart classes
- **Runtime lookup:** `AppLocalizations.of(context)!` in all widgets; `MaterialApp.onGenerateTitle` for task-switcher title
- **Locale persistence:** `localeProvider` stores user-selected locale in SharedPreferences (`'app_locale'` key); `null` = follow system locale
- **Non-Flutter strings:** `ForegroundTaskService` reads the stored locale from SharedPreferences and uses a static switch to localize Android notification text (no BuildContext available in that layer)

---

## Theme System

- **Seed color:** `#FFE53935` (red) → Material 3 `ColorScheme.fromSeed()`
- **Modes:** Light + Dark (system-automatic via `ThemeMode.system`)
- **Spacing:** 8px grid (xxs=2 through massive=64)
- **Typography:** Korean-optimized, 10 named styles (displayLarge=28px to micro=10px)
- **Avatar colors:** 8-color palette, deterministic from `peerId.hashCode`

---

## Known Remaining Issues

### Security
| Issue | Component | Severity |
|-------|-----------|----------|
| Messages stored plaintext in SQLite | MessageDb | Medium |
| Channel PBKDF2 salt is deterministic (SHA256 of public channelId) | EncryptionService | Medium |
| Replay window (1000) is bitmap-less — replays within window accepted | NoiseTransportState | Medium |
| Unicode fullwidth chars bypass keyword filter | KeywordFilter | Medium |

### Reliability
| Issue | Component | Severity |
|-------|-----------|----------|
| Peripheral relay cannot exclude source peer (deviceId != peerId) | BlePeripheralService | Medium |
| `decryptFromAnyChannel()` is O(channels) per message | EncryptionService | Medium |
| Timestamp validation only on announce packets, not messages | BleMeshService | Medium |
| `_peerHistory` in RateLimiter unbounded — memory exhaustion possible | RateLimiter | Medium |
| GPS 5-second timeout too short for cold start | LocationService | Low |

### UX
| Issue | Component | Severity |
|-------|-----------|----------|
| No forward secrecy (transport keys don't rotate) | NoiseTransportState | Medium |
| No per-channel message trimming (global 2000 cap) | MeshManager | Medium |
| No landscape layout handling | All screens | Low |
| Peer list not sorted by signal strength | PeersScreen | Low |

### Previously Fixed
| Fix | Details |
|-----|---------|
| Scan stop/start loop | `_isScanning` flag, force restart only on resume |
| Peripheral advertise before BLE ready | Deferred to adapter state callback |
| Duplicate messages on first send | `markProcessed` before `await` |
| DM sent as broadcast | ChatScreen routes @peerId to `sendDirectMessage()` |
| SOS sent to lobby + emergency | Now only sent to #긴급 |
| Onboarding reset on data delete | `onboarding_complete` flag preserved |
| Noise XX messageCount before validation | Incremented only after success |
| Unregistered peers bypass key verification | Default-deny on handshake completion |
| `sign()` returns empty bytes | Now throws StateError |
| UTF-8 decode crash on malformed packets | try-catch in PayloadCodec |
| Mutable list in StreamController | Immutable snapshots emitted |
| `_handleNewMessages` in build() | Moved to ref.listen in initState |
| Channel sync (dead code) | Full channelAnnounce send/receive/UI |
| Password-protected channels | isProtected preserved, password prompt on join |
| Relay subtitle layout jank | Fixed line-count change on toggle |
| SOS failure toast on no peers | Distinct error for "no peers" vs actual failure |
| i18n — KO/EN/JA/ZH | flutter_localizations + intl; all UI strings through AppLocalizations |
| Hardcoded strings post-i18n | Empty state, snackbars, onboarding fallback, ReportType labels, Android notification |
| JA signal strings (missing が) | All 5 signal strength labels corrected |
| ZH block vocabulary (封锁→屏蔽) | 13 strings corrected to natural social-app term |
| EN translation quality | Removed `(s)` anti-patterns, improved relay/onboarding copy |
