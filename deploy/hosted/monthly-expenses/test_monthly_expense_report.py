import unittest
from monthly_expense_report import report


class PeriodReportTests(unittest.TestCase):
    def test_period_cutoff_and_single_expense_recognition(self):
        document = dict(id=12, date="2026-12-03", amount="35.47", currency="TRY", paid=False)
        advances = [dict(id=18, date="2026-11-27", currency="TRY", amount="100.00"),
                    dict(id=19, date="2026-12-31", currency="USD", amount="20.00")]
        rows = [dict(advance_id=18, document_id=12, date="2026-12-04", currency="TRY", amount="35.47"),
                dict(advance_id=18, document_id=None, date="2027-01-01", currency="TRY", amount="14.53")]
        result = report("2026-12", [document], advances, rows)
        self.assertEqual(result["totals"], [
            dict(currency="TRY", document_total="35.47", advance_issued="0",
                 advance_settled="35.47", advance_balance="64.53"),
            dict(currency="USD", document_total="0", advance_issued="20.00",
                 advance_settled="0", advance_balance="20.00")])
        self.assertEqual(result["documents"][0]["settled"], "35.47")

    def test_closing_advance_appears_in_period(self):
        advances = [dict(id=5, date="2026-05-15", currency="EUR", amount="20")]
        rows = [dict(advance_id=5, document_id=10, date="2026-06-01", currency="EUR", amount="20")]
        self.assertEqual(report("2026-06", [], advances, rows)["advances"][0]["balance"], "0")
        self.assertEqual(report("2026-07", [], advances, rows)["advances"], [])

if __name__ == "__main__":
    unittest.main()
