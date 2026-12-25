#!/usr/bin/env bash
# ============================================================================
# Sliplight 1.0.0 - iOS IPA builder (MUST run on macOS with Xcode installed).
#
# Turns the Unity-exported Xcode project (Builds/iOS/Unity-iPhone.xcodeproj)
# into an IPA under dist/:
#
#   MODE=unsigned (default)  -> dist/Sliplight-<ver>+<build>-unsigned.ipa
#                               No Apple account / certificate needed. Intended
#                               for third-party signing services (re-signed later).
#   MODE=signed              -> dist/Sliplight-<ver>+<build>-<sign-method>.ipa
#                               xcodebuild archive + -exportArchive, manual
#                               signing via TEAM_ID / SIGNING_IDENTITY /
#                               PROFILE_SPECIFIER (or PROFILE_UUID).
#
# Environment variables (all optional unless noted):
#   XCODE_PROJECT      Xcode project path, relative to repo root.
#                      Default: Builds/iOS/Unity-iPhone.xcodeproj
#   IOS_XCODE_DIR      Override the directory containing the .xcodeproj
#                      (relative to repo root, or absolute). The project file
#                      name is taken from XCODE_PROJECT (its basename).
#   SCHEME             Default: Unity-iPhone
#   CONFIGURATION      Default: Release
#   MODE               unsigned | signed              (default: unsigned)
#   SIGN_METHOD        development | ad-hoc | app-store-connect | enterprise
#                      ("app-store" is accepted as alias of app-store-connect)
#                      Default: ad-hoc   (only used when MODE=signed)
#   TEAM_ID            Apple Team ID (10 chars)       (required when MODE=signed)
#   SIGNING_IDENTITY   e.g. "Apple Distribution" or "iPhone Distribution: ..."
#                                                     (required when MODE=signed)
#   PROFILE_SPECIFIER  Provisioning profile name      (required when MODE=signed)
#   PROFILE_UUID       ...or profile UUID; either one satisfies the check.
#   BUNDLE_ID          Default: com.sliplight.racing  (must match the profile)
#   OUT_DIR            Output dir, relative to repo root or absolute.
#                      Default: dist
#   VERSION            Override CFBundleShortVersionString
#                      (default: read from <xcode dir>/Info.plist)
#   BUILD_NUMBER       Override CFBundleVersion
#                      (default: read from <xcode dir>/Info.plist)
#   ARTIFACT_PREFIX    Default: Sliplight
#   WORK_DIR           Temp/build dir. Default: fresh mktemp dir under $TMPDIR
#   KEEP_WORK_DIR      1 = keep the default temp dir after exit (debugging)
#
# Examples:
#   bash tools/ios/build_ipa.sh
#   IOS_XCODE_DIR=../Builds/iOS bash tools/ios/build_ipa.sh
#   MODE=signed SIGN_METHOD=ad-hoc TEAM_ID=ABCDE12345 \
#     SIGNING_IDENTITY="Apple Distribution" \
#     PROFILE_SPECIFIER="Sliplight AdHoc com.sliplight.racing" \
#     bash tools/ios/build_ipa.sh
#
# Exit code 0 only when an IPA was produced and the self-check passed.
# This script never reports success for a missing or empty artifact.
# Compatibility: bash 3.2+ (macOS /bin/bash), no bash-4-only features.
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

log()  { printf '[build_ipa] %s\n' "$*"; }
warn() { printf '[build_ipa][WARN] %s\n' "$*" >&2; }
die()  { printf '[build_ipa][ERROR] %s\n' "$*" >&2; exit 1; }

on_err() {
  local rc=$?
  printf '[build_ipa][ERROR] command failed (exit %s) at line %s: %s\n' \
    "$rc" "${BASH_LINENO[0]:-?}" "${BASH_COMMAND:-?}" >&2
  exit "$rc"
}
trap on_err ERR

# ---------------------------------------------------------------------------
# Settings
# ---------------------------------------------------------------------------
MODE="${MODE:-unsigned}"
SCHEME="${SCHEME:-Unity-iPhone}"
CONFIGURATION="${CONFIGURATION:-Release}"
SIGN_METHOD="${SIGN_METHOD:-ad-hoc}"
BUNDLE_ID="${BUNDLE_ID:-com.sliplight.racing}"
ARTIFACT_PREFIX="${ARTIFACT_PREFIX:-Sliplight}"
DEFAULT_XCODE_PROJECT="Builds/iOS/Unity-iPhone.xcodeproj"

