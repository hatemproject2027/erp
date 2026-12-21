import test_core
from accounting_engine import save_entry,post_entry
from cash_flow import indirect_cash_flow
class CashFlowTests(test_core.CoreTests):
 def record(self,debit,credit,value):
  ids=[self.db.execute('SELECT id FROM accounts WHERE code=?',(c,)).fetchone()[0] for c in (debit,credit)]
  e=save_entry(self.db,3,1,'2026-12-21','cashflow',[{'account_id':ids[0],'debit':value,'credit':'0'},{'account_id':ids[1],'debit':'0','credit':value}]);post_entry(self.db,3,e)
 def report(self):return indirect_cash_flow(self.db,2,1,'2026-01-01','2026-12-31')
 def test_financing(self):
  self.db.execute("UPDATE accounts SET cash_flow='financing' WHERE code='3110'");self.db.commit();self.record('1710','3110','100')
  r=self.report();self.assertEqual(r['flows']['financing'],10000);self.assertEqual(r['difference'],0)
 def test_noncash_expense_adjustment(self):
  self.record('6210','1190','10');r=self.report()
  self.assertEqual(r['profit'],-1000);self.assertEqual(r['noncash_adjustment'],1000);self.assertEqual(r['difference'],0)
 def test_unclassified_visible(self):
  self.record('1710','3110','100');r=self.report();self.assertIn('3110',r['unclassified']);self.assertEqual(r['difference'],10000)
 def test_cash_sale(self):
  self.record('1710','4110','100');r=self.report();self.assertEqual(r['flows']['operating'],10000);self.assertEqual(r['difference'],0)
