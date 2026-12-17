# The paper at 80 mm and 210 mm, run 50157706050

This is the print path proved end to end - on the twin, not on the bytes the download serves.

- Run: https://github.com/instinct-ahmed-assistant/ofag-pos-windows-test-run/actions/runs/50157706050
- Harness commit: `4922373`
- Build under test: the twin `l511g`, version `1.0.227.12274+08a21617`, zip sha256 `e55be78cc37b7d730050278f383b9e462d57c4a7604ce54596e69ea3da7ec53d`
- Result: **PASSED**, fails=0, notexecuted=0.

What the run's own lines say:

- `XPSQRHOW one-line mm=210 qr_mm=40 matched=[geometry: the largest square vector block on the page, 1 multi-module path(s) beside it (the page carries no automation name for the code)]`, and the same on the five-line sale. The A4 invoice carries a 40 mm QR.
- `XPSBAR one-line mm=210 width_mm=32.54 height_mm=10.58`; the 80 mm and 58 mm pages carry the barcode at 32.54 x 9 mm.
- `XPSQR` on the 80 mm and 58 mm pages: 30 mm, found by the app's own automation name.
- `CARTCOUNT realised=4 grid_row_count=5`: five different barcodes put five lines in the cart. The realised rows show four because the cart grid virtualises and the fifth row is below the fold - the grid's own row count is the count.
- `REFUSALVISIBLE cart_before=5 after=5 spoke=True sentence=[...]`: a scan the app refuses is never refused in silence, and it adds nothing to the cart.
- `XPSHASH one_line_80=3D5902A82A84C051 five_line_80=8FD02FB6CDE1E4A3 identical=False`: the five-line print is a different document from the one-line print.

## What this does not prove

- It is not the build the download serves. Nothing here says anything about 1.0.226.12074's own paper; the reader change is what makes the same measurement possible on a shipped build, and that has not been run there yet.
- No page has come out of a real printer. These are the program's own renders and its own page geometry, measured as a page.
- The scan log this run reads is a twin feature at this commit and is not in the build the download serves.

## The files

| file | sha256 | size |
| --- | --- | --- |
| 10-first-window.png | `a50f6ca59a320762e7d8580a8ba1b718bc35e6ab3bfeca8b34048c2ed433539f` | 66053 |
| VERDICT.txt | `878478d53fd07c44bb7623a1666956ed54baf2000d9f8b5923d501558775a7ba` | 440 |
| appreceipt1-210.png | `c397319f1b68e0ad334da0143a487cceb72df5f073980eaa1edf04cf9d84f8cb` | 42472 |
| appreceipt1-58.png | `1ade479b315e192ef0bd37c6e959b3a60cf14ee7b5dd9253d8408c68217e4400` | 23816 |
| appreceipt1-80.png | `42f97fd7aa265d2f10b27751a7e9a10fd3c97734fe97aaf619b5be622b4ba1e6` | 24886 |
| appreceipt5-210.png | `4b9be0d4ed9f3745046110baed028dc552c1ea1c645a942ca716ad4a61c2f92f` | 55324 |
| appreceipt5-58.png | `ea2e712d0631846513aa8cc9fb345aaf9c163ee398b9693738146303376bb445` | 35253 |
| appreceipt5-80.png | `8e4569694b56834037ac26d654708159439c73b89f53a3ed0f6e4ca5cc5789ca` | 36136 |
| modal-refusal-visible-uia.txt | `7ce9fb5fa3e623c250f67229d7296aeb617d1247ecdf3a30d28da5f8ac305956` | 260 |
| modal-refusal-visible.png | `63535a6f2fcb3b0e9ae260e0969ba0e9eb629689b82574388317c1e0bfba4f66` | 133590 |
| receipt-210-r50157706050-p1.xps | `deed465b4bed8cc66cc9eb938d7afc20d4cab20f02fbde06c67ae48327747fc7` | 155389 |
| receipt-210-r50157706050-p10.png | `43bf5de284d71ca8c7d426e0cfab58ba12297d8b1e8dd021dacc65e3524a1955` | 107457 |
| receipt-210-r50157706050-p4.png | `d2d4429a7ef30c135b329bb7ebaaf05fd3d405d0b705689fc97650c3e391ff7d` | 75677 |
| receipt-210-r50157706050-p7.xps | `f0c6aa5dbaf2a85347d9ad47414c37ba3eb20825ad2b5febb1c502b74b30c472` | 160661 |
| receipt-58-r50157706050-p12.png | `0298bfeae8e27edb190d6eae6658af8a0f1f3ade7eb6bda3b5fc623474d3b448` | 52060 |
| receipt-58-r50157706050-p3.xps | `9740edba7cccd7656248b4b5544ed3073bbb4992b4e51d77e37b3e9ba5407714` | 152812 |
| receipt-58-r50157706050-p6.png | `1bea5087e408810e77798e5bd5844acf7be27a8cc1b155856bf35af800e2c292` | 33912 |
| receipt-58-r50157706050-p9.xps | `2ae7eafd6c65bb72edb8ec01b58d989c83bbc8e359acf4dbb536a5e8968634f4` | 157812 |
| receipt-80-r50157706050-p11.png | `31b62998224fc3a0aa3e281e0496f8958e533758120108d80c9e16f40d2097fd` | 55352 |
| receipt-80-r50157706050-p2.xps | `3d5902a82a84c0518128005a7ba87c674871c848fa1f05995d3045ea1092857b` | 152674 |
| receipt-80-r50157706050-p5.png | `7b7302557eb8e74bbe4c6a510afc44276a0d2688d55185dd96c634a897755b1f` | 38097 |
| receipt-80-r50157706050-p8.xps | `8fd02fb6cde1e4a3add12670baa3a947ae4b1df857060df9d3a5734fb93024b3` | 157517 |
| receipt1-210.xps | `deed465b4bed8cc66cc9eb938d7afc20d4cab20f02fbde06c67ae48327747fc7` | 155389 |
| receipt1-58.xps | `9740edba7cccd7656248b4b5544ed3073bbb4992b4e51d77e37b3e9ba5407714` | 152812 |
| receipt1-80.xps | `3d5902a82a84c0518128005a7ba87c674871c848fa1f05995d3045ea1092857b` | 152674 |
| scan-log.txt | `4c7357e0c7bd36ac290dd47a89be5b3ec03578f1cfd3d5c683191e4ed3f944cb` | 347 |
| seed-output-raw.txt | `df62f3ddfe5ccd24914444dc701d0d9d8c8dd799266c335c5d86ee8f7909e449` | 1999 |
| seed-output.txt | `df62f3ddfe5ccd24914444dc701d0d9d8c8dd799266c335c5d86ee8f7909e449` | 1999 |
| snap-prelaunch.txt | `48f9924844ed28c556cd678d699d7126deb99a59939c04af2bcb06a84090009a` | 1852 |
| trial-flow-result.txt | `9b5481f86a400618f0c0eef3e3d73c9bc3a50344722d61e1f0ffc9c8c1fd38a5` | 72187 |
| unclaimed-pictures.txt | `900e602ba8a154436050abc1714b9203eec70efd4529f43f8bc1b341ba97838c` | 354 |
