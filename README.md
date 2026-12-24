# DeskOrbit

Remote control and file transfer between Android and Windows, by Creative Mind IT Solutions — like AnyDesk / UltraViewer.

- **Control a PC from your phone** — see the Windows screen, tap, drag, scroll, type, special keys.
- **See and control a phone from a PC** — screen share (MediaProjection) + control (Accessibility service).
- **Transfer files** both ways, saved to Downloads › DeskOrbit.
- **Help other people** — 9-digit ID + one-time password, Allow / Deny prompt on the controlled device, red "being controlled" bar, Stop button, session log.

Connection: WebRTC (encrypted end to end), signaling over Supabase Realtime, free Open Relay TURN (swap for a paid TURN in `lib/core/config.dart` for reliability).

Signing: `android/key.properties` + keystore (never committed).
