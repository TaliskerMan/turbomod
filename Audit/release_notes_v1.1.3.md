## Turbomod v1.1.3 — Official Linux Release

Official signed **64-bit Linux (`.deb` & source)** release of **Turbomod `v1.1.3`**, rolling up all `v1.1.2` SonarQube Cloud and Snyk security/clean-code remediations alongside hardened local diagnostic logging and refreshed documentation.

### Highlights
- **Hardened Local Diagnostic Logging (`CP-Logging`):** Added CR/LF-sanitized, symlink-safe, `0600` owner-only, 5 MiB size-rotated local diagnostic logs (`/var/log/turbomod/turbomod.log` for root runs and `${XDG_STATE_HOME:-~/.local/state}/turbomod/turbomod.log` for unprivileged runs).
- **SonarQube Cloud & Snyk Security Rollup (`v1.1.2`–`v1.1.3`):** Canonical path-traversal containment and linear-time `O(n)` guide parsers (`jssecurity:S8707`), defensive Bash `[[ ... ]]` conditionals and explicit `case` defaults (`shell:S7688`, `shell:S131`), SHA-pinned CI workflow, and CycloneDX 1.7 SBOMs (`0` SonarQube issues, `0` Snyk issues, `0` Grype CVEs).
- **Expanded BATS Verification (`21 / 21` Passing):** Non-root isolated unit tests covering CLI dispatch, `EUID` guards, `no_turbo` write-back verification, `--persist` / `restore` state handling, `install.sh` `PREFIX` validation, and symlink/log-injection defenses.
- **Refreshed Documentation & PDF Manual:** Updated `README.md`, `man turbomod`, and `Turbomod_User_Guide.pdf` (`v1.1.3`).

### Verify & Install (Debian / Ubuntu / Pop!_OS `amd64`)

```bash
sha512sum -c turbomod_1.1.3_amd64.deb.sha512
gpg --import chuck_pubkey.asc
gpg --verify turbomod_1.1.3_amd64.deb.asc turbomod_1.1.3_amd64.deb
sudo apt install ./turbomod_1.1.3_amd64.deb
```
