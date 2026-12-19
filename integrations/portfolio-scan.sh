#!/usr/bin/env bash
# Portfolio scan — the single command to refresh the portfolio rollup.
# Regenerates ~/.portfolio/portfolio.json + PORTFOLIO.md across all project roots.
# Run manually (`bash integrations/portfolio-scan.sh`) or via the daily LaunchAgent.
#
# The scan's exit code passes through. launchd discards it: the Healthchecks check `portfolio-scan`
# and ~/.portfolio/scan.log are what record a run, and any non-zero exit pings `/fail`.
set -euo pipefail

export PYTHONPATH="$HOME/Projects/project-standards/src"
# ACTIVATION — a merged change is not live on this machine until the code is pulled. The estate's
# Dependabot cascade stops at the merge, which is complete for a repository whose landing redeploys
# a hosted application and incomplete for this one, whose code runs from a working copy here
# (orchestrator ADR-0031). Best-effort by construction: the helper prints one `[activation]` line
# and returns 0 whatever it finds, so this job is never gated on being able to update itself. It
# re-execs this script when HEAD moves, because bash reads a script incrementally by byte offset
# and the file it just rewrote is this one.
_SDS_ACTIVATE="$HOME/.claude/bin/activate-checkout.sh"
if [ -r "$_SDS_ACTIVATE" ]; then
    # shellcheck source=/dev/null
    . "$_SDS_ACTIVATE"
else
    activate_checkout() {
        echo "[activation] helper missing at $HOME/.claude/bin/activate-checkout.sh —" \
             "this run is not activated"
    }
fi
_SDS_REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
activate_checkout "$_SDS_REPO_ROOT" "$0" "$@"

LOG="$HOME/.portfolio/scan.log"
mkdir -p "$HOME/.portfolio"

# --- Liveness: the Healthchecks check `portfolio-scan` ----------------------
# Armed AFTER activation (which may re-exec this script, and would otherwise ping `/start` twice)
# and BEFORE anything that can fail, so a run that dies early still reports. The shape is
# orchestrator's scripts/sds-deadman.sh, kept here rather than sourced from that repository's
# working copy: the check is looked up by EXACT name through the Healthchecks Management API, with
# the one API key in BWS, so no ping URL is stored anywhere. It reports and never gates: a failure
# to resolve the check logs one line and the scan runs unwatched.
#
# The machine identity is read from the Keychain into a local variable and passed per call, never
# exported. The `bws` call passes `--color no` with FORCE_COLOR and CLICOLOR_FORCE removed: either
# variable makes `bws` wrap its JSON in ANSI escapes even on a pipe.
HC_API_KEY_UUID="51509d5e-64f5-4781-ae82-b4ed00b644e1"
HC_API="https://healthcheck.alobar.net/api/v3/checks/"
HC_CHECK_NAME="portfolio-scan"
HC_PING_URL=""

# Prints the ping URL of the check named $HC_CHECK_NAME, or one `[healthchecks]` line saying why
# there is none. Never fails the caller.
hc_resolve() {
  local broad key listing answer
  broad="$(security find-generic-password -s 'Claude' -a 'BWS_ACCESS_TOKEN_VPS_BACKUP' -w \
    2>/dev/null || true)"
  if [ -z "$broad" ]; then
    echo "[healthchecks] no broad BWS identity — this run is unwatched" >&2
    return 0
  fi
  key="$(env -u FORCE_COLOR -u CLICOLOR_FORCE BWS_ACCESS_TOKEN="$broad" \
    bws secret get "$HC_API_KEY_UUID" --output json --color no 2>/dev/null \
    | python3 -c 'import sys, json; print(json.load(sys.stdin)["value"])' 2>/dev/null || true)"
  if [ -z "$key" ]; then
    echo "[healthchecks] the API key could not be read — this run is unwatched" >&2
    return 0
  fi
  listing="$(curl -fsS --max-time 15 "$HC_API" -H "X-Api-Key: $key" 2>/dev/null || true)"
  # Exact name only: pinging a near-miss would report a run that did not happen. The Management
  # API omits `ping_url` for a read-only key, which is a different fault from a missing check.
  answer="$(printf '%s' "$listing" | HC_WANTED="$HC_CHECK_NAME" python3 -c 'import os, sys, json
wanted = os.environ["HC_WANTED"]
for check in json.load(sys.stdin).get("checks", []):
    if check.get("name") == wanted:
        print("URL " + check["ping_url"] if check.get("ping_url") else "NOPING")
        break
else:
    print("NONAME")' 2>/dev/null || true)"
  case "$answer" in
    "URL "*) printf '%s\n' "${answer#URL }" ;;
    NOPING) echo "[healthchecks] '$HC_CHECK_NAME' has no ping url (read-only key?)" >&2 ;;
    NONAME) echo "[healthchecks] no check named '$HC_CHECK_NAME'" >&2 ;;
    *) echo "[healthchecks] the check listing could not be read" >&2 ;;
  esac
  return 0
}

# `$1` is the suffix: empty for success, `/start` or `/fail`. A no-op when the check is unresolved.
hc_ping() {
  [ -n "$HC_PING_URL" ] || return 0
  curl -fsS --max-time 10 "${HC_PING_URL}$1" >/dev/null 2>&1 \
    || echo "[healthchecks] ping '${1:-/}' failed (non-fatal)" >&2
  return 0
}

# Every non-zero exit pings `/fail`, and the explicit exit keeps a failed ping from
# rewriting the run's answer on its way out.
hc_finish() {
  local rc=$?
  if [ "$rc" -eq 0 ]; then hc_ping ""; else hc_ping "/fail"; fi
  exit "$rc"
}

HC_PING_URL="$(hc_resolve)"
trap hc_finish EXIT
hc_ping "/start"

# shellcheck source=integrations/_python.sh
. "$(dirname "${BASH_SOURCE[0]}")/_python.sh"
PY_BIN="$(portfolio_python)"

ts="$(date '+%Y-%m-%d %H:%M:%S')"
if out="$("$PY_BIN" -m portfolio scan 2>&1)"; then
  echo "[$ts] ok    $out" >> "$LOG"
  echo "$out"
else
  rc=$?
  echo "[$ts] FAIL(rc=$rc) $out" >> "$LOG"
  echo "$out" >&2
  exit "$rc"
fi
