import os, sqlite3
from pathlib import Path
DATA=Path(os.environ.get('HATEN_DATA_DIR','./data'))
def connect():
    DATA.mkdir(parents=True,exist_ok=True)
    db=sqlite3.connect(DATA/'haten_erp.db',timeout=30)
    db.row_factory=sqlite3.Row
    db.execute('PRAGMA foreign_keys=ON')
    db.execute('PRAGMA journal_mode=WAL')
    return db

def initialize(db):
    db.executescript(Path(__file__).with_name('schema.sql').read_text(encoding='utf-8-sig'))
    names=['المتاجرة العقارية','التطوير العقاري','الحديد والأسمنت','أتيليه الأفراح','ملعب كرة القدم']
    db.executemany('INSERT OR IGNORE INTO projects(id,name) VALUES(?,?)',enumerate(names,1))
    roots=[('1','الأصول','asset'),('2','الالتزامات','liability'),('3','حقوق الملكية','equity'),('4','الإيرادات','revenue'),('5','التكلفة','expense'),('6','المصروفات','expense'),('8','الدخل الشامل الآخر','oci')]
    for code,name,category in roots:
        db.execute('INSERT OR IGNORE INTO accounts(code,name,level,category) VALUES(?,?,1,?)',(code,name,category))
    leaves=[('1110','الأراضي','asset'),('1190','مجمع الإهلاك','asset'),('1510','المخزون','asset'),('1530','أعمال تحت التنفيذ','asset'),('1610','العملاء','asset'),('1710','الخزنة','asset'),('1720','البنوك','asset'),('2310','الموردون','liability'),('2340','دفعات العملاء','liability'),('2350','القيمة المضافة','liability'),('2360','الخصم والتحصيل','liability'),('3110','رأس المال','equity'),('3410','الأرباح المرحلة','equity'),('4110','إيرادات النشاط','revenue'),('5110','تكلفة المبيعات','expense'),('6210','المصروفات الإدارية','expense'),('6810','التمويل','expense'),('6910','ضريبة الدخل','expense'),('8110','الدخل الشامل الآخر','oci')]
    for code,name,category in leaves:
        for level in (2,3,4):
            prefix=code[:level]
            parent=db.execute('SELECT id FROM accounts WHERE code=?',(prefix[:-1],)).fetchone()[0]
            db.execute('INSERT OR IGNORE INTO accounts(code,name,parent_id,level,category) VALUES(?,?,?,?,?)',(prefix,name if level==4 else f'مجموعة {prefix}',parent,level,category))
    db.commit()
