import test_core
from chart_of_accounts import save_account,delete_account
from accounting_engine import save_entry
class ChartTests(test_core.CoreTests):
 def test_add_leaf(self):
  parent=self.db.execute("SELECT id FROM accounts WHERE code='171'").fetchone()[0]
  save_account(self.db,3,'1711','خزنة فرعية','asset',parent,'operating')
  self.assertEqual(self.db.execute("SELECT level FROM accounts WHERE code='1711'").fetchone()[0],4)
 def test_prevent_used_delete(self):
  save_entry(self.db,1,1,'2026-12-21','used',self.lines)
  with self.assertRaises(ValueError):delete_account(self.db,3,self.accounts[0])
 def test_manager_cannot_manage_chart(self):
  with self.assertRaises(PermissionError):delete_account(self.db,1,self.accounts[0])
 def test_parent_mismatch(self):
  parent=self.db.execute("SELECT id FROM accounts WHERE code='171'").fetchone()[0]
  with self.assertRaises(ValueError):save_account(self.db,3,'1611','wrong','asset',parent)
