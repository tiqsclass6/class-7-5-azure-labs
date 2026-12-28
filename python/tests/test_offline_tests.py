"""Offline tests of the scoreboard runner: it must never show a broken suite as PASS."""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import offline_tests as ot  # noqa: E402


def counts(suite, output, code):
    c = ot.count(suite, output, code)
    return c[ot.PASS], c[ot.FAIL], c[ot.ERROR]


class CountTests(unittest.TestCase):
    def test_passing_summaries(self):
        self.assertEqual(counts(1, "Ran 52 tests in 0.03s\n\nOK", 0), (52, 0, 0))
        self.assertEqual(counts(2, "Success! 10 passed, 0 failed.", 0), (10, 0, 0))
        self.assertEqual(counts(3, "All checks passed!", 0), (1, 0, 0))
        self.assertEqual(counts(4, "27 passed in 3.91s", 0), (27, 0, 0))

    def test_failing_summaries(self):
        self.assertEqual(counts(1, "Ran 52 tests in 0.03s\n\nFAILED (failures=2, errors=1)", 1), (49, 2, 1))
        self.assertEqual(counts(2, "Failure! 9 passed, 1 failed.", 1), (9, 1, 0))
        self.assertEqual(counts(3, "Found 3 errors.", 1), (0, 3, 0))
        self.assertEqual(counts(4, "1 failed, 25 passed, 1 error in 4s", 1), (25, 1, 1))

    def test_crash_or_nothing_run_is_an_error(self):
        for suite in ot.SUITES:
            self.assertEqual(counts(suite, "Traceback: boom", 1)[2], 1)
        self.assertEqual(counts(4, "no tests ran in 0.01s", 0), (0, 0, 1))
        self.assertEqual(counts(2, "Success! 0 passed, 0 failed.", 0), (0, 0, 1))


class ScoreboardTests(unittest.TestCase):
    @staticmethod
    def result(suite, passed=1, failed=0, errors=0):
        return {"suite": suite, "seconds": 1.0, "output": "",
                "counts": {ot.PASS: passed, ot.FAIL: failed, ot.ERROR: errors}}

    def test_all_passed(self):
        lines, code = ot.scoreboard([self.result(s) for s in ot.SUITES])
        self.assertEqual((lines[-1], code), ("RESULT: ALL 4 SUITES PASSED.", 0))

    def test_selected_passed(self):
        lines, code = ot.scoreboard([self.result(1)])
        self.assertEqual((lines[-1], code), ("RESULT: SELECTED SUITES PASSED.", 0))

    def test_one_failure_is_not_ready(self):
        lines, code = ot.scoreboard([self.result(1), self.result(2, failed=1)])
        self.assertIn("NOT READY", lines[-1])
        self.assertIn("Suites fully passed: 1 of 2", lines)
        self.assertEqual(code, 2)


if __name__ == "__main__":
    unittest.main()