case "${MODE}" in
  unsigned|signed) ;;
  *) die "MODE must be 'unsigned' or 'signed' (got '${MODE}')" ;;
esac

if [[ "${MODE}" == "signed" ]]; then
  case "${SIGN_METHOD}" in
    app-store) SIGN_METHOD="app-store-connect" ;;
  esac
  case "${SIGN_METHOD}" in
    development|ad-hoc|app-store-connect|enterprise) ;;
    *) die "SIGN_METHOD must be one of: development, ad-hoc, app-store-connect, enterprise (got '${SIGN_METHOD}')" ;;
  esac
fi

abs_from_repo() {
  case "$1" in
    /*|[A-Za-z]:/*|[A-Za-z]:\\*) printf '%s' "$1" ;;
    *)  printf '%s/%s' "${REPO_ROOT}" "$1" ;;
  esac
}

OUT_DIR="${OUT_DIR:-dist}"
OUT_DIR="$(abs_from_repo "${OUT_DIR}")"

# ---------------------------------------------------------------------------
# Host checks (keep this script honest: it only runs on macOS + Xcode)
# ---------------------------------------------------------------------------
if [[ "$(uname -s)" != "Darwin" ]]; then
  die "this script requires macOS with Xcode (detected '$(uname -s)'). Run it on a Mac, a cloud Mac runner (see .github/workflows/ios-ipa.yml or codemagic.yaml), or upload the Xcode project and run the IPA build there."
fi
command -v xcodebuild >/dev/null 2>&1 || die "xcodebuild not found. Install Xcode (and run 'xcodebuild -runFirstLaunch' / accept the license) on this Mac."
command -v unzip >/dev/null 2>&1 || die "unzip not found (it ships with macOS; check PATH)."
command -v zip >/dev/null 2>&1 || die "zip not found (it ships with macOS; check PATH)."

log "host: $(sw_vers -productVersion 2>/dev/null || echo '?') ($(uname -m))"
log "xcodebuild: $(xcodebuild -version 2>/dev/null | tr '\n' ' ')"

# ---------------------------------------------------------------------------
# Work dir + cleanup
# ---------------------------------------------------------------------------
CLEANUP_WORK_DIR=0
if [[ -z "${WORK_DIR:-}" ]]; then
  WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/sliplight-ipa.XXXXXX")"
  CLEANUP_WORK_DIR=1
fi
mkdir -p "${WORK_DIR}"

cleanup() {
  local rc=$?
  if [[ "${CLEANUP_WORK_DIR}" == "1" && "${KEEP_WORK_DIR:-0}" != "1" ]]; then
    rm -rf "${WORK_DIR}" || true
  fi
  exit "$rc"
}
trap cleanup EXIT

# ---------------------------------------------------------------------------
# Locate the Xcode project
# ---------------------------------------------------------------------------
PROJECT_NAME="$(basename "${XCODE_PROJECT:-${DEFAULT_XCODE_PROJECT}}")"
if [[ -n "${IOS_XCODE_DIR:-}" ]]; then
  XCODE_DIR="$(abs_from_repo "${IOS_XCODE_DIR}")"
  XCODE_PROJECT_PATH="${XCODE_DIR}/${PROJECT_NAME}"
else
  if [[ -n "${XCODE_PROJECT:-}" ]]; then
    XCODE_PROJECT_PATH="$(abs_from_repo "${XCODE_PROJECT}")"
  else
    XCODE_PROJECT_PATH="${REPO_ROOT}/${DEFAULT_XCODE_PROJECT}"
  fi
fi

if [[ ! -d "${XCODE_PROJECT_PATH}" ]]; then
  # Local Windows workspace layout: <workspace>/Sliplight.Unity + <workspace>/Builds
  FALLBACK_PROJECT="${REPO_ROOT}/../Builds/iOS/${PROJECT_NAME}"
  if [[ -d "${FALLBACK_PROJECT}" ]]; then
    log "project not found at '${XCODE_PROJECT_PATH}', using sibling build output '${FALLBACK_PROJECT}'"
    XCODE_PROJECT_PATH="${FALLBACK_PROJECT}"
  else
    die "Xcode project not found. Looked at:
  - ${XCODE_PROJECT_PATH}
  - ${FALLBACK_PROJECT}
Export it first (Windows Unity with iOS Build Support):
  \"C:/UnityEditors/6000.7.0f1/Editor/Unity.exe\" -batchmode -nographics -quit -projectPath \"${REPO_ROOT}\" -buildTarget iOS -executeMethod Sliplight.EditorTools.SliplightBuild.ExportIos
Then unzip/clone Builds/iOS next to this repo (or pass IOS_XCODE_DIR=/abs/path/to/iOS)."
  fi
fi

PROJECT_DIR="$(cd "$(dirname "${XCODE_PROJECT_PATH}")" && pwd)"
XCODE_PROJECT_PATH="${PROJECT_DIR}/$(basename "${XCODE_PROJECT_PATH}")"
[[ -f "${XCODE_PROJECT_PATH}/project.pbxproj" ]] || die "'${XCODE_PROJECT_PATH}' does not look like an Xcode project (missing project.pbxproj)."
SRC_INFO_PLIST="${PROJECT_DIR}/Info.plist"
[[ -f "${SRC_INFO_PLIST}" ]] || die "Info.plist not found at '${SRC_INFO_PLIST}' (expected next to the .xcodeproj)."

# Unity exported on Windows writes a broken Info.plist: UTF-8 BOM, CRLF line endings and an
# empty internal DTD subset in the DOCTYPE ("...PropertyList-1.0.dtd"[]>", illegal in XML).
# Python/plistlib may tolerate it but Apple's CFPropertyList / PlistBuddy / Xcode do not:
#   PlistBuddy: Encountered unexpected character [ on line 2 while parsing DTD
#   xcodebuild: error: unable to read property list from file: .../Info.plist
#               (SWBUtil.PropertyListConversionError error 2)
# -> normalize the plist in place before anything reads it.
normalize_plist() {
  local file="$1" tmp="${WORK_DIR}/Info.plist.normalized"
  perl -0777 -pe 's/^\xEF\xBB\xBF//; s/\r\n/\n/g; s/(<!DOCTYPE\s+plist[^>]*?)\[\]>/$1>/s' "${file}" > "${tmp}"
  if ! cmp -s "${file}" "${tmp}"; then
    cp "${tmp}" "${file}"
    log "normalized BOM/CRLF in ${file}"
  fi
  rm -f "${tmp}"
  if command -v plutil >/dev/null 2>&1; then
    plutil -lint "${file}" >/dev/null || die "Info.plist is not a valid property list after normalization: ${file}"
  fi
}
normalize_plist "${SRC_INFO_PLIST}"

log "repo root:      ${REPO_ROOT}"
log "xcode project:  ${XCODE_PROJECT_PATH}"
log "scheme:         ${SCHEME}"
log "configuration:  ${CONFIGURATION}"
if [[ "${MODE}" == "signed" ]]; then
  log "mode:           signed (SIGN_METHOD=${SIGN_METHOD})"
else
  log "mode:           unsigned"
fi
log "work dir:       ${WORK_DIR}"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
plist_get() {
  # plist_get <plist file> <key>  -> value or empty string
  local file="$1" key="$2" value=""
  if [[ -x /usr/libexec/PlistBuddy ]]; then
    value="$(/usr/libexec/PlistBuddy -c "Print :${key}" "${file}" 2>/dev/null || true)"
  fi
  if [[ -z "${value}" ]] && command -v plutil >/dev/null 2>&1; then
    value="$(plutil -extract "${key}" raw -o - "${file}" 2>/dev/null || true)"
  fi
  printf '%s' "${value}"
}

sha256_of() {
  # sha256_of <file> -> hex digest
  # ("sub(/^\\/") strips the escape prefix GNU coreutils adds for exotic paths)
  local file="$1"
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "${file}" | awk '{ h=$1; sub(/^\\/, "", h); print h; exit }'
  elif command -v sha256sum >/dev/null 2>&1; then
    sha256sum "${file}" | awk '{ h=$1; sub(/^\\/, "", h); print h; exit }'
  else
    die "neither shasum nor sha256sum is available to hash ${file}"
  fi
}

write_sha256_file() {
  # write_sha256_file <file> <file.sha256> -> prints the hex digest
  local file="$1" out="$2" digest
  digest="$(sha256_of "${file}")"
  printf '%s  %s\n' "${digest}" "$(basename "${file}")" > "${out}"
  printf '%s' "${digest}"
}

ipa_entries() {
  # ipa_entries <ipa> -> one archive entry name per line
  local ipa="$1"
  if unzip -Z1 "${ipa}" >/dev/null 2>&1; then
    unzip -Z1 "${ipa}"
  else
    # Fallback for unzip builds without zipinfo mode: parse "unzip -l" rows.
    unzip -l "${ipa}" | awk '
      NR > 3 { rows[NR] = $0 }
      END {
        for (i = 4; i <= NR - 2; i++) {
          line = rows[i]
          sub(/^[ ]*[0-9]+[ ]+[0-9-]+[ ]+[0-9:]+[ ]+/, "", line)
          print line
        }
      }'
  fi
}

verify_ipa() {
  # verify_ipa <ipa> <app name e.g. Sliplight.app> <executable name>
  local ipa="$1" app_name="$2" exec_name="$3"
  local listing entry_count missing=0

  [[ -s "${ipa}" ]] || die "IPA is missing or empty: ${ipa}"
  listing="$(ipa_entries "${ipa}")" || die "cannot list IPA contents: ${ipa}"
  entry_count="$(printf '%s\n' "${listing}" | grep -c . || true)"
  log "IPA self-check: ${entry_count} entries, app bundle '${app_name}', executable '${exec_name}'"

  has_entry() {
    printf '%s\n' "${listing}" | grep -Fxq "$1"
  }

  if has_entry "Payload/${app_name}/Info.plist"; then
    log "  [ok] Payload/${app_name}/Info.plist"
  else
    warn "  [missing] Payload/${app_name}/Info.plist"
    missing=1
  fi

  if has_entry "Payload/${app_name}/${exec_name}"; then
    log "  [ok] Payload/${app_name}/${exec_name}"
  else
    warn "  [missing] Payload/${app_name}/${exec_name}"
    missing=1
  fi

  local lic_entry="Payload/${app_name}/Data/Raw/Licenses/Licenses.txt"
  if has_entry "${lic_entry}"; then
    log "  [ok] ${lic_entry}"
  else
    warn "  [missing] ${lic_entry} (expected from Assets/StreamingAssets/Licenses)"
    warn "  license-like entries actually found in the IPA:"
    printf '%s\n' "${listing}" | grep -i 'licen' | head -n 20 || warn "    (none matched 'licen')"
    warn "  -> check Assets/StreamingAssets/Licenses and re-export the Unity iOS project."
    # Not fatal: the game still runs; the license text must be present before shipping.
  fi

  # Top-level sanity: everything should live under Payload/<name>.app/
  local outside
  outside="$(printf '%s\n' "${listing}" | grep -v -e "^Payload/$" -e "^Payload/${app_name}/" | head -n 5 || true)"
  if [[ -n "${outside}" ]]; then
    warn "  entries outside Payload/${app_name}/ (first 5):"
    printf '%s\n' "${outside}" | sed 's/^/    /' >&2
  fi

  if [[ "${missing}" != "0" ]]; then
    die "IPA self-check failed for ${ipa}: required bundle entries are missing."
  fi
}

report_artifact() {
  # report_artifact <ipa> -> writes .sha256, prints size + digest
  local ipa="$1" digest size_bytes
  digest="$(write_sha256_file "${ipa}" "${ipa}.sha256")"
  size_bytes="$(wc -c < "${ipa}" | tr -d '[:space:]')"
  log "artifact: ${ipa}"
  log "  size:   ${size_bytes} bytes ($(du -h "${ipa}" | awk '{print $1}'))"
  log "  sha256: ${digest}"
  log "  digest file: ${ipa}.sha256"
  printf '\nARTIFACT_IPA=%s\nARTIFACT_SHA256=%s\n' "${ipa}" "${ipa}.sha256"
}

pick_single_app() {
  # pick_single_app <products dir> -> prints the .app path (matches BUNDLE_ID when ambiguous)
  local products="$1"
  local apps path candidate_bid chosen="" app_count=0
  apps=()
  # Note: no -print0 / read -d here on purpose (macOS ships bash 3.2);
  # Xcode product paths used here never contain newlines.
  while IFS= read -r path; do
    if [[ -n "${path}" ]]; then
      apps+=("${path}")
      app_count=$((app_count + 1))
    fi
  done < <(find "${products}" -maxdepth 1 -type d -name '*.app' 2>/dev/null | sort)

  (( app_count > 0 )) || die "no .app product found under '${products}'. The xcodebuild step above must have failed; see its output."
  if (( app_count == 1 )); then
    printf '%s' "${apps[0]}"
    return 0
  fi
  for path in "${apps[@]}"; do
    candidate_bid="$(plist_get "${path}/Info.plist" CFBundleIdentifier)"
    if [[ "${candidate_bid}" == "${BUNDLE_ID}" ]]; then
      chosen="${path}"
      break
    fi
  done
  if [[ -z "${chosen}" ]]; then
    die "multiple .app products found under '${products}' and none has CFBundleIdentifier='${BUNDLE_ID}': ${apps[*]}"
  fi
  printf '%s' "${chosen}"
}

# ---------------------------------------------------------------------------
# Version / build number (read from the exported Info.plist unless overridden)
# ---------------------------------------------------------------------------
APP_VERSION="${VERSION:-$(plist_get "${SRC_INFO_PLIST}" CFBundleShortVersionString)}"
if [[ -z "${APP_VERSION}" ]]; then
  APP_VERSION="$(sed -n '/CFBundleShortVersionString/{n;s/.*<string>\(.*\)<\/string>.*/\1/p;}' "${SRC_INFO_PLIST}" | head -n 1)"
