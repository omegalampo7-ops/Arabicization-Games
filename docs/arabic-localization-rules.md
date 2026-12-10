# Arabic localization rules

Status: working rule, recorded 2026-12-10. Applies to every game ARABIFY ships.

## The register split

- **Interface text is Modern Standard Arabic.** Menus, buttons, settings, system messages, error
  dialogs, tooltips, store copy. A game interface is read by players in every Arabic-speaking
  country, and Egyptian colloquial narrows it to Egypt and reads wrong in a fantasy or military
  game. «انقطع الاتصال.» not «الاتصال اتقطع.».
- **Dialogue follows the source game's own voice.** If the original characters speak casually,
  the Arabic speaks casually. If the original is fantasy or military, it gets MSA. The source
  decides the register, not the translator's taste.
- There is no blanket "all MSA" and no blanket "all colloquial". The line is interface vs
  dialogue.

Colour tags, placeholders (`{0}`, `{1}`), key names, numbers and URLs are never translated or
reordered.

## Measured state, 2026-12-10

Mindustry Arabic bundle 0.4.2 (`ci/bundle_ar-0.4.2.visual.properties`, sha256
`ea94b7e041e14bed000d26ebc7f25e6596eb280cbe6d3aa587d273a5172e0bac`, 317,080 B, 3,496 strings):
326 strings carry Egyptian colloquial markers in interface text. Examples: `disconnect` reads
«الاتصال اتقطع.»; `screenshot.invalid` reads «الخريطة كبيرة أوي، ممكن الذاكرة متكفيش للصورة.»;
`servers.connect.confirm` reads «اتصل بسيرفرات بتثق فيها بس!».

None of the 326 has been changed. Splitting them between interface and dialogue, then rewriting
only the interface half, is separate work.

## Glossary

One term, one translation, everywhere. Verified against the shipped build 160.7 menu, English
next to Arabic.

| English | Arabic | Note |
| --- | --- | --- |
| Campaign | الحملة | |
| Load Game | تحميل لعبة | the second menu button is Load Game, not Play |
| Custom Game | لعبة مخصصة | |
| Join Game | انضم للعبة | |
| Editor | المحرر | |
| Settings | الإعدادات | |
| Mods | المودات | transliteration; «الإضافات» is cleaner Arabic and is the preferred term going forward |
| Quit | خروج | |
| Play | لعب | used inside the game, not on the main menu |
| Core Database | قاعدة بيانات النواة | |
| Save / Load | حفظ / تحميل | |
| Back | رجوع | |
| Research | البحث | |
| Planets | الكواكب | |
| Sectors | القطاعات | |
| Resources | الموارد | |
| Credits | شكر وتقدير | |

## Register defect to fix first

`settings.game` is translated «اللعب» (the act of playing) while the tab is the Game settings
category. Every other use of "game" in the bundle is «لعبة». It should be «اللعبة».
