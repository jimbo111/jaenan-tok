# Changelog — JaenanTok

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
