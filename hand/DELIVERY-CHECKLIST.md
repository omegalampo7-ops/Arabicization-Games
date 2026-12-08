# Delivery checklist

Six rules, each with a command. A rule with no command does not count as
checked, and a check that passes on empty output is not a pass.

Every run of `hand/tools/gate.py` first runs its own self-tests: three W4 cases
and eight rule cases built from the bugs we actually hit. If those fail, the
numbers after them mean nothing.

```
python3 hand/tools/gate.py hand/ar-bundle.properties hand/ar-visual.properties
python3 hand/tools/gate.py screen hand/screens.json
```

---

## R1. Wrap in logical order, then shape each line

The engine wraps the **visual** string left to right and stacks the pieces
top-down, so any string it wraps comes out with its lines in reverse order. Wrap
in logical order first, shape each line on its own, and the top line stays the
first line.

Check: `lineorder()` in gate.py. Every line of the shipped value is turned back
into logical text and must appear in the source in the same order. The gate
prints how many multi-line keys and lines it actually compared, so a silent skip
cannot look like a pass:

```
line order: 705 multi-line keys, 944 lines checked
```

Fail kind: `lineorder`.

## R2. Digits run left to right, and the separator stays inside the number

`0 / 1` with spaces around the slash is two left-to-right runs, and the engine
swaps them to `1 / 0`. A number is one run: `0/1`, `1.5.5`, `12:30`.

Check: `digits()` in gate.py. Every number in the source must survive verbatim
in the visual string, and a spaced separator must come out tight and in the same
order.

Fail kinds: `digits` (a number is missing or reversed), `digit-sep` (the
separator was left outside the number).

## R3. Latin digits in counters and small UI, Arabic-Indic in prose only

The Arabic zero is a dot and the one is a stroke, so at UI size `٠/١` reads as
`. / \`. Counters, versions, ammo, timers and any number in a small widget use
Latin digits. Arabic-Indic digits stay in ordinary sentences.

Check: `indic()` in gate.py. A value with Arabic-Indic digits fails when the key
names a counter or a number (`count`, `version`, `ammo`, `progress`, `_id`, ...)
or when the value has no Arabic letters at all.

Fail kind: `indic-digits-ui`.

## R4. Every Arabic element is measured on a real screen

Text block height against the row height, text bounds against the container
bounds, and vertical centring of the font. Measured, not eyeballed.

Check: `screen_rows()` in gate.py, driven by `hand/screens.json`. Each row in the
manifest carries its band (`y0`, `y1`), the value box (`box`) and the label
column (`text_x`). The gate reports the value ink, its four margins inside the
box, and the label block against the row.

Fail kinds: `label-overflow` (the block leaves the row by more than
`overflow_px`), `label-continues` (it runs past the measurement margin, so it
leaves the row by even more), `v-center` (top and bottom margins differ by more
than `vcenter_px`), `ink-clipped` (the value ink touches its box), `no-value-ink`
and `no-label-ink` (nothing was found where something should be).

## R5. The frame comes from a 1080x2340 device, not a shrunken desktop window

A shrunk window crops the layout and leaves the buttons empty, so it cannot
answer any question about a phone screen.

Check: `screen_file()` in gate.py refuses any frame whose pixel size is not the
`device` size in the manifest.

Fail kind: `not-phone-size`.

## R6. Every screen of the game is opened, captured and measured

Before a delivery, each screen is opened, captured and measured. A screen with no
bands in `hand/screens.json` fails on purpose: it was never measured.

Fail kinds: `missing-frame` (the frame was never captured), `unmeasured` (no row
bands), `no-pil` (the measurement could not run at all).

Screen inventory for Mindustry:

| screen | frame | measured |
| --- | --- | --- |
| main menu | `build/demo/shots-01-menu.png` | no |
| settings | `build/demo/shots-02-settings.png` | no |
| play / campaign menu | `build/demo/shots-04-campaign.png` | no |
| planet select | `build/demo/shots-05-planet.png` | no |
| sector map | `build/demo/shots-06-sector-map.png` | no |
| tech tree | `build/demo/shots-07-tech-tree.png` | no |
| in-game HUD | `build/demo/shots-11-hud.png` | no |

Screen inventory for Feudal Tactics:

| screen | frame | measured |
| --- | --- | --- |
| main menu | `build/demo/01_main_menu.png` | no |
| preferences | `build/demo/02_preferences.png` | yes (run 48059636355) |
| achievements grid | `build/demo/06_achievements_grid.png` | no |
| achievement details | `build/demo/07_achievement_details.png` | no |

A row band is filled in only after a frame exists. Bands copied from an older
build are a lead, not a measurement: re-measure on the build being delivered.