fi
APP_BUILD="${BUILD_NUMBER:-$(plist_get "${SRC_INFO_PLIST}" CFBundleVersion)}"
if [[ -z "${APP_BUILD}" ]]; then
  APP_BUILD="$(sed -n '/CFBundleVersion/{n;s/.*<string>\(.*\)<\/string>.*/\1/p;}' "${SRC_INFO_PLIST}" | head -n 1)"
fi
[[ -n "${APP_VERSION}" ]] || die "cannot read CFBundleShortVersionString from '${SRC_INFO_PLIST}' (set VERSION=1.0.0 manually)."
[[ -n "${APP_BUILD}" ]] || die "cannot read CFBundleVersion from '${SRC_INFO_PLIST}' (set BUILD_NUMBER=1 manually)."
log "app version: ${APP_VERSION} (build ${APP_BUILD}) from ${SRC_INFO_PLIST}"

mkdir -p "${OUT_DIR}"

# ===========================================================================
# MODE=unsigned : compile without any code signing, wrap Payload/ into an IPA
# ===========================================================================
build_unsigned() {
  local derived="${WORK_DIR}/DerivedData"
  local products="${derived}/Build/Products/${CONFIGURATION}-iphoneos"

  log "xcodebuild build (unsigned, CODE_SIGNING_ALLOWED=NO) ..."
  xcodebuild \
    -project "${XCODE_PROJECT_PATH}" \
    -scheme "${SCHEME}" \
    -configuration "${CONFIGURATION}" \
    -sdk iphoneos \
    -derivedDataPath "${derived}" \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGN_IDENTITY="" \
    CODE_SIGN_ENTITLEMENTS="" \
    DEVELOPMENT_TEAM="" \
    build

  local app_path app_name exec_name built_bid built_ver built_build archs
  app_path="$(pick_single_app "${products}")"
  app_name="$(basename "${app_path}")"
  built_bid="$(plist_get "${app_path}/Info.plist" CFBundleIdentifier)"
  exec_name="$(plist_get "${app_path}/Info.plist" CFBundleExecutable)"
  built_ver="$(plist_get "${app_path}/Info.plist" CFBundleShortVersionString)"
  built_build="$(plist_get "${app_path}/Info.plist" CFBundleVersion)"
  [[ -n "${exec_name}" ]] || exec_name="${app_name%.app}"

  log "built app: ${app_path}"
  log "built Info.plist: CFBundleIdentifier=${built_bid:-?} CFBundleShortVersionString=${built_ver:-?} CFBundleVersion=${built_build:-?} CFBundleExecutable=${exec_name}"
  [[ -f "${app_path}/${exec_name}" ]] || die "executable '${exec_name}' not found inside '${app_path}'"
  [[ -n "${built_bid}" && "${built_bid}" != *'$('* ]] || warn "CFBundleIdentifier in the built app looks unresolved ('${built_bid}')."

  if command -v lipo >/dev/null 2>&1; then
    archs="$(lipo -archs "${app_path}/${exec_name}" 2>/dev/null || true)"
    log "built architectures: ${archs:-unknown}"
    if [[ "${archs}" != *arm64* ]]; then
      warn "built executable does not report arm64 (lipo -archs='${archs}'); it will not install on a real iPhone."
    fi
  fi

  # Wrap: Payload/<App>.app -> zip (-y keeps framework symlinks as symlinks)
  local stage="${WORK_DIR}/ipa-stage"
  rm -rf "${stage}"
  mkdir -p "${stage}/Payload"
  cp -R "${app_path}" "${stage}/Payload/"

  local ipa="${OUT_DIR}/${ARTIFACT_PREFIX}-${APP_VERSION}+${APP_BUILD}-unsigned.ipa"
  rm -f "${ipa}" "${ipa}.sha256"
  log "packing ${ipa} ..."
  ( cd "${stage}" && zip -q -r -y "${ipa}" Payload )

  verify_ipa "${ipa}" "${app_name}" "${exec_name}"
  report_artifact "${ipa}"

  warn "unsigned IPA: no code signature was applied. It cannot be installed on a device as-is;"
  warn "re-sign it first with a third-party signing service (or rebuild with MODE=signed)."
}

