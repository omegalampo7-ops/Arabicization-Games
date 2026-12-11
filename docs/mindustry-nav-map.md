# Mindustry 146 (F-Droid 160.7) navigation map, pixel_5 1080x2340

Measured from real captures of the Arabicized build (APK sha256
bd1c7805c2ccf72bfc52ca70ab8858766951af59791e7b5c3161a75f3f6a2a2a,
bundle_ar.properties sha256 6ae7e076b918450c852ac2c18088990834dde0660c3ed4ee6086b5e0de8b5f91).
Recorded once so later runs do not re-measure pixels.

## Main menu tile grid

| Tile | Arabic label | Center (x,y) |
|---|---|---|
| Campaign | الحملة | 411,856 |
| Load game | تحميل لعبة | 671,856 |
| Custom game | لعبة مخصصة | 411,1142 |
| Join game | انضم للعبة | 671,1142 |
| Editor | المحرر | 411,1427 |
| Settings | الإعدادات | 671,1427 |
| Mods | المواد | 411,1711 |
| Quit | خروج | 671,1711 |

A tap between rows (for example 670,1364) hits nothing and leaves the game on
whatever screen it was already showing. Always confirm with a capture.

## Campaign planet selection

Two planet cards side by side, center row about y=1090:
- Serpulo card center 315,1090
- Erekir card center 764,1090
- Confirm button (حسنا) 540,2249
- Back arrow bottom-left 190,2249

## Screen capture names

`mindustry-tour-<name>.png` in `build/test-game/localized/real/`. A capture that
lands on the wrong screen keeps the name of the screen it was meant to show, so a
miss is visible as a wrong picture rather than renamed into a fake step.
