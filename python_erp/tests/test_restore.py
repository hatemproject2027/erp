import io,tempfile,unittest,zipfile,sqlite3
from pathlib import Path
from database import initialize
from restore_backup import validate_backup
class RestoreTests(unittest.TestCase):
 def test_traversal_rejected(self):
  content=io.BytesIO()
  with zipfile.ZipFile(content,'w') as z:z.writestr('../haten_erp.db','bad')
  content.seek(0)
  with tempfile.TemporaryDirectory() as d:
   with self.assertRaises(ValueError):validate_backup(content,d)
 def test_valid_database(self):
  with tempfile.TemporaryDirectory() as d:
   root=Path(d);db=sqlite3.connect(root/'source.db');initialize(db)
   db.execute("INSERT INTO users(username,password_hash,role) VALUES('admin','unused','admin')");db.commit();db.close()
   content=io.BytesIO()
   with zipfile.ZipFile(content,'w') as z:z.write(root/'source.db','haten_erp.db')
   content.seek(0)
   result=validate_backup(content,root/'restore')
   self.assertEqual(result['projects'],5)
 def test_missing_database_rejected(self):
  content=io.BytesIO()
  with zipfile.ZipFile(content,'w') as z:z.writestr('attachments/a.pdf',b'%PDF-')
  content.seek(0)
  with tempfile.TemporaryDirectory() as d:
   with self.assertRaises(ValueError):validate_backup(content,d)
