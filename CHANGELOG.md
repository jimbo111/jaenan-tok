# Changelog — JaenanTok

## [Unreleased]

> **Status of this branch.** This review ran on the v1.0.1 source in this repository. The App Store app has since moved to 1.0.2, which already uses packet types 0x05-0x07 for its own fragment layout (16-bit index and total). The fragment format below is therefore not compatible with 1.0.2 and later store builds, and will not ship as written. The review fixes and emergency features are being carried into the next store release on top of 1.0.2's protocol; this branch is kept as the record of the review.

A full review of the app: BLE transport, mesh, crypto, storage and UI. Wire format, GATT UUIDs and the Noise handshake stay compatible with v1.0.1.

**New:**
- Message fragmentation: packets larger than one 182-byte BLE write are split into signed fragments and reassembled (up to 24 fragments, about 1,900 bytes of text), so the full 500-character message limit now works. Small packets are sent exactly as before. Reassembly is bounded and tolerates forged fragments.
- Compact SOS and location text (`[SOS] 구조 요청 37.566535,126.977969 ±15m`) that fits a single write to v1.0.1 peers; coordinates in received messages open in the device's map app.
- "Text 119": after an SOS, or from the emergency channel, open the SMS app with the SOS and coordinates prefilled. Works without any peers; offers "Call 119" if no messaging app opens.
- "Find me": full-screen siren and screen flash for people who are trapped. The siren uses the Android alarm stream so it sounds even with media volume off. The flash stays at 2 per second (under the 3 Hz seizure threshold) and is steady when reduce motion is on.
- The emergency channel keeps a reserved relay budget, so SOS traffic is not crowded out on a busy mesh.

**Security:**
- Nothing is displayed unless its Ed25519 signature verifies. Packets from a sender whose key is not yet known are held briefly and delivered once the sender announces itself.
- Unsigned announces are rejected and peer signing and static keys are pinned per session, closing a way to impersonate a peer and take over its DMs.
- Duplicate detection can no longer be poisoned by a forged copy of a packet, and each packet is relayed at most once.
- Messages and channel announces outside the replay window are rejected; clocks up to 10 minutes off are tolerated.
- Noise handshake: strict message order with rollback on failure, queued per-peer work, recovery when the final handshake message is lost, and nonce-exact replay protection.
- Handshake packets are processed only by their recipient; DMs never fall back to plaintext; a location shared in a DM now goes through the encrypted session instead of a broadcast.
- Rate limits are charged per BLE link and count only verified packets, so a forged sender ID cannot get a real peer (or its SOS) blacklisted.
- Android cloud backup and device transfer exclude the key store and message database.

**Reliability:**
- Fixed a bug that showed already-seen messages again after about 10,000 messages.
- The app now restores the newest messages on startup (it showed the oldest 1,000 once history grew past that), keeps the newest 50,000 on disk, and adds a timestamp index (database schema v2, migrated automatically).
- Sent messages show as sent instead of staying on "sending"; messages interrupted by an app kill restore as failed.
- BLE: reconnect backoff, recovery after Bluetooth is toggled, scans that restart after platform errors, no more ghost connection attempts, and relayed peers no longer fill the 7-connection limit.
- DM handshakes work with three or more devices nearby.
- Too-large writes are reported as failed instead of silently lost.
- Location lookup can no longer block an SOS from sending, and falls back to a recent fix when GPS is slow.
- "Delete all data" now clears messages, channels, channel keys, DM sessions, the block list and settings immediately; a new identity is generated on the next launch.

**UI and accessibility:**
- Incoming SOS alerts are visible again (toasts were rendering fully transparent) and appear above the keyboard.
- History, Bluetooth status, peers and DMs show right after launch; chats open at the newest message.
- Nicknames starting with an emoji no longer crash the peer list, chat or blocked list.
- The keyword filter no longer masks ordinary emergency sentences such as "사람이 죽어가요".
- Password-protected channels must be re-entered with the password after a restart. A channel announced as protected by someone else can still be joined without a password after a warning.
- Fixed double sends, dialogs that leaked controllers, overflow at large text sizes, and the permission screen not continuing after Settings.
- Screen-reader labels, 48 dp touch targets, 4.5:1 contrast for the status pill, and reduce-motion support.
- System messages and errors from the mesh layer are now localized.

**Known limitations:**
- v1.0.1 devices relay fragments but cannot reassemble them.
- iOS limits background BLE; peers are most reliable with the app in the foreground.
- Radio behavior has been verified by unit tests only; device testing is still required before release.

---

## [1.0.1] 2026-04-14

**Security fixes:**
- keyExchange packets now filter by `recipientId` — previously every peer processed every handshake packet
- GPS location shared inside a DM now travels through Noise XX encryption instead of plaintext broadcast
- `messageId` hash now includes the Ed25519 signature, preventing a suppression attack where an attacker replaces the signature on a legitimate packet to claim its deduplication slot

**Reliability fixes:**
- Stale Noise sessions cleared on reconnect without causing an asymmetric deadlock — only the initiator (lex-smaller peer ID) clears and re-initiates; the responder session is replaced naturally when the new handshake message 1 arrives
- Incoming DMs from peers the user has declined are now correctly dropped
- Peers with no nickname display the first 8 characters of their peer ID instead of an empty label
- `ChatScreen` migrated from `ref.listen` (invalid outside `build()`) to `ref.listenManual` — eliminates an `AssertionError` in debug builds

---

## [1.0.0] 2026-03-26

Initial release.

- Offline BLE mesh messaging — no internet, no servers
- Multi-hop relay with user opt-in
- End-to-end encryption: Noise XX (DM) · AES-256-GCM (channels) · Ed25519 (signing)
- SOS broadcast with GPS coordinates
- Public and password-protected channels
- SQLite message persistence
- Safety: keyword filter, block, report
- Multilingual: 한국어 · English · 日本語 · 中文
- Android foreground service (Doze protection)
