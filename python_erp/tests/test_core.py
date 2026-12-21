import sqlite3,unittest
from database import initialize
from accounting_engine import save_entry,post_entry,list_entries
class CoreTests(unittest.TestCase):
 def setUp(self):
  self.db=sqlite3.connect(':memory:');self.db.row_factory=sqlite3.Row;initialize(self.db)
  self.db.execute("INSERT INTO users(id,username,password_hash,role,project_id) VALUES(1,'manager','unused','manager',1),(2,'owner','unused','owner',NULL),(3,'admin','unused','admin',NULL)");self.db.commit()
  self.accounts=[r[0] for r in self.db.execute('SELECT id FROM accounts WHERE level=4 LIMIT 2')]
  self.lines=[{'account_id':self.accounts[0],'debit':'100.25','credit':'0'},{'account_id':self.accounts[1],'debit':'0','credit':'100.25'}]
 def tearDown(self):self.db.close()
 def test_manager_can_post(self):
  entry=save_entry(self.db,1,1,'2026-12-21','test',self.lines);post_entry(self.db,1,entry)
  self.assertEqual(list_entries(self.db,1,1)[0]['status'],'posted')
 def test_isolation(self):
  with self.assertRaises(PermissionError):list_entries(self.db,1,2)
 def test_owner_readonly(self):
  with self.assertRaises(PermissionError):save_entry(self.db,2,1,'2026-12-21','test',self.lines)
 def test_unbalanced(self):
  self.lines[0]['debit']='99'
  with self.assertRaises(ValueError):save_entry(self.db,1,1,'2026-12-21','test',self.lines)
 def test_lock(self):
  self.db.execute("UPDATE projects SET lock_date='2026-12-31' WHERE id=1");self.db.commit()
  with self.assertRaises(ValueError):save_entry(self.db,1,1,'2026-12-21','test',self.lines)
if __name__=='__main__':unittest.main()
