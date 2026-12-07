**تحميل البرنامج (أحدث نسخة نجحت في التشغيل الآلي):**
https://github.com/instinct-ahmed-assistant/ofag-pos-windows-test-run/releases/latest

رابط تحميل مباشر ثابت:
https://github.com/instinct-ahmed-assistant/ofag-pos-windows-test-run/releases/latest/download/POS-TRIAL-win-x64.zip

---

# POS l172 native Windows probe

Manual workflow only (workflow_dispatch). Runs the TRIAL build of a pharmacy POS on a GitHub-hosted Windows runner against a synthetic database it creates itself. No customer data, no secrets, no payment. Screenshots and logs are uploaded as a one-day artifact.

Contents: the TRIAL candidate zip (pinned by sha256 in the workflow pre-flight and in the driver), the UI-automation driver scripts, the seed and snapshot helper exes (sha256-pinned by the driver), and synthetic import fixtures. No application source is in this repository.

## What this repository may contain

Harness only: workflow files, the UI-automation driver scripts, the sha256 pins, and the TRIAL binary as a release asset. No application source, no `src/` tree and no `candidates/` directory, ever.

`tools/identity-guard/scan.py` runs on every push. It reads every blob reachable from every ref in both encodings and fails the run if any of them carries one of the values on its hashed blocklist, or if any commit in the history carries a path under `candidates/` or `src/`. The blocklist holds sha256 hashes only, so the file reveals nothing about the values it protects. Exit code 2 means nothing was scanned, which is not a pass.
