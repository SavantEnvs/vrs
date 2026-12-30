#!/usr/bin/env bash
#
# mayhem/test.sh — RUN this repo's OWN functional test suite (already built by mayhem/build.sh).
# exit 0 = pass. EDIT per repo. PATCH-grade oracle: after an agent patches the source, the grader
# rebuilds (build.sh) then runs this. DELETE this file if the repo has no meaningful tests.
#
# IMPORTANT:
#  * Must assert BEHAVIOR/OUTPUT, not just exit status. The oracle has to check asserted values /
#    golden-output diffs / known-answer results — so a PATCH that "fixes" a bug by making the program
#    exit(0) (or any no-op) FAILS here. Running inputs and checking only "exit 0 / didn't crash" is
#    NOT a functional test (it's trivially reward-hackable) — use the project's real assertion suite.
#  * Do NOT build here — mayhem/build.sh already compiled the test suite (with the project's normal
#    flags). This script only RUNS the pre-built tests and reports counts. If the test runner is
#    missing, that's a build.sh bug — fail loudly rather than silently rebuilding.
#  * REQUIRED OUTPUT — a CTRF (https://ctrf.io) summary so Mayhem/the PATCH grader reads the counts:
#      - writes a CTRF JSON report to ${CTRF_REPORT:-$SRC/ctrf-report.json}, and
#      - prints a one-line `CTRF {...}` marker to stdout (same JSON, compact).
#    Only `results.summary` (with tests/passed/failed/pending/skipped/other) is required.
#    Use the emit_ctrf helper below; it computes tests = passed+failed+skipped and sets the exit
#    code (0 iff failed==0). Map your framework's output to passed/failed/skipped.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${MAYHEM_JOBS:=$(nproc)}"   # build parallelism; env-overridable, falls back to nproc (use -j"$MAYHEM_JOBS")
cd "$SRC"

# emit_ctrf <tool> <passed> <failed> [skipped] [pending] [other]
# Writes a CTRF report (file + stdout `CTRF {...}` marker) and returns non-zero iff failed>0.
emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}

# Runs VRS's own gtest binaries (built by build.sh into build/tests) and parses gtest's summary, then
# checks known answers from the `vrs` CLI on a sample file. A binary that prints no gtest summary
# (crashed, or neutered to exit(0)) counts as a failure, so a no-op program cannot pass.
B="$SRC/build/tests"
passed=0; failed=0; skipped=0
for t in vrs/helpers/test_vrs_helpers vrs/utils/xxhash/test_vrs_utils_xxhash \
         vrs/utils/converters/test_vrs_utils_converters vrs/utils/test_vrs_utils vrs/os/test_vrs_os \
         vrs/test/test_vrslib_file_tests vrs/test/test_vrslib tools/vrs/test_vrscli; do
  if [ ! -x "$B/$t" ]; then echo "missing test runner $B/$t (build.sh bug)" >&2; failed=$((failed+1)); continue; fi
  out=$(cd "$B/$(dirname "$t")" && "./$(basename "$t")" 2>&1); rc=$?
  p=$(printf '%s\n' "$out" | sed -n 's/^\[  PASSED  \] \([0-9]*\) test.*/\1/p' | tail -1)
  f=$(printf '%s\n' "$out" | sed -n 's/^\[  FAILED  \] \([0-9]*\) test.*/\1/p' | tail -1)
  s=$(printf '%s\n' "$out" | sed -n 's/^\[  SKIPPED \] \([0-9]*\) test.*/\1/p' | tail -1)
  p=${p:-0}; f=${f:-0}; s=${s:-0}
  if [ "$p" -eq 0 ] || [ "$rc" -ne 0 ]; then
    echo "== $t: rc=$rc passed=$p failed=$f"; printf '%s\n' "$out" | tail -20
    [ "$f" -gt 0 ] || f=1
  fi
  passed=$((passed+p)); failed=$((failed+f)); skipped=$((skipped+s))
done

# Known-answer checks on the CLI.
details=$("$B/tools/vrs/vrs" details "$SRC/vrs/oss/test_data/VRS_Files/sample_file.vrs" 2>&1)
check() {
  if printf '%s\n' "$details" | grep -qF -- "$1"; then passed=$((passed+1)); else echo "missing in vrs details: $1" >&2; failed=$((failed+1)); fi
}
check "Found 3 streams, 307 records, 301 data records"
check "Tag: capture_time_epoch = 1636165950 -- Sat Nov  6 02:32:30 2021 UTC"
check "Tag: purpose = sample_code"
check "102 Generic Audio Stream #1 - sample/audio [101-1] records, 37.6 KiB."

emit_ctrf "gtest" "$passed" "$failed" "$skipped"
