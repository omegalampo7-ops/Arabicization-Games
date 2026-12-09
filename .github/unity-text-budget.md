# Unity text: byte budget decisions

Every string we inject into a Unity IL2CPP game has to fit the exact byte slot of
the English literal it replaces, because the literal lives in a packed blob in
`global-metadata.dat` whose boundaries come from the metadata table. Shaping
Arabic into Presentation Forms-B costs 3 bytes per letter instead of 2, so the
Arabic has roughly 50% less room than the English it replaces.

Rule we follow: never cut a sentence into something that no longer carries its
meaning. When the faithful Arabic does not fit, pick a shorter Arabic phrasing
that says the same thing, and record it here.

| # | English literal | Byte slot | Faithful Arabic | Faithful bytes | What we inject | Injected bytes | Why |
|---|-----------------|-----------|-----------------|----------------|----------------|----------------|-----|
| 1 | `Learn the ropes` | 15 | تعلم الأساسيات | 37 shaped | ابدأ | 12 shaped + 3 pad = 15 | The label sits on the tutorial toast; "ابدأ" ("start") keeps the instruction a player reads there. The full phrase cannot fit 15 bytes at 3 bytes per shaped letter. |
| 2 | `Welcome to Doggiehood! Drag to look around the neighborhood.` | 60 | مرحبا بك في دوغي هود! اسحب لتنظر حول الحي | 105 shaped | مرحبا! اسحب لتنظر حولك | 58 shaped + 2 pad = 60 | Keeps the welcome, the drag instruction and "around you". Drops the greeting particle "بك" and the word "الحي" (neighborhood) only because the slot is 60 bytes; meaning of the action is unchanged. |

Notes for review:

- Slot sizes are measured from the English literal bytes in `global-metadata.dat`
  of `doggiehood-v0.19.0-emulator.apk` (APK sha256
  `761f3aa7a10c9287c3ca341455fffe4b0ecee26ce0c8701e9d3a679c65996196`).
- Shaped Arabic is 3 bytes per letter in UTF-8 (U+FE70..U+FEFC); unshaped Arabic
  is 2 bytes per letter. A shaped phrase therefore needs about 1.5x the bytes of
  the same phrase unshaped.
- If a game has no slot big enough for a faithful sentence, the right answer is a
  bigger literal in that game's own metadata table, not a shorter sentence: that
  needs the table rebuilt, which we have not done yet.
