#!/usr/bin/env bash
#
# Author: Chuck Talk, <chuck@nordheim.online>
# Project: turbomod
# Purpose: Build GPG-signed 64-bit Debian package, CycloneDX SBOMs, and stage
#          the complete Nordheim Online release archive in ~/NOBuilds/.
# Updated: 2026-11-27
#
# Change Comment (2026-11-27, v1.1.3, L-DEB-Packaging / L-Release / CP-SBOM / CP-ChangeComments):
# Added reproducible non-root Debian package builder and ~/NOBuilds release staging
# pipeline adhering to Nordheim Online GPG signing, SHA-512 checksum, and SBOM rules.
#
# Licensed under the GNU General Public License, version 3 or later. See LICENSE.

set -euo pipefail

export PATH="${HOME}/.local/bin:/usr/local/bin:/usr/bin:/bin"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
cd "${SCRIPT_DIR}"

readonly APP_NAME="turbomod"
readonly SIGNING_EMAIL="${DEBEMAIL:-chuck@nordheim.online}"
readonly ARTIFACTS_DIR="${SCRIPT_DIR}/artifacts"
readonly AUDIT_DIR="${SCRIPT_DIR}/Audit"

# Extracts the canonical release version from the turbomod script.
read_version() {
    local parsed
    parsed="$(sed -n 's/^readonly VERSION="\([^"]*\)"$/\1/p' "${SCRIPT_DIR}/turbomod")"
    if [[ -z "${parsed}" ]]; then
        echo "Error: unable to determine VERSION from turbomod." >&2
        exit 1
    fi
    printf '%s\n' "${parsed}"
    return 0
}

# Builds the 64-bit Debian package into artifacts/ without requiring root privileges.
#   $1 = semantic version string (e.g. "1.1.3")
#   $2 = destination .deb file path
build_deb_package() {
    local pkg_version="$1"
    local deb_output="$2"
    local stage_dir
    stage_dir="$(mktemp -d)"

    DESTDIR="${stage_dir}" PREFIX="/usr" "${SCRIPT_DIR}/install.sh" >/dev/null
    install -Dm644 "${SCRIPT_DIR}/LICENSE" "${stage_dir}/usr/share/doc/${APP_NAME}/copyright"
    install -Dm644 "${SCRIPT_DIR}/README.md" "${stage_dir}/usr/share/doc/${APP_NAME}/README.md"

    mkdir -p "${stage_dir}/DEBIAN"
    cat > "${stage_dir}/DEBIAN/control" <<EOF
Package: ${APP_NAME}
Version: ${pkg_version}
Section: utils
Priority: optional
Architecture: amd64
Depends: bash
Maintainer: Chuck Talk <${SIGNING_EMAIL}>
Homepage: https://nordheim.online/turbomod/
Description: Intel Turbo Boost Moderator for Gaming
 Turbomod is a lightweight utility for Linux systems with Intel processors
 running the intel_pstate scaling driver. It allows toggling Intel Turbo Boost
 on and off to maintain steadier frame rates, cooler running temperatures,
 and lower battery consumption during sustained workloads.
EOF

    printf '/etc/systemd/system/turbomod-restore.service\n' > "${stage_dir}/DEBIAN/conffiles"

    cat > "${stage_dir}/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = "configure" ] && command -v systemctl >/dev/null 2>&1; then
    systemctl daemon-reload >/dev/null 2>&1 || true
fi
EOF

    cat > "${stage_dir}/DEBIAN/prerm" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = "remove" ] && command -v systemctl >/dev/null 2>&1; then
    systemctl disable --now turbomod-restore.service >/dev/null 2>&1 || true
fi
EOF

    cat > "${stage_dir}/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = "remove" ] || [ "$1" = "purge" ]; then
    if command -v systemctl >/dev/null 2>&1; then
        systemctl daemon-reload >/dev/null 2>&1 || true
    fi
fi
EOF

    chmod 0755 "${stage_dir}/DEBIAN/postinst" "${stage_dir}/DEBIAN/prerm" "${stage_dir}/DEBIAN/postrm"
    mkdir -p "$(dirname "${deb_output}")"
    dpkg-deb --root-owner-group --build "${stage_dir}" "${deb_output}" >/dev/null
    rm -rf -- "${stage_dir}"
    return 0
}

# Generates workstation-path-sanitized CycloneDX SBOM manifests inside Audit/ (CP-SBOM).
#   $1 = semantic version string
generate_sboms() {
    local pkg_version="$1"
    mkdir -p "${AUDIT_DIR}"
    if ! command -v syft >/dev/null 2>&1; then
        echo "Error: syft is required to generate CycloneDX SBOM manifests." >&2
        exit 1
    fi

    syft scan "dir:${SCRIPT_DIR}" \
        --source-name "${APP_NAME}" \
        --source-version "${pkg_version}" \
        --exclude "./Audit/**" \
        --exclude "./artifacts/**" \
        --exclude "./preso/**" \
        --exclude "./.git/**" \
        --exclude "./.scannerwork/**" \
        --exclude "./docs/guide/node_modules/**" \
        -o "cyclonedx-json=${AUDIT_DIR}/SBOM-Linux.json" \
        -o "syft-table=${AUDIT_DIR}/SBOM-Linux" >/dev/null

    sed -i "s|${SCRIPT_DIR}||g" "${AUDIT_DIR}/SBOM-Linux.json"
    cp -f "${AUDIT_DIR}/SBOM-Linux.json" "${AUDIT_DIR}/sbom.json"
    return 0
}

# Signs the built .deb and checksum files, creates clean source tarballs, and stages
# the complete Nordheim Online release archive under ~/NOBuilds/ (L-Release).
#   $1 = semantic version string
stage_nobuilds_archive() {
    local pkg_version="$1"
    local build_date deb_filename nobuild_dir
    build_date="$(date '+%m-%d-%Y')"
    deb_filename="${APP_NAME}_${pkg_version}_amd64.deb"
    nobuild_dir="${HOME}/NOBuilds/${APP_NAME}-${build_date}-${pkg_version}"

    rm -rf -- "${ARTIFACTS_DIR}" "${nobuild_dir}"
    mkdir -p "${ARTIFACTS_DIR}" "${nobuild_dir}"

    build_deb_package "${pkg_version}" "${ARTIFACTS_DIR}/${deb_filename}"
    GPG_KEY="${SIGNING_EMAIL}" "${SCRIPT_DIR}/release.sh" --sign
    generate_sboms "${pkg_version}"

    cp -f "${ARTIFACTS_DIR}/${deb_filename}" "${nobuild_dir}/${deb_filename}"
    cp -f "${SCRIPT_DIR}/LICENSE" "${nobuild_dir}/LICENSE"
    cp -f "${SCRIPT_DIR}/README.md" "${nobuild_dir}/README.md"
    cp -f "${AUDIT_DIR}/checksums.sha512" "${nobuild_dir}/checksums.sha512"
    cp -f "${AUDIT_DIR}/checksums.sha512.asc" "${nobuild_dir}/checksums.sha512.asc"
    cp -f "${AUDIT_DIR}/SBOM-Linux.json" "${nobuild_dir}/SBOM-Linux.json"
    cp -f "${AUDIT_DIR}/sbom.json" "${nobuild_dir}/sbom.json"

    if [[ -f "${AUDIT_DIR}/security_report.md" ]]; then
        cp -f "${AUDIT_DIR}/security_report.md" "${nobuild_dir}/security_report.md"
    fi
    if [[ -f "${SCRIPT_DIR}/docs/Turbomod_User_Guide.pdf" ]]; then
        cp -f "${SCRIPT_DIR}/docs/Turbomod_User_Guide.pdf" "${nobuild_dir}/Turbomod_User_Guide.pdf"
    fi

    gpg --armor --export "${SIGNING_EMAIL}" > "${nobuild_dir}/chuck_pubkey.asc"
    cp -f "${nobuild_dir}/chuck_pubkey.asc" "${nobuild_dir}/pubkey.asc"
    cp -f "${nobuild_dir}/chuck_pubkey.asc" "${AUDIT_DIR}/pubkey.asc"

    tar --exclude="./.git" \
        --exclude="./Audit" \
        --exclude="./artifacts" \
        --exclude="./preso" \
        --exclude="./.scannerwork" \
        --exclude="./docs/guide/node_modules" \
        -czf "${nobuild_dir}/${APP_NAME}_source.tar.gz" -C "${SCRIPT_DIR}" .
    cp -f "${nobuild_dir}/${APP_NAME}_source.tar.gz" "${nobuild_dir}/${APP_NAME}-${pkg_version}.tar.gz"

    (
        cd "${nobuild_dir}"
        sha512sum "${deb_filename}" > "${deb_filename}.sha512"
        sha256sum "${deb_filename}" > "${deb_filename}.sha256"
        gpg --batch --yes --local-user "${SIGNING_EMAIL}" --armor --detach-sign \
            --output "${deb_filename}.asc" "${deb_filename}"
        gpg --batch --yes --local-user "${SIGNING_EMAIL}" --detach-sign \
            --output "${deb_filename}.sig" "${deb_filename}"
        gpg --batch --yes --local-user "${SIGNING_EMAIL}" --armor --detach-sign \
            --output "${deb_filename}.sha512.asc" "${deb_filename}.sha512"

        mapfile -t sum_targets < <(find . -maxdepth 1 -type f ! -name 'SHA512SUMS' ! -name 'SHA256SUMS' -printf '%f\n' | LC_ALL=C sort)
        sha512sum -- "${sum_targets[@]}" > SHA512SUMS
        sha256sum -- "${sum_targets[@]}" > SHA256SUMS
        sha512sum -c "${deb_filename}.sha512"
        sha512sum -c SHA512SUMS >/dev/null
    )

    echo "Staged signed release archive at: ${nobuild_dir}"
    return 0
}

VERSION_STR="$(read_version)"
readonly VERSION_STR
stage_nobuilds_archive "${VERSION_STR}"
