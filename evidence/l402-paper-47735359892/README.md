# l402 paper evidence, run 47735359892

The first A4 invoice the program has produced, and the 80 mm receipt from the same run. Kept here because the run artifact expires after five days and the next run's pages are compared against these.

- Run: https://github.com/instinct-ahmed-assistant/ofag-pos-windows-test-run/actions/runs/47735359892
- Commit: 6b346e9bd46510da7095a9323f8d513bedfea317 (workflow layout-detail-l402.yml)
- Build under test: TRIAL zip sha256 d6d3c2d49986f8fa5d44611321e4b91662b50bbe3421b5d44f6416aea13cbb50 (5,171,338 bytes), inner exe sha256 dec8e8242739a566d42874dd96a7c3cff3d33501a5a19bc56e66b25b74c3794c (15,658,690 bytes), from the l402-candidate pre-release.
- Result: RESULT FAILED print fails=35, and the layout gate failed on unreachable=6 in both sweeps. Nothing was published from this run.

Files, hashes computed from the bytes:

| file | sha256 | size |
| --- | --- | --- |
| paper-80mm-page1.png | b201e0123fdbb684ac29eb01a6633d2cf9566f359524ddcdc61e470d1791cd6d | 95014 |
| paper-210mm-page1.png | ccbf7cacc1a4101070e6e4894ab00fe2232e48ab013be5a3bb3c4e2745c22815 | 96174 |
| print.json | 45ed795cc4d24bb0a985d5f299b3f360405f20e63aa65a2d5cd634530440bda4 | 5135 |

- paper-80mm-page1.png: 640x1343 px at 203 dpi. The 80 mm receipt, items in the order of the sale, subtotal 137.10, discount 5.00, total 132.10.
- paper-210mm-page1.png: 1241x1754 px at 150 dpi. The A4 invoice: head, items, totals, policy, barcode, qr, footer.
- print.json: the app's capture record for the sale print-capture-paper, with its metrics and its 13 problems. Its text measure does not work on these pages; the pages themselves are legible, and its ink box reads to the page edge.

Synthetic TRIAL data only: the store name, address and phone in the pictures are placeholders.
