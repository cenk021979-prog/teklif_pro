"""Synthetic examples only. No production files, accounts or network."""
import unittest
from decimal import Decimal

from fuel_receipt import parse_fuel

FUEL = """ÖRNEK İSTASYON
FİŞ NO: 0022
POMPA NO: 02
25,00 LT X 48,00
MOTORİN SVPD %20 *1.200,00
KDV *200,00
TOPLAM *1.200,00
K.KARTI: *1.200,00
TAB.NO:01"""


class TestFuelReceipt(unittest.TestCase):
    def test_single_net_sale(self):
        result = parse_fuel(FUEL)
        self.assertEqual((result["grand_total"], result["vat_total"], result["subtotal"]),
                         ("1200.00", "200.00", "1000.00"))
        self.assertEqual(result["_warnings"], [])
        self.assertEqual(result["expense_category"], "benzin")
        self.assertEqual(result["currency"], "TRY")
        line, = result["lines"]
        self.assertEqual(line["description"], "MOTORIN SVPD")
        self.assertEqual((line["unit_price"], line["line_total"]), ("40.000000", "1000.00"))
        self.assertEqual((line["vat_amount"], line["vat_rate"]), ("200.00", "20"))
        self.assertIsNone(line["product_id"])

    def test_sold_with_rounding_gap(self):
        result = parse_fuel(FUEL.replace("48,00", "48,002"))
        self.assertIn("0,05 TL", result["_warnings"][0])
        self.assertEqual(result["grand_total"], "1200.00")
        line, = result["lines"]
        self.assertLessEqual(abs(Decimal(line["quantity"]) * Decimal(line["unit_price"])
                                 - Decimal(line["line_total"])), Decimal("0.02"))

    def test_rate_by_amount_only(self):
        result = parse_fuel(FUEL.replace("%20", ""))
        self.assertEqual(result["_method"], "Tutardan hesaplandı")
        self.assertEqual(result["lines"][0]["vat_rate"], "20")

    def test_rate_by_text_only(self):
        result = parse_fuel(FUEL.replace("KDV *200,00", ""))
        self.assertEqual(result["_method"], "Fişte yazılı")
        self.assertEqual(result["vat_total"], "200.00")
        self.assertTrue(result["_warnings"])

    def test_aliases(self):
        for alias in ("LPG", "MAZOT", "BENZİN", "KURŞUNSUZ 95", "OTOGAZ"):
            with self.subTest(alias=alias):
                result = parse_fuel(FUEL.replace("MOTORİN SVPD", alias).replace(" LT X ", " L×")
                                    .replace("%20", "20%").replace("KDV", "TOPKDV"))
                self.assertEqual(result["lines"][0]["vat_rate"], "20")
                self.assertEqual(result["lines"][0]["description"], alias.replace("Ş", "S").replace("İ", "I"))

    def test_octane_is_not_a_tax_rate(self):
        result = parse_fuel(FUEL.replace("MOTORİN SVPD", "KURŞUNSUZ 95"))
        self.assertEqual(result["lines"][0]["description"], "KURSUNSUZ 95")
        self.assertEqual(result["lines"][0]["vat_rate"], "20")

    def test_none_for_other_documents(self):
        for example in ("AKARYAKIT MARKETİ\nSÜT %1 *50,00\nTOPLAM *50,00",
                        "MOTORIN FILTRESI %20 *120,00\nTOPLAM *120,00", "",
                        "FATURA NO:001\nMOTORIN\n10 LT X 15,00\nTOPLAM *150,00"):
            self.assertIsNone(parse_fuel(example))

    def test_manual_review(self):
        for case in ("01-01-2022\n" + FUEL, FUEL + "\nSU %20 *5,00", "YABANCI EUR\n" + FUEL,
                     FUEL.replace("MOTORİN SVPD", "MOTORİN FİLTRESİ"), FUEL.replace("KDV *", "KDV -*"),
                     FUEL.replace("%20", "%33"), FUEL.replace("200,00\nTOPLAM", "201,00\nTOPLAM"),
                     FUEL.replace("200,00\nTOPLAM", "20000\nTOPLAM"), FUEL.replace("25,00", "32,00"),
                     FUEL.replace("%20", "").replace("KDV *200,00", ""), "TEST SATIŞI\n" + FUEL,
                     FUEL.replace("TOPLAM", "TOPLAM2"), FUEL + "\nSU %1 *2,00", FUEL + "\nLPG *1.200,00",
                     FUEL + "\nKDV *30,00", FUEL + "\nTOPLAM *1.200,00",
                     "UTTS\nMOTORIN\nZ NO:0951 TAB.NO:01 *1.200,00 *1.200,00 *200,00 %20 *1.200,00"):
            with self.subTest(case=case):
                result = parse_fuel(case)
                self.assertEqual(result["lines"], [])
                self.assertTrue(result["_warnings"])


if __name__ == "__main__":
    unittest.main()
