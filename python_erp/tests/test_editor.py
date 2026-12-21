import test_core
from accounting_engine import save_entry,edit_draft_lines,list_entries
class EditorTests(test_core.CoreTests):
 def test_edit_and_conflict(self):
  e=save_entry(self.db,1,1,'2026-12-21','before',self.lines)
  edit_draft_lines(self.db,3,e,1,'2026-12-22','after',self.lines)
  self.assertEqual(list_entries(self.db,3,1)[0]['version'],2)
  with self.assertRaises(ValueError):edit_draft_lines(self.db,3,e,1,'2026-12-22','stale',self.lines)
 def test_unbalanced_edit_keeps_original(self):
  e=save_entry(self.db,1,1,'2026-12-21','before',self.lines)
  self.lines[0]['debit']='1'
  with self.assertRaises(ValueError):edit_draft_lines(self.db,3,e,1,'2026-12-22','after',self.lines)
  self.assertEqual(list_entries(self.db,3,1)[0]['description'],'before')
