import test_core
from accounting_engine import save_entry,post_entry,manage_entry,list_entries
class WorkflowTests(test_core.CoreTests):
 def test_admin_repost_preserves_number(self):
  entry=save_entry(self.db,1,1,'2026-12-21','original',self.lines);post_entry(self.db,1,entry)
  before=list_entries(self.db,3,1)[0]
  manage_entry(self.db,3,entry,'unpost',expected_version=before['version']);post_entry(self.db,3,entry)
  self.assertEqual(list_entries(self.db,3,1)[0]['entry_no'],before['entry_no'])
 def test_manager_cannot_edit(self):
  entry=save_entry(self.db,1,1,'2026-12-21','original',self.lines)
  with self.assertRaises(PermissionError):manage_entry(self.db,1,entry,'edit','changed',1)
 def test_admin_edit_version_and_delete(self):
  entry=save_entry(self.db,1,1,'2026-12-21','original',self.lines)
  manage_entry(self.db,3,entry,'edit','changed',1)
  with self.assertRaises(ValueError):manage_entry(self.db,3,entry,'delete',expected_version=1)
  manage_entry(self.db,3,entry,'delete',expected_version=2)
  self.assertEqual(list_entries(self.db,3,1),[])
