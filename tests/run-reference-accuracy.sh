#!/bin/bash
# Run every Octave stage that compares Octave Blocks with the Simulink/MATLAB
# references, either against the recorded references (tests/reference) or
# against a folder of freshly produced ones (REFDIR, written by
# tests/reference/run_reference_producers.m in live MATLAB).
# Usage: tests/run-reference-accuracy.sh REPO OUTDIR [REFDIR]
# With REFDIR, OUTDIR/references is an overlay: a copy of tests/reference/*.json
# with REFDIR/*.json copied over it (run-manifest.json excluded); overlay.txt
# names the files that are fresh and the ones that fell back to the recorded
# copy, and OB_REFERENCE_DIR points the suites at the overlay
# (tests/ob_test_reference.m). Without REFDIR, OB_REFERENCE_DIR is unset.
# The stages run through tests/run-tests-linux.sh into OUTDIR/gate (logs,
# summary.txt, environment.txt). OB_ACCURACY_LOG=OUTDIR/accuracy (emptied first)
# makes the reference suites log every compared case there, one TSV file per
# suite and process (tests/ob_test_accuracy.m), for tests/ob_accuracy_report.m.
# The script exits with the runner's status, or 1 when a listed stage has no
# result in summary.txt (a name missing from, or misspelled in, the stage
# table of tests/Run-Tests.ps1 would otherwise be skipped silently).
# Used by .github/workflows/simulink-accuracy.yml (jobs octave-recorded and
# octave-fresh); it is also the local entry point (any Linux with octave-cli
# 11.3, mkoctfile, gcc and git on PATH). Needs bash only; no Windows paths.
set -u
if [ $# -lt 2 ] || [ $# -gt 3 ]; then
  echo "usage: $0 REPO OUTDIR [REFDIR]" >&2
  exit 2
fi
R="$(cd "$1" && pwd)" || exit 2
OUT="$2"
REF="${3:-}"
# The single list of stages that read reference JSON (doc/REFERENCE_EVIDENCE.md).
STAGES="systems api builders reference-conditional reference-extended reference-benchmarks reference-edge events c-combined c-codegen c-event"

mkdir -p "$OUT" || exit 2
OUT="$(cd "$OUT" && pwd)"
# A checkout owned by another user (a container running as root) needs this
# for the git calls of the runner.
if [ "$(id -u)" = 0 ]; then
  git config --global --add safe.directory "$R"
fi
# The ode15s checks must run, not skip (as in a release gate).
export OB_REQUIRE_IDA=1
# Per-case accuracy log of the reference suites (tests/ob_test_accuracy.m).
rm -rf "$OUT/accuracy"
mkdir -p "$OUT/accuracy" || exit 2
export OB_ACCURACY_LOG="$OUT/accuracy"

if [ -n "$REF" ]; then
  REF="$(cd "$REF" && pwd)" || { echo "REFDIR not found: $3" >&2; exit 2; }
  O="$OUT/references"
  rm -rf "$O"
  mkdir -p "$O"
  cp "$R"/tests/reference/*.json "$O"/ || exit 2
  {
    echo "OB_REFERENCE_DIR $O"
    echo "overlay: references from $REF over a copy of $R/tests/reference"
    for f in "$R"/tests/reference/*.json; do
      n=$(basename "$f")
      if [ -f "$REF/$n" ]; then echo "fresh $n"; else echo "recorded $n"; fi
    done
    for f in "$REF"/*.json; do
      [ -e "$f" ] || continue
      n=$(basename "$f")
      [ "$n" = run-manifest.json ] && continue
      [ -f "$R/tests/reference/$n" ] || echo "fresh-only $n"
    done
  } > "$OUT/overlay.txt"
  for f in "$REF"/*.json; do
    [ -e "$f" ] || continue
    [ "$(basename "$f")" = run-manifest.json ] && continue
    cp "$f" "$O"/ || exit 2
  done
  export OB_REFERENCE_DIR="$O"
  echo "Comparing against fresh references (overlay $O):"
  grep -c '^fresh ' "$OUT/overlay.txt" | sed 's/^/  fresh files: /'
  grep -c '^recorded ' "$OUT/overlay.txt" | sed 's/^/  recorded fallbacks: /'
else
  unset OB_REFERENCE_DIR
  echo "Comparing against the recorded references in $R/tests/reference"
fi

JOBS=$(nproc 2>/dev/null || echo 4)
# shellcheck disable=SC2086  # STAGES is split into stage names on purpose
bash "$R/tests/run-tests-linux.sh" "$R" "$OUT/gate" "$JOBS" $STAGES
status=$?
# Every listed stage must have run: run-tests-linux.sh skips a name it does
# not know without a word.
missing=""
for stage in $STAGES; do
  grep -q "^$stage exit=" "$OUT/gate/summary.txt" 2>/dev/null || missing="$missing $stage"
done
if [ -n "$missing" ]; then
  echo "run-reference-accuracy: stage(s) without a result:$missing (not defined in tests/Run-Tests.ps1?)" >&2
  [ "$status" -eq 0 ] && status=1
fi
echo "run-reference-accuracy: stages $STAGES"
echo "run-reference-accuracy: $(cat "$OUT"/accuracy/*.tsv 2>/dev/null | wc -l) cases logged in $OB_ACCURACY_LOG"
echo "run-reference-accuracy: exit $status (OB_REFERENCE_DIR ${OB_REFERENCE_DIR:-unset})"
exit $status
