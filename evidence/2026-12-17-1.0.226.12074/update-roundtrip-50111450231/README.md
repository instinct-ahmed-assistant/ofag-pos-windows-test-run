# update round trip, run 50111450231

The app judged the signed manifest an update, downloaded the payload, matched its sha256 to the manifest, swapped the exe and started the new build. The record holds the app's own answers at each step.

- Run: https://github.com/instinct-ahmed-assistant/ofag-pos-windows-test-run/actions/runs/50111450231
- Harness commit: `7363e33c3bdfdced61e6db761ab7d6d9b9f926e9`
- Build under test: zip sha256 `290a49738f365f36404d9885d34751e023d2213abc9d52d3aa581ea06f4d886b` (64,090,803 bytes), exe sha256 `b014e5bc65c1063dd6813fa6f65ffd4441dd067e7d3138d918a79a6fc8bdf874`, version `1.0.226.12074+ca4a32b1b6e0bd5cdfb8cb06af8d177e38b3d29c`
- Result: **PASSED**

The files below are what the run produced, copied here because a run artifact expires and a proof that exists only in an expiring artifact is not a proof a reader can check.

| file | sha256 | size |
| --- | --- | --- |
| state.json | `8259124a446cb040fdbaa8f1039b3e73f2de27eb02a17a997710b45df841ddf7` | 1119 |
| state.json.cmdresult | `afea4fd3d78808cf0ca9af9ed1afd5a16bd93f413aa7194e69c52ed2f081982d` | 409 |
| update-round-trip.log | `987d28fdc7d4ed1cf85b19d08af5d65cef091f6dec09ad1658641a3f8eee7016` | 2798 |
| urt-01-old-started.png | `52acf6a63ac2d73ac0725fca540b066250417c08960b46568edd86b76126881d` | 73933 |
| urt-02-staged.png | `52acf6a63ac2d73ac0725fca540b066250417c08960b46568edd86b76126881d` | 73933 |
| urt-03-updated-started.png | `2f6f22d3bb5aff12bd58ac77be49ebfe752a3a1f96ad80852f5c3aa9168da63d` | 74137 |
