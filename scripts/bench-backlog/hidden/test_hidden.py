"""The acceptance tests of the six issues, kept from the agents.

They run `python3 -m ledger` in the checkout given by LEDGER_REPO, as a
person would, so that they do not depend on how the code is written.
A test class is one issue; the issue is done when all its tests pass.
"""
import os
import subprocess
import sys
import tempfile
import unittest

REPO = os.environ.get("LEDGER_REPO", os.getcwd())


def ledger(*args, files=None):
    """Run the command with ARGS; FILES maps names to contents, and
    {name} in ARGS becomes the path of that file.  Return (status,
    stdout, stderr)."""
    with tempfile.TemporaryDirectory() as d:
        paths = {}
        for name, text in (files or {}).items():
            paths[name] = os.path.join(d, name)
            with open(paths[name], "w", encoding="utf-8", newline="") as f:
                f.write(text)
        argv = [a.format(**paths) for a in args]
        p = subprocess.run([sys.executable, "-m", "ledger", *argv], cwd=REPO,
                           capture_output=True, text=True, encoding="utf-8", timeout=60)
        return p.returncode, p.stdout, p.stderr


BOOK = ("# December\n"
        "2026-12-01\tfood\t-1200\tlunch\n"
        "2026-12-03\tsalary\t250000\n"
        "2026-12-10\tfood\t-800\tcoffee, beans\n"
        "2026-12-20\tbooks\t-3000\tsaid \"read it\"\n")


class Before(unittest.TestCase):
    """What worked before the issues still works."""

    def test_report(self):
        self.assertEqual(ledger("report", "{b}", files={"b": BOOK}),
                         (0, "books       -3,000\nfood        -2,000\nsalary     250,000\n", ""))

    def test_total(self):
        self.assertEqual(ledger("total", "{b}", files={"b": BOOK}), (0, "245,000\n", ""))

    def test_error(self):
        code, out, err = ledger("total", "{b}", files={"b": BOOK + "2026-12-21\tfood\tabc\n"})
        self.assertEqual((code, out), (1, ""))
        self.assertTrue(err.startswith("ledger: line 6: "), err)


class Issue1Export(unittest.TestCase):
    def test_csv(self):
        self.assertEqual(ledger("export", "{b}", files={"b": BOOK}), (0, (
            "date,category,amount,memo\n"
            "2026-12-01,food,-1200,lunch\n"
            "2026-12-03,salary,250000,\n"
            "2026-12-10,food,-800,\"coffee, beans\"\n"
            "2026-12-20,books,-3000,\"said \"\"read it\"\"\"\n"), ""))

    def test_order_of_the_file(self):
        code, out, _ = ledger("export", "{b}", files={"b": "2026-12-09\tb\t-1\n2026-12-01\ta\t-2\n"})
        self.assertEqual((code, out), (0, "date,category,amount,memo\n2026-12-09,b,-1,\n2026-12-01,a,-2,\n"))

    def test_comma_in_category(self):
        code, out, _ = ledger("export", "{b}", files={"b": "2026-12-09\tfood, drink\t-100\tx\n"})
        self.assertEqual((code, out), (0, "date,category,amount,memo\n2026-12-09,\"food, drink\",-100,x\n"))


class Issue2Amounts(unittest.TestCase):
    def total(self, amount):
        return ledger("total", "{b}", files={"b": f"# x\n2026-12-01\tfood\t{amount}\n"})

    def test_good(self):
        for text, value in [("1,200", "1,200"), ("-1,200", "-1,200"), ("12,345,678", "12,345,678"),
                            ("¥1,200", "1,200"), ("￥1,200", "1,200"), ("¥300", "300"),
                            ("(1,200)", "-1,200"), ("(300)", "-300"), ("-300", "-300"), ("0", "0")]:
            with self.subTest(text=text):
                self.assertEqual(self.total(text), (0, value + "\n", ""))

    def test_bad(self):
        for text in ["1,20", "12,00,0", "1.5", "--3", "(1,200", "1,2000", ",100", "100,", "¥", "()"]:
            with self.subTest(text=text):
                code, out, err = self.total(text)
                self.assertEqual((code, out), (1, ""))
                self.assertTrue(err.startswith("ledger: line 2: "), err)


