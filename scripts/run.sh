#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────
# JMeter Performance Test Runner — jmeter-perf-starter-kit
#
# Usage:
#   ./scripts/run.sh [test] [env] [load_model]
#
# Examples:
#   ./scripts/run.sh smoke dev
#   ./scripts/run.sh load staging rps
#   ./scripts/run.sh stress prod vus
#   ENV=staging LOAD_MODEL=rps RPS=200 ./scripts/run.sh load
#
# Pass-through ENV variables:
#   ENV          dev | staging | prod          (default: dev)
#   LOAD_MODEL   vus | rps                     (default: vus)
#   BASE_URL     full URL — overrides host/port from config
#   THREADS      concurrent users (vus mode)
#   RAMP_UP      ramp-up seconds
#   DURATION     test duration in seconds
#   RPS          target requests/second (rps mode → maps to target.throughput)
#   RPS_THREADS  threads to provision in rps mode (must >= peak concurrency)
#
# Requirements:
#   - Apache JMeter (5.5+) on PATH (`jmeter` command)
#   - Java 11+
# ─────────────────────────────────────────────────────────────
set -euo pipefail

TEST="${1:-load}"
ENV="${ENV:-${2:-dev}}"
LOAD_MODEL="${LOAD_MODEL:-${3:-vus}}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
TEST_FILE="${PROJECT_DIR}/test-plans/${TEST}.jmx"
TIMESTAMP="$(date +%Y%m%dT%H%M%S)"

DEFAULT_PROPS="${PROJECT_DIR}/config/default.properties"
ENV_PROPS="${PROJECT_DIR}/config/${ENV}.properties"

# ── Validate ─────────────────────────────────────────────────
if ! command -v jmeter >/dev/null 2>&1; then
  echo "ERROR: 'jmeter' not found on PATH"
  echo "Install: https://jmeter.apache.org/download_jmeter.cgi"
  echo "  macOS:   brew install jmeter"
  echo "  Linux:   download tarball and add bin/ to PATH"
  exit 1
fi

if [[ ! -f "$TEST_FILE" ]]; then
  echo "ERROR: Test plan not found: $TEST_FILE"
  echo "Available test plans:"
  ls -1 "$PROJECT_DIR/test-plans/"*.jmx 2>/dev/null \
    | xargs -I{} basename {} .jmx | sed 's/^/  - /'
  exit 1
fi

if [[ ! -f "$ENV_PROPS" ]]; then
  echo "ERROR: Env property file not found: $ENV_PROPS"
  exit 1
fi

# ── Output paths ─────────────────────────────────────────────
RUN_ID="${TEST}-${ENV}-${LOAD_MODEL}-${TIMESTAMP}"
RESULTS_DIR="${PROJECT_DIR}/reports/results-${RUN_ID}"
DASHBOARD_DIR="${PROJECT_DIR}/reports/dashboard-${RUN_ID}"
JTL_FILE="${RESULTS_DIR}/results.jtl"
LOG_FILE="${RESULTS_DIR}/jmeter.log"

mkdir -p "$RESULTS_DIR"

echo "════════════════════════════════════════════════════════════"
echo "  JMeter Performance Test Runner"
echo "════════════════════════════════════════════════════════════"
echo "  Test plan:   ${TEST_FILE}"
echo "  Env:         ${ENV}"
echo "  Load model:  ${LOAD_MODEL}"
echo "  Results:     ${JTL_FILE}"
echo "  Dashboard:   ${DASHBOARD_DIR}"
echo "════════════════════════════════════════════════════════════"

# ── Build JMeter command ─────────────────────────────────────
JMETER_ARGS=(
  -n
  -t "$TEST_FILE"
  -l "$JTL_FILE"
  -j "$LOG_FILE"
  -e -o "$DASHBOARD_DIR"
  -q "$DEFAULT_PROPS"
  -q "$ENV_PROPS"
  -Jload.model="$LOAD_MODEL"
  -Jenv="$ENV"
  -Jtest.type="$TEST"
)

# Pass-through optional overrides
[[ -n "${BASE_URL:-}" ]]    && JMETER_ARGS+=("-Jbase.url=${BASE_URL}")
[[ -n "${THREADS:-}" ]]     && JMETER_ARGS+=("-Jthreads=${THREADS}")
[[ -n "${RAMP_UP:-}" ]]     && JMETER_ARGS+=("-Jramp.up=${RAMP_UP}")
[[ -n "${DURATION:-}" ]]    && JMETER_ARGS+=("-Jduration=${DURATION}")
[[ -n "${LOOPS:-}" ]]       && JMETER_ARGS+=("-Jloops=${LOOPS}")
[[ -n "${RPS_THREADS:-}" ]] && JMETER_ARGS+=("-Jrps.threads=${RPS_THREADS}")

# RPS mode: convert RPS (per second) → target.throughput (per minute, JMeter native)
if [[ -n "${RPS:-}" && "${RPS}" -gt 0 ]]; then
  TARGET_TPM=$(( RPS * 60 ))
  JMETER_ARGS+=("-Jrps=${RPS}" "-Jtarget.throughput=${TARGET_TPM}")
  echo "  RPS:         ${RPS}/s  →  target.throughput=${TARGET_TPM}/min"
fi

# Optional: split BASE_URL into protocol/host/port if user passes a URL
if [[ -n "${BASE_URL:-}" ]]; then
  proto="${BASE_URL%%://*}"
  rest="${BASE_URL#*://}"
  hostport="${rest%%/*}"
  host="${hostport%%:*}"
  port="${hostport##*:}"
  [[ "$port" == "$host" ]] && { [[ "$proto" == "https" ]] && port=443 || port=80; }
  JMETER_ARGS+=(
    "-Jbase.protocol=${proto}"
    "-Jbase.host=${host}"
    "-Jbase.port=${port}"
  )
fi

echo ""
echo "Running: jmeter ${JMETER_ARGS[*]}"
echo ""

set +e
jmeter "${JMETER_ARGS[@]}"
JM_EXIT=$?
set -e

echo ""
echo "════════════════════════════════════════════════════════════"
echo "  Exit code:   ${JM_EXIT}"
echo "  JTL:         ${JTL_FILE}"
echo "  Dashboard:   ${DASHBOARD_DIR}/index.html"
echo "  Log:         ${LOG_FILE}"
echo "════════════════════════════════════════════════════════════"

exit "$JM_EXIT"