# ===========================================================================
# MODE=signed : archive with manual signing, export via ExportOptions.plist
# ===========================================================================
build_signed() {
  local team_id="${TEAM_ID:-}"
  local identity="${SIGNING_IDENTITY:-}"
  local profile_spec="${PROFILE_SPECIFIER:-}"
  local profile_uuid="${PROFILE_UUID:-}"
  local missing=""

  [[ -n "${team_id}" ]] || missing="${missing} TEAM_ID"
  [[ -n "${identity}" ]] || missing="${missing} SIGNING_IDENTITY"
  [[ -n "${profile_spec}" || -n "${profile_uuid}" ]] || missing="${missing} PROFILE_SPECIFIER(or PROFILE_UUID)"
  if [[ -n "${missing}" ]]; then
    die "MODE=signed requires environment variables:${missing}
  TEAM_ID            Apple Team ID, 10 characters (e.g. ABCDE12345)
  SIGNING_IDENTITY   certificate name, e.g. 'Apple Distribution' or 'iPhone Distribution: Your Name (ABCDE12345)'
  PROFILE_SPECIFIER  provisioning profile name (or set PROFILE_UUID instead)
  The profile must match bundle id '${BUNDLE_ID}' and the export method '${SIGN_METHOD}'."
  fi

  local profile_specifier="${profile_spec:-${profile_uuid}}"
  [[ "${team_id}" =~ ^[A-Za-z0-9]{10}$ ]] || warn "TEAM_ID '${team_id}' does not look like a 10-character Apple Team ID; continuing anyway."
  if [[ "${identity}" == *"iPhone Developer"* ]]; then
    warn "SIGNING_IDENTITY '${identity}' looks like a legacy development identity; for ad-hoc/app-store/enterprise use 'Apple Distribution' or 'iPhone Distribution'."
  fi

  local archive_path="${WORK_DIR}/archive/Sliplight.xcarchive"
  mkdir -p "$(dirname "${archive_path}")"

  log "xcodebuild archive (manual signing, TEAM_ID=${team_id}) ..."
  xcodebuild \
    -project "${XCODE_PROJECT_PATH}" \
    -scheme "${SCHEME}" \
    -configuration "${CONFIGURATION}" \
    -destination "generic/platform=iOS" \
    -archivePath "${archive_path}" \
    DEVELOPMENT_TEAM="${team_id}" \
    CODE_SIGN_STYLE=Manual \
    CODE_SIGN_IDENTITY="${identity}" \
    PROVISIONING_PROFILE_SPECIFIER="${profile_specifier}" \
    archive

  [[ -d "${archive_path}" ]] || die "xcodebuild archive did not produce '${archive_path}'."
  log "archive: ${archive_path}"

  # Locate the archived .app (name is taken from the project, not hardcoded)
  local arch_app="" line
  if [[ -d "${archive_path}/Products/Applications" ]]; then
    while IFS= read -r line; do
      arch_app="${line}"
      break
    done < <(find "${archive_path}/Products/Applications" -maxdepth 1 -type d -name '*.app' | sort)
  fi
  [[ -n "${arch_app}" ]] || die "no .app found inside '${archive_path}/Products/Applications'."
  local arch_app_name; arch_app_name="$(basename "${arch_app}")"
  local arch_exec; arch_exec="$(plist_get "${arch_app}/Info.plist" CFBundleExecutable)"
  [[ -n "${arch_exec}" ]] || arch_exec="${arch_app_name%.app}"
  log "archived app: ${arch_app} (executable '${arch_exec}')"

  if command -v codesign >/dev/null 2>&1; then
    log "codesign summary for the archived app:"
    codesign -dvvv "${arch_app}" 2>&1 | grep -E '^(Identifier|Format|Signature|Authority|TeamIdentifier|Timestamp)=' | sed 's/^/  /' || true
    if codesign --verify --deep --strict "${arch_app}" >/dev/null 2>&1; then
      log "  codesign --verify --deep --strict: OK"
    else
      warn "  codesign --verify --deep --strict reported a problem; the archive signature may be incomplete."
    fi
  fi

  # --- ExportOptions.plist (written with PlistBuddy, no XML escaping issues) ---
  local pb="/usr/libexec/PlistBuddy"
  [[ -x "${pb}" ]] || die "PlistBuddy not found at ${pb}; cannot build ExportOptions.plist."
  local export_opts="${WORK_DIR}/ExportOptions.plist"
  rm -f "${export_opts}"
  "${pb}" -c "Add :method string ${SIGN_METHOD}" "${export_opts}" >/dev/null
  "${pb}" -c "Add :teamID string ${team_id}" "${export_opts}" >/dev/null
  "${pb}" -c "Add :signingStyle string Manual" "${export_opts}" >/dev/null
  "${pb}" -c "Add :signingCertificate string ${identity}" "${export_opts}" >/dev/null
  "${pb}" -c "Add :provisioningProfiles dict" "${export_opts}" >/dev/null
  "${pb}" -c "Add :provisioningProfiles:${BUNDLE_ID} string ${profile_specifier}" "${export_opts}" >/dev/null
  "${pb}" -c "Add :compileBitcode bool false" "${export_opts}" >/dev/null
  "${pb}" -c "Add :stripSwiftSymbols bool false" "${export_opts}" >/dev/null
  "${pb}" -c "Add :destination string export" "${export_opts}" >/dev/null
  if [[ "${SIGN_METHOD}" == "app-store-connect" ]]; then
    "${pb}" -c "Add :uploadSymbols bool false" "${export_opts}" >/dev/null
    "${pb}" -c "Add :manageAppVersionAndBuildNumber bool false" "${export_opts}" >/dev/null
  fi
  [[ -s "${export_opts}" ]] || die "failed to write ${export_opts}."
  log "ExportOptions.plist:"
  sed 's/^/  /' "${export_opts}" >&2

  local export_dir="${WORK_DIR}/export"
  rm -rf "${export_dir}"
  mkdir -p "${export_dir}"

  log "xcodebuild -exportArchive (method=${SIGN_METHOD}) ..."
  xcodebuild \
    -exportArchive \
    -archivePath "${archive_path}" \
    -exportOptionsPlist "${export_opts}" \
    -exportPath "${export_dir}"

  local ipa_src="" path ipa_count=0
  while IFS= read -r path; do
    if [[ -n "${path}" ]]; then
      ipa_count=$((ipa_count + 1))
      if [[ -z "${ipa_src}" ]]; then
        ipa_src="${path}"
      fi
    fi
  done < <(find "${export_dir}" -maxdepth 1 -type f -name '*.ipa' 2>/dev/null | sort)
  (( ipa_count > 0 )) || die "xcodebuild -exportArchive produced no .ipa in '${export_dir}'. Exported files: $(ls -A "${export_dir}" 2>/dev/null | tr '\n' ' ')"
  if (( ipa_count > 1 )); then
    warn "multiple .ipa files exported (${ipa_count}); using ${ipa_src}"
  fi

  local ipa="${OUT_DIR}/${ARTIFACT_PREFIX}-${APP_VERSION}+${APP_BUILD}-${SIGN_METHOD}.ipa"
  rm -f "${ipa}" "${ipa}.sha256"
  cp "${ipa_src}" "${ipa}"

  verify_ipa "${ipa}" "${arch_app_name}" "${arch_exec}"
  report_artifact "${ipa}"
}

case "${MODE}" in
  unsigned) build_unsigned ;;
  signed)   build_signed ;;
esac

log "done."