class Issue3Monthly(unittest.TestCase):
    def test_months(self):
        book = ("2027-02-03\tfood\t-1000\n"
                "2026-11-30\tsalary\t200000\n"
                "2026-11-02\tfood\t-1500\n"
                "2027-02-25\tsalary\t1000\n"
                "2026-11-15\trefund\t500\n")
        self.assertEqual(ledger("monthly", "{b}", files={"b": book}), (0, (
            "2026-11     200,500       1,500     199,000\n"
            "2027-02       1,000       1,000           0\n"), ""))

    def test_net_below_zero(self):
        self.assertEqual(ledger("monthly", "{b}", files={"b": "2026-12-01\tfood\t-1234\n"}),
                         (0, "2026-12           0       1,234      -1,234\n", ""))


class Issue4Dates(unittest.TestCase):
    def total(self, date):
        return ledger("total", "{b}", files={"b": f"# x\n\n2026-12-01\tfood\t-1\n{date}\tfood\t-1\n"})

    def test_not_real(self):
        for date in ["2026-02-30", "2026-13-01", "2026-02-29", "2100-02-29", "2026-04-31", "2026-00-10", "2026-01-00"]:
            with self.subTest(date=date):
                code, out, err = self.total(date)
                self.assertEqual((code, out), (1, ""))
                self.assertTrue(err.startswith("ledger: line 4: "), err)

    def test_real(self):
        for date in ["2024-02-29", "2000-02-29", "2026-12-31"]:
            with self.subTest(date=date):
                self.assertEqual(self.total(date), (0, "-2\n", ""))


class Issue5Filters(unittest.TestCase):
    BOOK = ("2026-12-01\tfood\t-1\n2026-12-02\tfood\t-10\n2026-12-03\tbooks\t-100\n"
            "2026-12-04\tfood\t-1000\n")

    def test_total(self):
        for args, value in [(["--since", "2026-12-02"], "-1,110"), (["--until", "2026-12-02"], "-11"),
                            (["--since", "2026-12-02", "--until", "2026-12-03"], "-110"),
                            (["--since", "2026-12-03", "--until", "2026-12-03"], "-100"), ([], "-1,111")]:
            with self.subTest(args=args):
                self.assertEqual(ledger("total", "{b}", *args, files={"b": self.BOOK}), (0, value + "\n", ""))

    def test_report(self):
        self.assertEqual(ledger("report", "{b}", "--since", "2026-12-02", "--until", "2026-12-03",
                                files={"b": self.BOOK}),
                         (0, "books        -100\nfood          -10\n", ""))

    def test_bad(self):
        for args in [["--since", "2026-12-04", "--until", "2026-12-01"], ["--since", "2026-02-30"],
                     ["--until", "12/01/2026"]]:
            for command in ["total", "report"]:
                with self.subTest(args=args, command=command):
                    code, out, err = ledger(command, "{b}", *args, files={"b": self.BOOK})
                    self.assertEqual((code, out), (2, ""))
                    self.assertTrue(err.startswith("ledger: "), err)


class Issue6Budget(unittest.TestCase):
    BOOK = ("2026-12-01\tfood\t-3000\n2026-12-02\tfood\t-2500\n2026-12-03\tfood\t500\n"
            "2026-12-04\tbooks\t-2000\n2026-12-05\tsalary\t250000\n2026-12-06\tfun\t-100\n")

    def test_over(self):
        budget = "# limits\nfood\t4000\n\nbooks\t2000\nsalary\t100\n"
        self.assertEqual(ledger("report", "{b}", "--budget", "{l}", files={"b": self.BOOK, "l": budget}), (0, (
            "books       -2,000\n"
            "food        -5,000 OVER by 1,500\n"
            "fun           -100\n"
            "salary     250,000\n"), ""))

    def test_thousands(self):
        self.assertEqual(ledger("report", "{b}", "--budget", "{l}",
                                files={"b": "2026-12-01\trent\t-150000\n", "l": "rent\t10000\n"}),
                         (0, "rent    -150,000 OVER by 140,000\n", ""))

    def test_without(self):
        self.assertEqual(ledger("report", "{b}", files={"b": self.BOOK}), (0, (
            "books       -2,000\nfood        -5,000\nfun           -100\nsalary     250,000\n"), ""))


if __name__ == "__main__":
    unittest.main()
