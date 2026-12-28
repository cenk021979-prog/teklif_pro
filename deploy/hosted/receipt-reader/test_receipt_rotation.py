"""Synthetic rotation checks without the OCR model or third-party data."""
import unittest
from unittest.mock import patch
from types import SimpleNamespace
from receipt_rotation import oriented

GOOD="FIS NO:1\nPOMPA NO:2\n1,00 LT X 24,00\nMOTORIN %20 *24,00\nKDV *4,00\nTOPLAM *24,00"


class Orientation(unittest.TestCase):
    def run_image(self,orientation,doc=GOOD):
        calls=[]
        image=SimpleNamespace(height=8,width=6)
        fake=SimpleNamespace(asarray=lambda _:orientation,
            ascontiguousarray=lambda v:v,rot90=lambda v,k:(v+k)%4)
        def engine(k):
            calls.append(k)
            return SimpleNamespace(boxes=[],text=doc if k==0 else "X")
        with patch.dict("sys.modules",{"numpy":fake}):
            actual=oriented(engine,image,lambda r:r.text)
        self.assertEqual(actual,doc)
        return calls

    def test_all_four(self):
        for angle in range(4):
            self.assertLessEqual(len(self.run_image(angle)),4)

    def test_upright(self):
        self.assertEqual(self.run_image(0),[0])

    def test_invoice(self):
        self.assertEqual(self.run_image(0,"E-FATURA NO:12345"),[0])
