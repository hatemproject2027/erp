import test_core
from chat_system import send_message,messages
from financial_statements import trial_balance
from settings_page import save_user
from accounting_engine import save_entry,post_entry
class FeatureTests(test_core.CoreTests):
 def test_chat_scope(self):
  send_message(self.db,2,1,'Owner can chat')
  self.assertEqual(messages(self.db,1,1)[0]['sender_role'],'owner')
  with self.assertRaises(PermissionError):messages(self.db,1,2)
 def test_manager_cannot_report(self):
  with self.assertRaises(PermissionError):trial_balance(self.db,1,1,'2026-01-01','2026-12-31')
 def test_report_balance(self):
  e=save_entry(self.db,1,1,'2026-12-21','entry',self.lines);post_entry(self.db,1,e)
  rows=trial_balance(self.db,2,1,'2026-01-01','2026-12-31')
  self.assertEqual(sum(r['closing'] for r in rows),0)
 def test_owner_cannot_administer(self):
  with self.assertRaises(PermissionError):save_user(self.db,2,'new','manager',1,'long-password-123')
