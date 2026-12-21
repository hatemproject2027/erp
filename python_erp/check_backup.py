import sqlite3,tempfile,io,zipfile
from pathlib import Path
from unittest.mock import patch
import backup
from database import initialize
with tempfile.TemporaryDirectory() as folder:
 path=Path(folder);db=sqlite3.connect(path/'original.db');db.row_factory=sqlite3.Row;initialize(db)
 db.execute("INSERT INTO users(id,username,password_hash,role) VALUES(1,'admin','unused','admin')");db.commit()
 with patch.object(backup,'DATA',path):content=backup.create_backup(db,1)
 with zipfile.ZipFile(io.BytesIO(content)) as archive:(path/'restored.db').write_bytes(archive.read('haten_erp.db'))
 restored=sqlite3.connect(path/'restored.db')
 assert restored.execute('PRAGMA integrity_check').fetchone()[0]=='ok'
 assert restored.execute('SELECT count(*) FROM projects').fetchone()[0]==5
 restored.close();db.close()
print('Backup snapshot integrity check passed')
