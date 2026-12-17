# Evidence for the build the download serves: 1.0.226.12074

Everything here was produced on 17 December 2026 by the harness in `instinct-ahmed-assistant/ofag-pos-windows-test-run`, and copied out of the run artifacts because those expire after a few days.

## The bytes these proofs belong to

The public download, `releases/latest` in the harness repository, serves:

- version `1.0.226.12074+ca4a32b1b6e0bd5cdfb8cb06af8d177e38b3d29c` (from the exe's own PE resource)
- `POS-TRIAL-win-x64.zip`, sha256 `290a49738f365f36404d9885d34751e023d2213abc9d52d3aa581ea06f4d886b`, 64,090,803 bytes
- `OneForAllGood.Pharmacy.TRIAL.exe` inside it, sha256 `b014e5bc65c1063dd6813fa6f65ffd4441dd067e7d3138d918a79a6fc8bdf874`
- `update.json`, sha256 `a91753d86f58ebb3b9b10ea9d700376b47b01e7675b544f52a1097fe3fbb2510`, and its signature `59b2ccb93cdc58a92ed8cb6c67c2b88454c6b5d0b20b3556a92e848471637c53`, verified against the pinned key

Source commit: `ca4a32b1b6e0bd5cdfb8cb06af8d177e38b3d29c` in `instinct-ahmed-assistant/ofag-pos-windows`, branch `feat/balance-sheet-batch-discount`.

## Which proof ran on which bytes, and why it matters

Two kinds of proof exist here, and reading them as the same thing would be a mistake:

- **On the shipped bytes themselves** (the zip the link serves): the wire capture, hooks absent, the self-contained start, the update round trip, and the release alias check.
- **On the twin** (`l511b`, version `1.0.226.12071`, zip sha256 `51ce8da004f0f55b48b29e9946e0663f9bc7a1e00aed48ae496e90b5ad617fb6`, exe sha256 `a5bb8ca71156671da7f0e25fc7400f01859e0b39ee384635df7ee071eaa262fc`): every proof that has to drive the program's screen. The twin is built from the same commit with the test channel compiled in and nothing else changed. The shipped build has no channel by design - that is what "hooks absent" proves - so a screen-driving proof physically cannot run on it, and those proofs say NOT APPLICABLE there rather than pretending to pass.

## What is in this folder

| gate | bytes | run | result | folder |
| --- | --- | --- | --- | --- |
| wire capture | shipped | [50111439954](https://github.com/instinct-ahmed-assistant/ofag-pos-windows-test-run/actions/runs/50111439954) | PASSED | `wire-50111439954/` |
| hooks absent | shipped | [50111434424](https://github.com/instinct-ahmed-assistant/ofag-pos-windows-test-run/actions/runs/50111434424) | PASSED | `hooks-absent-50111434424/` |
| self-contained start | shipped | [50111444893](https://github.com/instinct-ahmed-assistant/ofag-pos-windows-test-run/actions/runs/50111444893) | PASSED | `selfcontained-50111444893/` |
| update round trip | shipped | [50111450231](https://github.com/instinct-ahmed-assistant/ofag-pos-windows-test-run/actions/runs/50111450231) | PASSED | `update-roundtrip-50111450231/` |
| design pass and both help pages | twin | [50110649429](https://github.com/instinct-ahmed-assistant/ofag-pos-windows-test-run/actions/runs/50110649429) | MEASURED, scroll_h=0 on both pages | `design-pass-twin-50110649429/` |
| balance sheet, read off the screen | twin | [50138928906](https://github.com/instinct-ahmed-assistant/ofag-pos-windows-test-run/actions/runs/50138928906) | PASSED on the twin (journeys-only, fails=0) | artifact not copied here |
| shift close with a cash variance | twin | [50138934215](https://github.com/instinct-ahmed-assistant/ofag-pos-windows-test-run/actions/runs/50138934215) | PASSED on the twin (journeys-only, fails=0) | artifact not copied here |
| updater refuses a package that is not the bytes its manifest names | twin | [50140567909](https://github.com/instinct-ahmed-assistant/ofag-pos-windows-test-run/actions/runs/50140567909) | PASSED on the twin; NOT proved on the shipped bytes | `tamper-refused-twin-50140567909/` |
| paper at 80 mm and 210 mm | twin | [50157706050](https://github.com/instinct-ahmed-assistant/ofag-pos-windows-test-run/actions/runs/50157706050) | PASSED on the twin (fails=0, notexecuted=0) on `l511g`, version `1.0.227.12274+08a21617`; still **not proved on the shipped bytes**, and no page has come out of a real printer | `print-only-twin-50157706050/` |

On the updater's refusal, in the app's own words from the twin run of 17 December 21:35: `updatestage=decision=none;why=the manifest is older than this build;manifest_version=1.0.203.13000+tamperproof;staged=none;running=1.0.226.12071`. The app never compared a hash, because the tampered manifest it was given is older than the build under test. With a fixture that claims a higher version than the build and a hash the served package does not have, the app refused on the bytes and said so in Arabic: `الملف الذي نُزّل لا يطابق البيان الموقّع للتحديث، فلم يُثبَّت. النسخة التي تعمل عليها لم تتغيّر.` That refusal is proved on the twin. On the shipped bytes it remains **unproved**, because a shipped build cannot be asked. The shipped build cannot answer a state verb at all - that is what "hooks absent" proves - so this proof can only be made real by having the updater write its refusal to a file the harness reads. That is written into the handover, not built.

No row in the table above is pending any more, and none of them is a proof on the shipped bytes beyond the four that say so. The rows that drive the app's screen ran on twins, for the reason given above: a shipped build has no state channel by design. On 17 December those rows were all reporting NOT APPLICABLE or failing on their own inputs, for a reason that turned out to be one defect - on a machine that has never run the program the trial notice is the first window, and the app answers no state command while it is up - plus a second class of defect in the drivers themselves, which kept reading a name, a filename or a row count that no longer matched what the app writes. Both were fixed and each fix was proved by a run that then read the figures. Two of those artifacts (the balance sheet and the shift close) were not copied in and will expire; the run links in the table are the record of what they reported.

## The print-only pass, and what its numbers are

Run [50157706050](https://github.com/instinct-ahmed-assistant/ofag-pos-windows-test-run/actions/runs/50157706050) drove the twin `l511g` (`1.0.227.12274+08a21617`, zip sha256 `e55be78cc37b7d730050278f383b9e462d57c4a7604ce54596e69ea3da7ec53d`) and passed with fails=0, notexecuted=0. It is a twin run: the build under test is not the build the download serves, and nothing in it says anything about 1.0.226.12074's own paper.

What it measured, in its own lines:

- the A4 invoice carries the QR at 40 mm and the barcode at 32.54 x 10.58 mm, on both the one-line and the five-line sale;
- the 80 mm and 58 mm receipts carry the QR at 30 mm and the barcode at 32.54 x 9 mm;
- the A4 page carries no automation name for either code - the reader finds the QR by the square vector block the page draws, which is why this measurement is possible on a shipped build too;
- five different barcodes put five lines in the cart, counted by the grid's own row count: the realised rows show four, because the cart grid virtualises and the fifth row is below the fold;
- a scan the app refuses is never refused in silence: the dialog carried `لا يوجد باركود مطابق برصيد صالح.` and the cart was 5 before and 5 after.

The scan log the run reads (`scan-log.txt`, one line per scan with the code and the outcome) is a twin feature at this commit and is **not** in the build the download serves.

Each folder carries its own README with the run link, the build it tested and the sha256 of every file beside it.

## What is not here, and will not be claimed

No page has come out of a real printer. The paper numbers in these records are the program's own rendering, measured as a page - not paper in a pharmacy. That gap needs the owner's printer and cannot be closed from a runner.
