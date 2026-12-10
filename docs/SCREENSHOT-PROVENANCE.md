# Screenshot provenance

Every folder of captured screens is named after the build that produced it, and
carries a PROVENANCE.txt with the same three values:

1. the commit the build was made from;
2. the sha256 of the Arabic bundle inside that build's APK, extracted from
   assets/bundles/bundle_ar.properties and hashed;
3. the sha256 of the APK file itself.

Folder name is `<app>/<commit>/` only when all three are known. Otherwise the
folder goes under `<app>/unverified-<reason>/` and its PROVENANCE.txt names which
of the three is missing. A folder is never named after a commit whose bundle is
not the one visible in the frames.

A folder name is read as evidence. Evidence without a source is worse than no
evidence, because someone can rely on it.

## Checking which bundle a frame shows

Each Arabic bundle has distinctive wording, so a frame can be matched to a bundle
by reading one long string. On the campaign screen:

- bundle 0.4 (`94cdb59c...`) reads `أكثر انفتاحا ومحتوى.` on one line, then
  `خرائط وميكانيكا حملة ممكن تكون غير متوازنة.` on the next.
- the older hand bundle (`99a13369...`) breaks the line after `أكثر انفتاحا`
  (`ومحتوى.` alone on the next line) and reads
  `خرائط وآليات قد تكون غير متوازنة.`

Read the frame zoomed. At normal size the two are easy to confuse.
