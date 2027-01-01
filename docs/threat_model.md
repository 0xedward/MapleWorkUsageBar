# Security and privacy note

## Assets

- Maple account session and credentials.
- Maple Work usage, balance, plan, and reset information.
- Integrity of the binary the app executes.

## Trust boundaries

| Boundary | Input | Handling |
| --- | --- | --- |
| Maple Agent installation | Executable selected by the app | Fixed allowlist of two app-bundle paths; executable existence checked with Foundation; before every query `/usr/bin/codesign --verify --strict` checks the pinned requirement for identifier `cloud.opensecret.maple.agent`, Apple anchor, and Maple Team ID `X773Y823TN`; no ownership/permission/ACL validation |
| Child process | `maple-agent usage --json` stdout | No shell, no PATH lookup, fixed arguments, null stdin, sanitized environment, 10 s timeout, 128 KiB stdout cap, stderr discarded |
| Network/API | JSON returned by the CLI | Parsed as untrusted data with `Decodable`; only allowlisted fields are decoded; finite/range checks; display labels stripped of control characters and length-capped; no raw output shown or logged |
| Storage | Refresh interval choice | Only `refreshIntervalSeconds` is stored in UserDefaults. No usage cache, credentials, cookies, analytics, or logs are written by this app |

## Threat model (STRIDE)

- **Spoofing:** A different executable placed on `PATH` is never used. The app launches only the two fixed app-bundle paths. Before each query it runs `/usr/bin/codesign` with a pinned requirement: identifier `cloud.opensecret.maple.agent`, Apple anchor, and certificate leaf/team OU `X773Y823TN`. An unsigned binary or one signed by another team is rejected.
- **Tampering:** The pre-launch signature check rejects an unsigned or other-team executable at rest. After launch, the actual running PID is validated against the same requirement through Security; a mismatch kills it before output is read. Owners, ACLs, symlinks, and hard links are not checked. A process that can write the fixed path can still swap the binary in the tiny gap before launch, but the swapped image is detected and stopped before its output is trusted. Install Maple Agent somewhere protected by macOS file permissions.
- **Repudiation:** No user actions or accounts are recorded. Nothing sensitive is logged.
- **Information disclosure:** The app has no network entitlement or networking code, does not read Maple credential files, does not decode `account`, and shows only generic error messages. No account email, token, stderr, or path is displayed. Usage data lives in memory only; the saved refresh interval is not sensitive.
- **Denial of service:** One refresh runs at a time. Child stdin is closed, output is drained with a hard cap, execution has a timeout, and the timer is a single task at the chosen interval. Manual mode disables that timer.
- **Elevation of privilege:** No privileged helper, install daemon, login item, Apple Events, Accessibility, Screen Recording, or other TCC permission is requested. The app is a user-level menu bar process.

## Process hardening

- `Process.executableURL` and literal arguments only; never `/bin/sh -c` or string-built commands.
- Environment allowlist: `HOME`, `USER`, `LOGNAME`, `TMPDIR`, `LANG`, `LC_ALL`, `TZ`, `__CF_USER_TEXT_ENCODING`.
- Working directory `/`.
- Standard input is the null device.
- stdout is kept only up to the cap; stderr is drained and discarded.
- Exceeding the stdout cap stops the child within one 10 ms supervision slice: `Process.terminate()` sends SIGTERM, then `Process.interrupt()` sends SIGINT, then integer-only `kill(pid, SIGKILL)` after grace periods. It does not wait for the full timeout.
- Timeout uses the same SIGTERM, SIGINT, SIGKILL sequence.
- Team ID verification runs `/usr/bin/codesign --verify --strict --verbose=0 -R=<pinned requirement> <fixed path>` through the same bounded process runner (5 s timeout, 16 KiB stdout cap, stderr discarded, exit code only).
- `--snapshot`, `--selftest`, and all layout-probe instrumentation are behind `#if DEBUG`; release builds compile them out and contain no diagnostic flags.

## Language and framework note

All app and test source is Swift with no Objective-C or third-party packages. Direct C interop is limited to `RunningProcessVerifier.swift` (three Security functions using Swift-managed references and `&` inout values, no unsafe pointers or manual memory) and one integer-only `kill(pid, SIGKILL)` call. Team ID verification delegates static validation to Apple's `/usr/bin/codesign`; that tool, Security, and the other system frameworks contain native code outside this app's control.

## Network statement

The app contains no URLSession, socket, WebKit, analytics, or third-party package code. The only network activity is performed by Maple Agent itself when the official `usage` command runs; the app never makes a model request.

## Data minimization

The decoder declares only:

- plan: `name`, `product_name`
- primary window: `id`, `label`, `used_pct`, `remaining_pct`, `resets_at`
- primary balance: `id`, `used`, `remaining`, `limit`, `unit`, `resets_at`
- top-level `observed_at`

`observed_at` is validated and discarded. `account`, `can_chat`, payment details, subscription details, and all unknown fields are ignored by `Decodable`. No account identifier or email is retained in the model.

## Residual risks

- **Verify-to-exec gap:** A process that replaces the binary between `codesign` and `Process.run()` is detected by the post-launch PID check and killed before output is read, but its code could execute briefly before that check. Fully closing the gap requires a suspended-launch broker or an OS-enforced boundary.
- **Signature only, not file layout:** An unsigned or other-team replacement is rejected, but path ownership, ACLs, symlinks, and hard links are not checked. A genuine Maple-signed binary placed at the fixed path is accepted.
- The app trusts Maple Agent and the official `usage` endpoint for the numbers themselves. Bounded parsing limits display-data damage but cannot independently verify usage values.
- Ad-hoc signing is used for this personal build because no Developer ID is installed. The app is installed locally at a stable path and needs no TCC permissions, so its identity is not used for permission grants.
