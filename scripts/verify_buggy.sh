#!/bin/sh
# Demonstrates that the test suite catches real concurrency bugs when run
# against intentionally buggy builds of sbpipe.ko (BUG_MODE=nolock / sleep_lock).
# Restores the clean driver (BUG_MODE=none) at the end.

set -u

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
DRIVER_DIR="$SCRIPT_DIR/driver"
TEST_BIN="$SCRIPT_DIR/tests/test_sbpipe"
LOG_DIR="$SCRIPT_DIR/logs"

if [ "$(id -u)" -ne 0 ]; then
	echo "[ERR] Must run as root." >&2
	exit 1
fi

mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/buggy_demo.log"

{
	echo "============================================================"
	echo " Buggy Driver Verification (Requirement 3 & Section 4.6)"
	echo "============================================================"

	make -C "$SCRIPT_DIR/tests" all

	# --------------------------------------------------------
	# Demo 1: BUG_MODE=nolock (missing mutex protection)
	# --------------------------------------------------------
	echo ""
	echo "--- [1] Building BUG_MODE=nolock ---"
	if grep -q '^sbpipe ' /proc/modules; then
		rmmod sbpipe || true
	fi
	make -C "$DRIVER_DIR" clean all BUG_MODE=nolock
	insmod "$DRIVER_DIR/sbpipe.ko"
	sleep 1

	echo "--- Running TC-08 and TC-14 (5s) against BUG_MODE=nolock ---"
	NOLOCK_CAUGHT=0
	if ! timeout 20 "$TEST_BIN" --only TC-08; then
		echo "[EXPECTED FAIL] TC-08 detected concurrency bug in BUG_MODE=nolock!"
		NOLOCK_CAUGHT=1
	fi
	if ! timeout 20 "$TEST_BIN" --stress-secs 5 --only TC-14; then
		echo "[EXPECTED FAIL] TC-14 detected data loss/corruption in BUG_MODE=nolock!"
		NOLOCK_CAUGHT=1
	fi
	rmmod sbpipe || true

	if [ "$NOLOCK_CAUGHT" -eq 0 ]; then
		echo "[WARN] BUG_MODE=nolock happened not to fail in short run; try longer stress."
	fi

	# --------------------------------------------------------
	# Demo 2: BUG_MODE=sleep_lock (sleep while holding mutex)
	# --------------------------------------------------------
	echo ""
	echo "--- [2] Building BUG_MODE=sleep_lock ---"
	make -C "$DRIVER_DIR" clean all BUG_MODE=sleep_lock
	insmod "$DRIVER_DIR/sbpipe.ko"
	sleep 1

	echo "--- Running TC-04 (with 8s timeout) against BUG_MODE=sleep_lock ---"
	if ! timeout 8 "$TEST_BIN" --only TC-04; then
		echo "[EXPECTED FAIL] TC-04 hung/failed due to deadlock (sleeping while holding lock)!"
	else
		echo "[WARN] TC-04 unexpectedly passed under sleep_lock."
	fi

	echo "--- Note: if TC-04 deadlocked a thread in D-state, reboot QEMU if rmmod is busy ---"
	rmmod sbpipe 2>/dev/null || echo "[INFO] Module busy due to deadlocked process (expected for sleep_lock demo)."

	# --------------------------------------------------------
	# Restore clean driver build
	# --------------------------------------------------------
	echo ""
	echo "--- Restoring clean driver build (BUG_MODE=none) ---"
	make -C "$DRIVER_DIR" clean all BUG_MODE=none
	echo "Done. Log saved to $LOG_FILE"
} 2>&1 | tee "$LOG_FILE"
