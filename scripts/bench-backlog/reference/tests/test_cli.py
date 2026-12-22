import contextlib
import io
import os
import tempfile
import unittest

from ledger.cli import main


def run(*args):
    out, err = io.StringIO(), io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        code = main(list(args))
    return code, out.getvalue(), err.getvalue()


class TestCli(unittest.TestCase):
    def setUp(self):
        fd, self.path = tempfile.mkstemp(suffix=".tsv")
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write("2026-01-05\tfood\t-1200\tlunch\n2026-01-25\tsalary\t250000\n")

    def tearDown(self):
        os.remove(self.path)

    def test_report(self):
        self.assertEqual(run("report", self.path), (0, "food        -1,200\nsalary     250,000\n", ""))

    def test_total(self):
        self.assertEqual(run("total", self.path), (0, "248,800\n", ""))

    def test_parse_error(self):
        with open(self.path, "a", encoding="utf-8") as f:
            f.write("2026-01-26\tfood\tx\n")
        code, out, err = run("total", self.path)
        self.assertEqual((code, out), (1, ""))
        self.assertTrue(err.startswith("ledger: line 3: "))


if __name__ == "__main__":
    unittest.main()
