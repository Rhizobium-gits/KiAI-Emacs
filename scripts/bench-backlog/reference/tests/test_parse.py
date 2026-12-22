import unittest

from ledger.parse import Entry, ParseError, parse


class TestParse(unittest.TestCase):
    def test_entries(self):
        text = "# January\n2026-01-05\tfood\t-1200\tlunch\n\n2026-01-25\tsalary\t250000\n"
        self.assertEqual(parse(text), [Entry("2026-01-05", "food", -1200, "lunch"),
                                       Entry("2026-01-25", "salary", 250000, "")])

    def test_bad_amount(self):
        with self.assertRaisesRegex(ParseError, r"^line 2: "):
            parse("2026-01-05\tfood\t-1200\n2026-01-06\tfood\tabc\n")

    def test_bad_date(self):
        with self.assertRaisesRegex(ParseError, r"^line 1: "):
            parse("2026/01/05\tfood\t-1200\n")

    def test_missing_fields(self):
        with self.assertRaises(ParseError):
            parse("2026-01-05\tfood\n")


if __name__ == "__main__":
    unittest.main()
