# l403 paper evidence, run 47737957900

The two pages the l403 build produced, and the capture record that came with them. Kept here because the run artifact expires after five days.

- Run: https://github.com/instinct-ahmed-assistant/ofag-pos-windows-test-run/actions/runs/47737957900
- Commit: 19a09787a2a7107aefc6ffa035a94c763ff68443
- Build under test: TRIAL zip sha256 a8da6a13c063704ea721b4545f481920cd4e76a0bb50e14f3d785cc744c6057b (5,181,083 bytes), inner exe sha256 c1b41f9b65f0b2fa7c9a6fbf9f21294c3d0c50e24b8576e57ecfc6d1f17450aa (15,681,218 bytes), from the l403-candidate pre-release.
- Result: RESULT FAILED print fails=19, layout-detail fails=2, rail-only fails=1. Nothing was published from this run.

Files, hashes computed from the bytes:

| file | sha256 | size |
| --- | --- | --- |
| paper-80mm-page1.png | 0faeb65f4f24451a7c45e5c786ebc69272c23b678e03c7f8a1904ca4a62c3088 | 94422 |
| paper-210mm-page1.png | 1c36ecf91a34f0a4ead9a7d30c01e276c78b2096388f8fdbffaff06f91eabe65 | 95886 |
| print.json | edf3c9990c21619c289c00839e20c8dcaf0004e52e319920d24c492a729124ac | 9708 |

- paper-80mm-page1.png: 640x1333 px at 203 dpi, document 80x166.75 mm. The 80 mm receipt, items in the order of the sale, subtotal 137.10, discount 5.00, total 132.10. A pixel scan of this file finds ink from 4.00 to 75.95 mm across and 4.00 to 162.6 mm down, inside the printable box of 4.04 to 76.04 mm.
- paper-210mm-page1.png: 1241x1754 px at 150 dpi, document 210x297 mm. The A4 invoice: head, items, totals, policy, barcode, qr, footer. The same scan finds ink from 15.07 to 194.90 mm across and 14.90 to 208.8 mm down, inside the printable box of 15.07 to 195.07 mm.
- print.json: the app's capture record for the sale print-capture-paper, with its metrics and its 7 problems. Its ink box reports the raster's own edges on three of four sides (right = bitmap width, top 0, bottom = bitmap height) rather than where the ink is, which is why it calls both pages cut at the right edge. Its text reader returns every line in reversed visual order and calls the store name unjoined at 14 glyphs for 13 letters. The pages themselves are legible and joined.

Synthetic TRIAL data only: the store name, address and phone in the pictures are placeholders.
