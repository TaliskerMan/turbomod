# Turbomod 🚀

**Turbomod** (`v1.1.3`, the successor to Daergi) is a lightweight Bash utility for Linux that moderates Intel Turbo Boost. By writing to the Intel P-State driver's `no_turbo` control, Turbomod lets you instantly toggle your CPU's turbo frequencies from the command line.

> **Supported hardware:** Turbomod works only on Intel CPUs using the `intel_pstate` scaling driver. AMD processors and Intel systems running the `acpi-cpufreq` driver are **not** supported — on those systems Turbomod reports that the driver is missing and exits cleanly. Check your active scaling driver with:
>
> ```bash
> cat /sys/devices/system/cpu/cpufreq/policy0/scaling_driver
> ```

<p align="center">
  <a href="https://sonarcloud.io/summary/new_code?id=TaliskerMan_turbomod"><img src="https://sonarcloud.io/api/project_badges/measure?project=TaliskerMan_turbomod&metric=alert_status" alt="Quality Gate Status"></a>
  <a href="https://sonarcloud.io/summary/new_code?id=TaliskerMan_turbomod"><img src="https://sonarcloud.io/api/project_badges/measure?project=TaliskerMan_turbomod&metric=security_rating" alt="Security Rating"></a>
  <a href="https://sonarcloud.io/summary/new_code?id=TaliskerMan_turbomod"><img src="https://sonarcloud.io/api/project_badges/measure?project=TaliskerMan_turbomod&metric=reliability_rating" alt="Reliability Rating"></a>
  <a href="https://sonarcloud.io/summary/new_code?id=TaliskerMan_turbomod"><img src="https://sonarcloud.io/api/project_badges/measure?project=TaliskerMan_turbomod&metric=sqale_rating" alt="Maintainability Rating"></a>
</p>

## Why Turbomod Exists

Daergi was a GUI app for the same job. Keeping it safe meant locking down its privileged helper to avoid a local privilege escalation (LPE) surface. A plain shell script run under `sudo` reaches the same result with far less moving machinery — no setuid binary and no polkit helper to secure — so Turbomod replaced the GUI. The reduced attack surface, not the loss of the GUI, is the point.

Disabling Turbo Boost can help with:

- **Stabilizing framerates** — avoiding sudden frequency spikes and thermal throttling during long gaming sessions.
- **Controlling thermals** — lowering CPU temperatures on laptops and small-form-factor builds.
- **Battery preservation** — capping power draw when burst performance isn't needed.
- **Smoother frametimes** — reducing stutter caused by aggressive turbo ramping under sustained load.

**The trade-off:** with Turbo Boost off, the CPU never runs above its base frequency, so peak and single-threaded performance drop. Some games and tasks will run slower. Results depend on your CPU and cooling; try it and compare.

---

## 🛠️ Installation

### Option 1: Debian / Ubuntu / Pop!_OS `.deb` Package (Recommended)

