import unittest
from retail_receipt import parse_retail


def receipt(s):
    return parse_retail("SATIŞ FİŞİ\nFİŞ NO: 123\n" + s)


class RetailTests(unittest.TestCase):
    def test_mixed_rates_and_multiple_payments(self):
        doc = receipt("MARKET\nEKMEK %1 *10,10\nSABUN %20 *120,00\nTOPKDV *20,10\nTOPLAM *130,10\nNAKİT *100,00\nK.KARTI *30,10")
        self.assertEqual(doc['expense_category'], 'diger')
        self.assertEqual(doc['vat_total'], '20.10')
        self.assertEqual(doc['subtotal'], '110.00')
        self.assertEqual(doc['grand_total'], '130.10')
        self.assertEqual([x['vat_rate'] for x in doc['lines']], ['1', '20'])
        self.assertEqual([x['line_total'] for x in doc['lines']], ['10.00', '100.00'])
        self.assertFalse(doc['_warnings'])

    def test_restaurant(self):
        doc = receipt("ÖRNEK LOKANTA\n2 ADET X 110,00\nÖğle menüsü 10% 220,00 TL\nKDV 20,00\nTOPLAM 220,00\nKREDİ KARTI *220,00")
        self.assertEqual(doc['expense_category'], 'yemek')
        self.assertEqual(doc['lines'][0]['description'], 'Öğle menüsü')
        self.assertEqual(doc['lines'][0]['quantity'], '2')
        self.assertEqual(doc['lines'][0]['unit_price'], '100.00')
        self.assertIsNone(doc['lines'][0]['product_id'])

    def test_hardware(self):
        doc = receipt("NALBUR\n5 X 240,00 Dübel % 20 *1.200,00\nTOPLAM KDV *200,00\nGENEL TOPLAM *1.200,00")
        self.assertEqual(doc['expense_category'], 'hirdavat')
        self.assertEqual(doc['lines'][0]['description'], 'Dübel')
        self.assertEqual(doc['lines'][0]['quantity'], '5')
        self.assertEqual(doc['lines'][0]['unit_price'], '200.00')

    def test_other_expenses(self):
        for label, category in [('Kablo', 'malzeme'), ('Pense', 'el_aleti'), ('Tamir', 'tamir'), ('Servis bedeli', 'servis_ucreti')]:
            doc = receipt(label + " %20 *12,00\nTOPLAM *12,00")
            self.assertEqual(doc['expense_category'], category)
            self.assertEqual(doc['vat_total'], '2.00')
            self.assertTrue(doc['_warnings'])

    def test_missing_rates_never_guess(self):
        for suffix in ('', ' %33', ' %8'):
            doc = receipt(f"YEMEK{suffix} *110,00\nTOPLAM *110,00")
            self.assertIsNone(doc['lines'][0]['vat_rate'])
            self.assertIsNone(doc['lines'][0]['line_total'])
            self.assertIsNone(doc['vat_total'])
            self.assertTrue(doc['_warnings'])

    def test_no_global_rate_for_mixed_items(self):
        doc = receipt("EKMEK *10,10\nSABUN %20 *120,00\nKDV *20,10\nTOPLAM *130,10")
        self.assertEqual([x['vat_rate'] for x in doc['lines']], [None, '20'])
        self.assertTrue(doc['_warnings'])

    def test_ambiguous_amounts(self):
        for fragment in ("TOPLAM *25,00", "TOPLAM *24,00\nTOPLAM *25,00",
                         "İNDİRİM *4,00\nTOPLAM *20,00"):
            doc = receipt("Vida %20 *24,00\n" + fragment)
            self.assertFalse(doc["lines"])
            self.assertTrue(doc["_warnings"])

    def test_compact_print(self):
        doc = receipt("Soda 0,33 %20*24,00\nTOPKDV*4,00\nTOPLAM*24,00")
        self.assertEqual(doc['lines'][0]['vat_rate'], '20')
        self.assertEqual(doc['lines'][0]['line_total'], '20.00')
        self.assertFalse(doc['_warnings'])

    def test_tax_disagreement(self):
        doc = receipt("Vida %20 *24,00\nKDV *2,00\nTOPLAM *24,00")
        self.assertTrue(doc["_warnings"])
        self.assertEqual(doc["vat_total"], "2.00")

    def test_skip_other_documents(self):
        for kind in ("FATURA NO", "E-ARŞİV", "İADE", "POMPA NO", "UTTS", "MOTORİN", "USD", "TEST FİŞİ"):
            self.assertIsNone(receipt(kind + "\nÖrnek %20 *12,00\nTOPLAM *12,00"))
        self.assertIsNone(parse_retail("Örnek %20 *12,00\nTOPLAM *12,00"))
        self.assertIsNone(receipt("KREDİ KARTI *12,00"))


if __name__ == "__main__":
    unittest.main()
