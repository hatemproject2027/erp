import io,sqlite3,tempfile,zipfile
from pathlib import Path
from auth import authorize
from database import DATA

def create_backup(db,actor):
    authorize(db,actor,action='settings')
    # All attachment writers acquire BEGIN IMMEDIATE before touching files.
    # Freeze writes using a separate connection while the read connection backs up.
    database_path=db.execute('PRAGMA database_list').fetchone()[2]
    if not database_path:raise ValueError('النسخ الاحتياطي يتطلب قاعدة بيانات ملفية')
    result=io.BytesIO()
    with tempfile.TemporaryDirectory() as folder:
        guard=sqlite3.connect(database_path,timeout=30)
        snapshot=sqlite3.connect(str(Path(folder)/'haten_erp.db'))
        try:
            guard.execute('BEGIN IMMEDIATE')
            db.backup(snapshot);snapshot.close()
            with zipfile.ZipFile(result,'w',zipfile.ZIP_DEFLATED) as archive:
                archive.write(Path(folder)/'haten_erp.db','haten_erp.db')
                for row in db.execute('SELECT path FROM journal_attachments'):
                    path=(DATA/row[0]).resolve()
                    if not path.is_relative_to((DATA/'attachments').resolve()):raise ValueError('مسار مرفق غير صالح')
                    archive.write(path,row[0])
        finally:
            guard.rollback();guard.close();snapshot.close()
    with db:db.execute('INSERT INTO audit_log(actor,action) VALUES(?,?)',(actor,'create_backup'))
    return result.getvalue()