Download `turbomod_1.1.3_amd64.deb`, `turbomod_1.1.3_amd64.deb.sha512`, `turbomod_1.1.3_amd64.deb.asc`, and `chuck_pubkey.asc` from [GitHub Releases](https://github.com/TaliskerMan/turbomod/releases/latest), verify the SHA-512 checksum and GPG detached signature, and install via `apt`:

```bash
sha512sum -c turbomod_1.1.3_amd64.deb.sha512
gpg --import chuck_pubkey.asc
gpg --verify turbomod_1.1.3_amd64.deb.asc turbomod_1.1.3_amd64.deb
sudo apt install ./turbomod_1.1.3_amd64.deb
```

This installs `/usr/bin/turbomod`, the `man turbomod` manual page, bash tab completion, and the optional (disabled by default) `turbomod-restore.service` systemd unit.

### Option 2: Install from Source (`install.sh`)

If installing from a cloned repository or extracted source tarball, you can optionally verify the signed source manifest first:

```bash
gpg --import Audit/pubkey.asc
gpg --verify Audit/checksums.sha512.asc Audit/checksums.sha512
sha512sum -c Audit/checksums.sha512
sudo ./install.sh
```

By default, `install.sh` installs `turbomod` to `/usr/local/bin`, its man page, bash completion, and the optional `turbomod-restore.service` unit. To install elsewhere, set `PREFIX` (for example `sudo PREFIX=/usr ./install.sh`); the boot unit is rewritten to execute `turbomod` from that path. Remove everything with `sudo ./install.sh --uninstall` (using the same `PREFIX`).

### Option 3: Standalone Script Copy

```bash
chmod +x turbomod
sudo cp turbomod /usr/local/bin/turbomod
```

---

## 🎮 Usage

Turbomod provides three everyday commands — `status`, `enable`, `disable` — plus `restore` for boot persistence, `--help` (`-h`), and `--version` (`-v`).

### Check status
*(Does not require `sudo`)*
```bash
turbomod status
# Output: Turbo Boost is currently ON
```

### Disable Turbo Boost
Lock the CPU to its base clock. Useful for preventing thermal throttling during sustained workloads or gaming.
*(Requires `sudo`)*
```bash
sudo turbomod disable
# Output: Turbo Boost disabled.
```

### Enable Turbo Boost
Restore the CPU's ability to boost above base clock.
*(Requires `sudo`)*
```bash
sudo turbomod enable
# Output: Turbo Boost enabled.
```

After each change, Turbomod reads `no_turbo` back and confirms the new value actually took effect before reporting success.

### Persist across reboots
`sysfs` settings are runtime-only and reset on boot. Add `--persist` to save your choice, then enable the systemd unit once — the saved state is **only** re-applied at boot while the unit is enabled (Turbomod reminds you if it isn't):

```bash
sudo turbomod disable --persist
sudo systemctl enable turbomod-restore.service
```

The saved state lives in `/etc/turbomod/state` and is re-applied at every boot by `turbomod restore`.

Turbomod strictly rejects arguments it doesn't recognise (a mistyped `--persits` is an error, not silently ignored).

> **Note:** Firmware settings (BIOS/UEFI) or other power tools (`TLP`, `power-profiles-daemon`, `thermald`) may also manage Turbo Boost and can override Turbomod. If the setting doesn't stick, check those.

---

## 🔍 How It Works, Security & Diagnostic Logging

Turbomod targets the `no_turbo` parameter exposed by the Intel P-State driver at:

`/sys/devices/system/cpu/intel_pstate/no_turbo`

- Writing `1` disables turbo boosting.
- Writing `0` restores normal P-State boosting.

### Security

Modifying Turbo Boost requires writing to `sysfs`, which is root-only. Turbomod checks `EUID` before any write and, if you're not root, prints how to re-run under `sudo` rather than failing obscurely. Architectural simplicity is the primary security feature: as a plain `sudo`-invoked script, Turbomod introduces no setuid binary and no privileged background daemon.

### Local Diagnostic Logging

To aid troubleshooting without external telemetry, Turbomod writes CR/LF-sanitized, symlink-safe diagnostic entries with `0600` owner-only permissions and automatic 5 MiB rotation (`.1` backup):

- **Privileged (`sudo` / boot unit) runs:** `/var/log/turbomod/turbomod.log`
- **Unprivileged (`status` / CLI) runs:** `${XDG_STATE_HOME:-~/.local/state}/turbomod/turbomod.log`

---

## ⚖️ License & Author

Turbomod is free software, licensed under the **GNU General Public License, version 3 or later** (see [LICENSE](LICENSE)). It comes with no warranty.

Copyright © 2026 Chuck Talk (`chuck@nordheim.online`), Nordheim Online, LLC ([nordheim.online](https://nordheim.online)). The full user guide is [docs/Turbomod_User_Guide.pdf](docs/Turbomod_User_Guide.pdf).
