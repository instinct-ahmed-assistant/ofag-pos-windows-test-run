# l401 paper evidence, run 47732189073

The first paper the program has ever produced and captured. Kept here because the run artifact expires after five days.

- Run: https://github.com/instinct-ahmed-assistant/ofag-pos-windows-test-run/actions/runs/47732189073
- Commit: 5c6c1aa2d52510b596bc9835988b623aa3520ee4 (workflow layout-detail-l401.yml)
- Build under test: TRIAL zip sha256 8bdbdda468732bfffb2f226b07fcc3da447dfa95e125f8891ae6ed8e5c5161cc, inner exe sha256 012c81ba9c9f353a5d45310b1aa53ab4b7c26d139c0c10d7277c8d8677a129ff, from the l401-candidate pre-release.
- Result: RESULT FAILED print fails=61. The app's own paper measure reported every text element missing; the pages are legible. Nothing was published from this run.

Files, hashes computed from the bytes:

| file | sha256 | size |
| --- | --- | --- |
| paper-80mm-page1.png | f63ecc85f9cf02a906041bd43e39f7af5a493b5f5eb1276b30521346b41282e0 | 88841 |
| paper-210mm-page1.png | f2110d8c287fa8260ff2e8d00c65892eab84fea797f076b49150e8dd06415e5c | 88841 |
| print.json | see the file | 5604 |

- paper-80mm-page1.png: 640x1268 px at 203 dpi, 80.08 mm x 158.66 mm. The 80 mm receipt from a synthetic sale.
- paper-210mm-page1.png: 1241x1754 px at 150 dpi, 210.14 mm x 297.01 mm. The same receipt content laid out on A4.
- print.json: the app's own capture record for the sale print-capture-paper, including its metrics and the 26 problems it raised.

Synthetic TRIAL data only: store name, address and phone in the pictures are placeholders.
