# VoiceUp Flutter — Room, Gifts & Games Refinement

This update builds on the supplied `VoiceUp-Flutter-Updated.zip` and changes Flutter files only.

## Delivered

- Reworked the room host panel into a compact premium host card with a crown/host treatment, avatar frame support, and points.
- Rebuilt seat tiles with clearer occupied/empty states, animated speaking emphasis, mic status badges, seat numbers, points, and moderator/host labels.
- Rebuilt the gift sheet with a recipient selector, live wallet balance, tier filters (all / small / medium / large), clearer gift selection states, and a stronger send action.
- Enhanced the fallback gift animation with a glowing focal area, expanding ring, particles, gift artwork (when available), and gift name. Existing server-provided SVGA effects remain supported.
- Refined the UNO lobby and player cards, and improved card presentation and active-turn player tiles.

## Preserved

- Existing API routes and request payloads.
- Server-authoritative gift charging and wallet balance response.
- Server-authoritative UNO rules and turn actions.
- LiveKit, Firebase, room polling, seat requests, profiles, catalog/CDN assets, and SVGA playback.
- Android Native, Backend, Firebase rules, and admin-web files were not intentionally changed.

## Games scope

The supplied backend migration and service currently support `uno` as the game kind. The Flutter UI therefore improves UNO but does not add dice, roulette, or other games with fake/local-only outcomes. Additional games require matching server-side rules, validation, persistence, and API routes before they can be exposed as real multiplayer games.

## Validation

- Archive integrity checked.
- Dart delimiter scan passed for all Dart source files.
- Flutter/Dart SDK is not installed in this execution environment, and network access is unavailable; `flutter pub get`, `flutter analyze`, `flutter test`, and APK build could not be run here. Run these commands from `app/` before release.
