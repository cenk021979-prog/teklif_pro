"""Sentetik tutarlar ve ürün adlarıyla KDV kuralları."""
import unittest
from decimal import Decimal

from receipt_vat import extract_rate, suggest, validate_receipt


def receipt():
    return dict(currency="TRY", invoice_date="2025-08-01", subtotal="666.67",
                vat_total="133.33", grand_total="800.00",
                lines=[dict(line_total="666.67", vat_rate="20", vat_amount="133.33")])


class RateTests(unittest.TestCase):
    def test_currency_collision(self):
        for text in ("*333,33 %20 *900,00", "333,33 % 20", "99.10 %20", "0,01 %20",
                     "KDV % 20", "20%", "20 %", "20% 1", "10 %20", "KDV%20"):
            with self.subTest(text=text):
                self.assertEqual(extract_rate(text), "20")

    def test_no_guess(self):
        for text in ("333,33", "99,10 %", "%33", "33%", "120%", "%120", "10%20",
                     "%10,50", "%20 %1", "1% 20%", "1 % 20", "CAT6", "%1LT", ""):
            with self.subTest(text=text):
                self.assertIsNone(extract_rate(text))

    def test_zero_requires_mark(self):
        self.assertEqual(extract_rate("%0"), "0")
        self.assertIsNone(extract_rate("0,00"))

    def test_leading_zero_and_repetition(self):
        self.assertEqual(extract_rate("KDV %01  %1"), "1")


class DictionaryTests(unittest.TestCase):
    def test_fuel(self):
        for term in ("MOTORİN SVPD", "motorin", "mazot", "Diesel", "DİZEL", "BENZİN", "Kurşunsuz 95"):
            with self.subTest(term=term):
                data = suggest(term, "10.07.2023")
                self.assertEqual(data["category"], "benzin")
                self.assertEqual(data["vat_rate"], "20")

    def test_material(self):
        for term in ("CAT6 kablo", "Cat-6", "PoE+ Switch", "8+2 PoESwitch"):
            self.assertEqual(suggest(term, "2025-06-05")["category"], "malzeme")

    def test_missing_or_legacy_date(self):
        for day in (None, "", "2023-07-09", "2026-02-30"):
            self.assertIsNone(suggest("MOTORIN", day))

    def test_not_unique_or_not_a_fuel_product(self):
        for text in ("Pompa", "UTTS", "BENZİN İSTASYONU", "Benzinli motor", "MAZOT FİLTRESİ",
                     "Dizel katkısı", "Benzin motorin", "Market", "CAT65", "CAT6 POE SWITCH"):
            with self.subTest(text=text):
                self.assertIsNone(suggest(text, "2025-01-01"))


class ValidationTests(unittest.TestCase):
    def test_rounded_vat(self):
        self.assertEqual(validate_receipt(receipt()), [])

    def test_zero(self):
        doc = receipt()
        doc.update(subtotal=800, vat_total=0, lines=[dict(line_total=800, vat_rate=0)])
        self.assertEqual(validate_receipt(doc), [])

    def test_mixed_rates(self):
        doc = receipt()
        doc.update(subtotal=200, vat_total=30, grand_total=230,
                   lines=[dict(line_total=100, vat_rate=10), dict(line_total=100, vat_rate=20)])
        self.assertEqual(validate_receipt(doc), [])

    def test_document_discount(self):
        doc = receipt()
        doc.update(subtotal=90, vat_total=18, grand_total=108, discount_total=10,
                   lines=[dict(line_total=100, vat_rate=20)])
        self.assertEqual(validate_receipt(doc), [])

    def test_legacy(self):
        doc = receipt()
        doc.update(subtotal=100, vat_total=18, grand_total=118,
                   lines=[dict(line_total=100, vat_rate=18)])
        self.assertTrue(validate_receipt(doc))
        doc["invoice_date"] = "2023-07-09"
        self.assertEqual(validate_receipt(doc), [])

    def test_invalid_or_missing(self):
        for key, value in (("grand_total", None), ("subtotal", 800), ("vat_total", "NaN"),
                           ("vat_total", 50), ("lines", []), ("withholding_total", 3)):
            doc = receipt()
            doc[key] = value
            self.assertTrue(validate_receipt(doc))

    def test_per_row(self):
        for key, value in (("vat_rate", None), ("vat_rate", 33), ("vat_rate", "10"),
                           ("vat_amount", 55), ("line_total", None), ("line_total", "Infinity")):
            doc = receipt()
            doc["lines"][0][key] = value
            self.assertTrue(validate_receipt(doc))

    def test_decimal_and_optional_amount(self):
        doc = receipt()
        doc["lines"] = [dict(line_total=Decimal("666.67"), vat_rate=Decimal("20.00"))]
        self.assertEqual(validate_receipt(doc), [])


if __name__ == "__main__":
    unittest.main()
