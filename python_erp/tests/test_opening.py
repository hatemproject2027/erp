import test_core
from accounting_engine import save_entry,post_entry
from financial_statements import trial_balance
class OpeningTests(test_core.CoreTests):
 def test_opening_excluded_from_movement(self):
  e=save_entry(self.db,3,1,'2026-01-01','opening',self.lines,opening=True);post_entry(self.db,3,e)
  rows=trial_balance(self.db,2,1,'2026-01-01','2026-12-31')
  self.assertEqual(sum(r['debit'] for r in rows),0)
  self.assertEqual(sum(abs(r['opening']) for r in rows),20050)
 def test_opening_income_rejected(self):
  account=self.db.execute("SELECT id FROM accounts WHERE code='4110'").fetchone()[0]
  self.lines[1]['account_id']=account
  with self.assertRaises(ValueError):save_entry(self.db,3,1,'2026-01-01','invalid opening',self.lines,opening=True)
