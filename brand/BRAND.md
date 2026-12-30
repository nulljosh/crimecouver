# Crimecouver brand

One city at night in the rain, one hot red. Loud display type, quiet body text.

## Type
- **Seawall**, our own typeface, drawn by `tools/make_font.py` in two cuts from one set of skeletons. Optical kerning on every pair, proportional figures.
  - **Seawall** (`brand/Seawall.ttf`): heavy, narrow, capitals only. Wordmark, titles, tags, shop signs in the city.
  - **Seawall Text** (`brand/SeawallText.ttf`): upper and lower case. Every sentence, button and HUD line, in the game and on the site.
- Never set body copy in the display face. The app icon is the wordmark on night (Joshua's call, 2026-11-02).

## Colour
| Token | Hex | Use |
|---|---|---|
| `--vv-night` | #0c0d10 | page and menu background |
| `--vv-asphalt` | #15171c | cards, panels |
| `--vv-curb` | #25272d | rules, borders |
| `--vv-fog` | #a3a6ad | secondary text |
| `--vv-paper` | #f3f1ec | primary text |
| `--vv-red` | #e0362c | the one action colour: CTAs, CRIME in the wordmark, wanted stars |
| `--vv-gastown` | #e8b21a | Joshua |
| `--vv-kits` | #5b8cff | Ben |
| `--vv-victoria` | #c9ccd3 | Alexandre |
| `--vv-seawall` | #2e9e8f | water, maps |

## Wordmark
`CRIME` in red over `COUVER` in paper, both in the display face, stacked, slanted. On photos, a 48 percent black scrim behind it, never a gradient.

## Layout
8 point grid (`--vv-1` to `--vv-12`), radii 8 / 16 / 24, controls 48 high and pill shaped. Full-bleed art, then content in a 1200 wide column.

## Files
`site/css/brand.css` holds every token; the landing, the title screen and the pause menu load it. The game loads the same two fonts.
