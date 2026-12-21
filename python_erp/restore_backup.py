"""Offline restore: stop Streamlit; validate first, then explicitly --apply."""
import argparse,getpass,shutil,sqlite3,tempfile,zipfile,os
from pathlib import Path,PurePosixPath
from datetime import datetime,timezone
REQUIRED={'projects','users','accounts','journal_entries','journal_lines','journal_attachments','chat_messages','audit_log','settings','inventory_items','inventory_movements','inventory_intents'}
MAX_TOTAL=1024*1024*1024

def validate_backup(source,destination):
    destination=Path(destination)
    with zipfile.ZipFile(source) as archive:
        entries=archive.infolist();names=set();total=0
        for info in entries:
            name=info.filename;path=PurePosixPath(name)
            if '\\' in name or path.is_absolute() or '..' in path.parts or ':' in name or name in names:raise ValueError('مسار ملف ZIP غير آمن أو مكرر')
            if info.is_dir():continue
            if name!='haten_erp.db' and (not path.parts or path.parts[0]!='attachments'):raise ValueError('ملف غير متوقع في النسخة')
            if (info.external_attr>>16)&0o170000==0o120000:raise ValueError('روابط رمزية غير مسموحة')
            names.add(name);total+=info.file_size
            if total>MAX_TOTAL:raise ValueError('حجم النسخة يتجاوز 1 جيجابايت')
        if 'haten_erp.db' not in names:raise ValueError('قاعدة البيانات غير موجودة')
        for info in entries:
            if info.is_dir():continue
            target=destination.joinpath(*PurePosixPath(info.filename).parts)
            target.parent.mkdir(parents=True,exist_ok=True)
            with archive.open(info) as src,target.open('wb') as out:shutil.copyfileobj(src,out)
    db=sqlite3.connect(f'file:{(destination/"haten_erp.db").as_posix()}?mode=ro',uri=True)
    try:
        if db.execute('PRAGMA integrity_check').fetchone()[0]!='ok':raise ValueError('قاعدة بيانات تالفة')
        if db.execute('PRAGMA foreign_key_check').fetchone():raise ValueError('فشل سلامة العلاقات')
        tables={r[0] for r in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
        if not REQUIRED<=tables:raise ValueError('مخطط قاعدة البيانات غير متوافق')
        if db.execute("SELECT count(*) FROM users WHERE role='admin' AND active=1").fetchone()[0]<1:raise ValueError('النسخة لا تحتوي مديرًا فعالًا')
        for row in db.execute('SELECT path FROM journal_attachments'):
            p=PurePosixPath(row[0])
            if '\\' in row[0] or p.is_absolute() or '..' in p.parts or not p.parts or p.parts[0]!='attachments' or row[0] not in names:raise ValueError('مرفق مفقود أو مساره غير صالح')
        return {'files':len(names),'size_bytes':total,'projects':db.execute('SELECT count(*) FROM projects').fetchone()[0]}
    finally:db.close()

def main():
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('backup');parser.add_argument('--apply',action='store_true');parser.add_argument('--server-stopped',action='store_true');args=parser.parse_args()
    from database import DATA,connect
    from auth import login
    with tempfile.TemporaryDirectory() as folder:
        print(validate_backup(args.backup,folder))
        if not args.apply:print('Validation only; no live data changed');return
        if not args.server_stopped:raise SystemExit('Stop the application and pass --server-stopped')
        if not (DATA/'haten_erp.db').is_file():raise SystemExit('Initialize the local administrator before restoring')
        db=connect()
        try:
            user=login(db,input('Local administrator: '),getpass.getpass('Password: '))
            if not user or user['role']!='admin':raise SystemExit('Administrator authentication required')
            from backup import create_backup
            safe=DATA.parent/'recovery';safe.mkdir(parents=True,exist_ok=True)
            stamp=datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%S%fZ')
            (safe/f'before-restore-{stamp}.zip').write_bytes(create_backup(db,user['id']))
            db.execute('PRAGMA wal_checkpoint(TRUNCATE)')
        finally:db.close()
        # Keep existing file paths available to the safety snapshot; replace only after validation.
        for path in Path(folder).rglob('*'):
            if path.is_file() and path.name!='haten_erp.db':
                target=DATA/path.relative_to(folder);target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(path,target)
        for suffix in ('-wal','-shm'):(DATA/('haten_erp.db'+suffix)).unlink(missing_ok=True)
        os.replace(Path(folder)/'haten_erp.db',DATA/'haten_erp.db')
        restored=connect()
        try:
            with restored:restored.execute('INSERT INTO audit_log(action,after_data) VALUES(?,?)',('offline_restore',stamp))
        finally:restored.close()
        print('Restore complete; previous data snapshot saved in recovery/')
if __name__=='__main__':main()
