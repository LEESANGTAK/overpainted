# Fonts

- `ui_regular.tres` — the old UI serif font, no longer used and left out of every export: Gowun Batang Regular (`GowunBatang-Regular.ttf`).
- `ui_bold.tres` — its bold, the same: Gowun Batang Bold (`GowunBatang-Bold.ttf`).
- `GowunBatang-Regular.ttf`, `GowunBatang-Bold.ttf`, `OFL.txt` — Gowun Batang, licensed under the SIL Open Font License 1.1.
- `NotoSansKR-VF.ttf` — kept in the repository, unused, left out of every export.
- `Galmuri11.ttf`, `Galmuri11-Bold.ttf`, `Galmuri9.ttf`, `Galmuri-OFL.txt` — Galmuri pixel fonts by Lee Minseo
  (github.com/quiple/galmuri), SIL Open Font License 1.1. Every pixel-art screen uses them (scripts/ui/pixel_kit.gd):
  Galmuri11 at 12 px and Galmuri9 at 10 px on the 256x160 art-pixel frame. Imported without antialiasing, hinting
  or oversampling. About 12.6 MB together. The web build keeps only the glyphs it shows: tools/subset-fonts.mjs runs
  in .github/workflows/pages.yml, on the checkout there, so the files here stay whole. Galmuri9 keeps all Hangul
  (it shows the tester's name). New text in the scripts or data is picked up by itself.
