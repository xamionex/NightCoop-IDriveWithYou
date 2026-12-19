#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LUA_BIN="${LUA_BIN:-lua}"

if ! command -v "${LUA_BIN}" >/dev/null 2>&1; then
  if command -v luajit >/dev/null 2>&1; then
    LUA_BIN=luajit
  else
    echo "No lua or luajit found. Set LUA_BIN to a Lua 5.1 compatible interpreter." >&2
    exit 1
  fi
fi

"${LUA_BIN}" "${ROOT}/tests/test_protocol.lua"
"${LUA_BIN}" "${ROOT}/tests/test_priority.lua"

TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT
mkdir -p "${TMP}/empty" "${TMP}/script-flag" "${TMP}/cwd-flag" "${TMP}/mod"

for scenario in \
  host_authority \
  guest_follower_hostcar \
  guest_authority_owncar \
  host_follower_guestcar \
  host_target_guest_offer \
  host_target_guest_idle \
  guest_target_host \
  guest_target_host_idle \
  guest_target_host_not_first \
  priority_toggle \
  guest_active_driver_claim \
  claim_shutdown_restore \
  host_authority_guestcar
do
  (cd "${TMP}/empty" && "${LUA_BIN}" "${ROOT}/tests/smoke_init.lua" "${scenario}")
done

for name in init.lua protocol.lua priority.lua config.lua; do
  cp "${ROOT}/src/cet/NightCoopIDriveWithYou/${name}" "${TMP}/mod/${name}"
done

: > "${TMP}/mod/debug.flag"
(cd "${TMP}/script-flag" && IDWY_MOD_ROOT="${TMP}/mod" \
  "${LUA_BIN}" "${ROOT}/tests/smoke_init.lua" host_authority debug_on)

rm "${TMP}/mod/debug.flag"
: > "${TMP}/cwd-flag/debug.flag"
(cd "${TMP}/cwd-flag" && IDWY_MOD_ROOT="${TMP}/mod" \
  "${LUA_BIN}" "${ROOT}/tests/smoke_init.lua" host_authority debug_on)
