import unittest

from ledger.parse import Entry
from ledger.report import by_category, format_report, total

ENTRIES = [Entry("2026-01-05", "food", -1200), Entry("2026-01-06", "food", -800),
           Entry("2026-01-25", "salary", 250000)]


class TestReport(unittest.TestCase):
    def test_by_category(self):
        self.assertEqual(by_category(ENTRIES), {"food": -2000, "salary": 250000})

    def test_total(self):
        self.assertEqual(total(ENTRIES), 248000)

    def test_format(self):
        self.assertEqual(format_report({"food": -2000, "salary": 250000}),
                         "food        -2,000\nsalary     250,000")


if __name__ == "__main__":
    unittest.main()
