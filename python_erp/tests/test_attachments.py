import tempfile
from pathlib import Path
from unittest.mock import patch
import test_core
import attachments
from accounting_engine import save_entry
class AttachmentTests(test_core.CoreTests):
 def test_isolation_and_signature(self):
  entry=save_entry(self.db,1,1,'2026-12-21','doc',self.lines)
  with tempfile.TemporaryDirectory() as folder,patch.object(attachments,'DATA',Path(folder)):
   item=attachments.upload_attachment(self.db,1,entry,'doc.pdf',b'%PDF-1.4 test')
   self.assertEqual(attachments.read_attachment(self.db,2,item)[1],b'%PDF-1.4 test')
   with self.assertRaises(PermissionError):attachments.upload_attachment(self.db,2,entry,'x.pdf',b'%PDF-x')
   with self.assertRaises(ValueError):attachments.upload_attachment(self.db,1,entry,'x.png',b'not a png')
   self.db.execute("INSERT INTO users(id,username,password_hash,role,project_id) VALUES(4,'other','unused','manager',2)");self.db.commit()
   with self.assertRaises(PermissionError):attachments.read_attachment(self.db,4,item)
