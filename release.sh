#!/usr/bin/env bash
#
# Author: Chuck Talk, <chuck@nordheim.online>
# Project: turbomod
# Purpose: Produce release artifacts (checksums.sha512 and detached GPG signature).
# Updated: 2026-11-27
#
# Change Comment (2026-11-27, v1.1.3, CP-Comments / L-DEB-Packaging / CP-ChangeComments):
# Refactored checksum and GPG signing steps into documented functions and defaulted
# GPG_KEY to chuck@nordheim.online when --sign is requested.
#
# Usage:
#   ./release.sh                  # generate checksums.sha512
#   ./release.sh --sign           # also create a detached GPG signature
#   GPG_KEY=you@example.com ./release.sh --sign
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
cd "${SCRIPT_DIR}"

readonly OUT_DIR="Audit"
readonly CHECKSUMS="${OUT_DIR}/checksums.sha512"
readonly DEFAULT_SIGNING_KEY="chuck@nordheim.online"

# Files that constitute a source release. Add to this list as the project grows.
readonly FILES=(
    "turbomod"
    "install.sh"
    "packaging/turbomod.1"
    "packaging/turbomod.bash-completion"
    "packaging/turbomod-restore.service"
)

# Generates SHA-512 checksums for all tracked source release files into Audit/.
generate_checksums() {
    mkdir -p "${OUT_DIR}"
    echo "Generating ${CHECKSUMS} ..."
    if command -v sha512sum >/dev/null 2>&1; then
        sha512sum -- "${FILES[@]}" > "${CHECKSUMS}"
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 512 -- "${FILES[@]}" > "${CHECKSUMS}"
    else
        echo "Error: no sha512sum or shasum available." >&2
        exit 1
    fi
    echo "Wrote $(wc -l < "${CHECKSUMS}") checksums."
    return 0
}

# Produces an armored GPG detached signature for Audit/checksums.sha512.
sign_checksums() {
    local signing_key="${GPG_KEY:-${DEFAULT_SIGNING_KEY}}"
    if ! command -v gpg >/dev/null 2>&1; then
        echo "Error: gpg not found; cannot sign." >&2
        exit 1
    fi
    echo "Creating detached signature ${CHECKSUMS}.asc with ${signing_key} ..."
    gpg --batch --yes --local-user "${signing_key}" --armor --detach-sign \
        --output "${CHECKSUMS}.asc" "${CHECKSUMS}"
    echo "Signed. Verify with: gpg --verify ${CHECKSUMS}.asc ${CHECKSUMS}"
    return 0
}

generate_checksums

if [[ "${1:-}" == "--sign" ]]; then
    sign_checksums
else
    echo "Skipping GPG signature (run with --sign to produce checksums.sha512.asc)."
fi
