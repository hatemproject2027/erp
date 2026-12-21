import unittest
from financial_statements import income_breakdown,financial_ratios
class StatementTests(unittest.TestCase):
 def row(self,code,category,debit=0,credit=0):return {'code':code,'category':category,'debit':debit,'credit':credit,'closing':debit-credit,'opening':0}
 def test_income_detail(self):
  rows=[self.row('4110','revenue',credit=100000),self.row('4910','revenue',credit=5000),self.row('5110','expense',debit=40000),self.row('6110','expense',debit=5000),self.row('6210','expense',debit=10000),self.row('6810','expense',debit=2000),self.row('6910','expense',debit=3000)]
  result=income_breakdown(rows)
  self.assertEqual(result[0]['قروش'],100000)
  self.assertEqual(result[2]['قروش'],60000)
  self.assertEqual(result[-1]['قروش'],45000)
 def test_empty_ratios(self):self.assertTrue(all(r['القيمة'] is None for r in financial_ratios([])))
 def test_current_ratio(self):
  result=financial_ratios([self.row('1710','asset',debit=10000),self.row('2310','liability',credit=5000)])
  self.assertEqual(result[0]['القيمة'],'2.0000')
