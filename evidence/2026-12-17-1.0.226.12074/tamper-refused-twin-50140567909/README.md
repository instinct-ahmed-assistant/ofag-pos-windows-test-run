# The updater refusing a package that is not the bytes its manifest names, run 50140567909

This is the refusal, proved - on the twin, not on the shipped bytes, and the difference is spelled out below.

- Run: https://github.com/instinct-ahmed-assistant/ofag-pos-windows-test-run/actions/runs/50140567909
- Harness commit: `eeeb28e` (the run that proved it; the driver that says up front when a build has no channel)
- Build under test: the twin of the shipped commit, version `1.0.226.12071+ca4a32b1b6e0bd5cdfb8cb06af8d177e38b3d29c`, zip sha256 `51ce8da004f0f55b48b29e9946e0663f9bc7a1e00aed48ae496e90b5ad617fb6`
- Tamper fixture: release `l511e-tamper`, whose signed manifest claims version `1.0.999.0+tamper` and names sha256 `290a49738f365f36404d9885d34751e023d2213abc9d52d3aa581ea06f4d886b`, while the package that release actually serves is a real, valid, older build hashing to `f8d5c8907c4d0366386b91ad3e0bcc651f0b42297f055adec8ca39cb0751bf6e`. The version is higher than any build, so the only reason left to refuse is the bytes.
- Result: **PASSED**. The app judged the manifest an update, downloaded the payload, found its hash is not the hash the manifest names, and refused. Its own sentence, as the screen shows it: `الملف الذي نُزّل لا يطابق البيان الموقّع للتحديث، فلم يُثبَّت. النسخة التي تعمل عليها لم تتغيّر.`
- The refusal names the bytes it actually got (`f8d5c890...`), carries no internal code, says nothing was installed, and says the running build did not change. The installed exe was byte-for-byte unchanged afterwards, and the app was still running.

## What this does not prove

The shipped build has no state channel by design, so this proof cannot ask it anything and has never run on the bytes a pharmacy installs. That the shipped updater refuses a wrong package is **not proved** by this run. Closing it needs the updater to write its refusal line to a file in the data folder, which the harness then reads; that is written in the handover and not built.

## The files

| file | sha256 | size |
| --- | --- | --- |
| VERDICT.txt | `22bf9ca3aae5db5ec7b1b2b156d029d7c290d6f1cdd82b4dae698c38d159c946` | 24 |
| tamper-01-app-running.png | `98bbcda880d481c455bf8a59362a6d18c77420707ccc8d523afa1714180c4df1` | 943007 |
| tamper-02-after-stage.png | `98bbcda880d481c455bf8a59362a6d18c77420707ccc8d523afa1714180c4df1` | 943007 |
| tamper-03-app-after-refusal.png | `98bbcda880d481c455bf8a59362a6d18c77420707ccc8d523afa1714180c4df1` | 943007 |
| tamper.log | `1328b8e4b4baa5c776b496da2b2dafea6acc2c02ae9a606d552cef32f921eb9d` | 3767 |
