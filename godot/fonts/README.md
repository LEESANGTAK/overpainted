# Fonts

- `ui_regular.tres` — the UI serif font: Gowun Batang Regular (`GowunBatang-Regular.ttf`).
- `ui_bold.tres` — headings and painting titles: Gowun Batang Bold (`GowunBatang-Bold.ttf`).
- `GowunBatang-Regular.ttf`, `GowunBatang-Bold.ttf`, `OFL.txt` — Gowun Batang, licensed under the SIL Open Font License 1.1.
- `NotoSansKR-VF.ttf` — kept in repo (unused by default UI theme).
  TODO before shipping: subset the font to the glyphs the game uses to reduce web build size.
- `Galmuri11.ttf`, `Galmuri11-Bold.ttf`, `Galmuri9.ttf`, `Galmuri-OFL.txt` — Galmuri pixel fonts by Lee Minseo
  (github.com/quiple/galmuri), SIL Open Font License 1.1. Every pixel-art screen uses them (scripts/ui/pixel_kit.gd):
  Galmuri11 at 12 px and Galmuri9 at 10 px on the 256x160 art-pixel frame. Imported without antialiasing, hinting
  or oversampling. About 12.6 MB together: subset them to the game's glyphs before shipping (web build size).
