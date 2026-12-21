from decimal import Decimal,InvalidOperation
from datetime import date
import json
from auth import authorize

def cents(value):
    try:
        amount=Decimal(str(value))
        if not amount.is_finite() or amount<0 or amount!=amount.quantize(Decimal('.01')): raise ValueError('مبلغ غير صالح')
        result=int(amount*100)
        if result>999999999999999999: raise ValueError('المبلغ أكبر من الحد')
        return result
    except InvalidOperation as exc: raise ValueError('مبلغ غير صالح') from exc

def save_entry(db,actor,project,entry_date,description,lines,opening=False,stock=None):
    authorize(db,actor,project,'create');date.fromisoformat(entry_date)
    if opening:authorize(db,actor,project,'settings')
    if not description.strip() or len(lines)<2: raise ValueError('البيان وطرفا القيد مطلوبان')
    values=[(int(l['account_id']),cents(l['debit']),cents(l['credit'])) for l in lines]
    if any((d>0)==(c>0) for _,d,c in values) or sum(d-c for _,d,c in values)!=0: raise ValueError('القيد غير متزن')
    with db:
        db.execute('BEGIN IMMEDIATE')
        lock=db.execute('SELECT lock_date FROM projects WHERE id=?',(project,)).fetchone()
        if not lock: raise ValueError('مشروع غير موجود')
        if lock[0] and entry_date<=lock[0]: raise ValueError('الفترة مغلقة')
        for a,_,_ in values:
            if not db.execute('SELECT id FROM accounts WHERE id=? AND level=4 AND active=1',(a,)).fetchone(): raise ValueError('حساب غير صالح')
        if opening:
            for account,_,_ in values:
                category=db.execute('SELECT category FROM accounts WHERE id=?',(account,)).fetchone()[0]
                if category not in ('asset','liability','equity'):raise ValueError('القيد الافتتاحي يقتصر على الأصول والالتزامات وحقوق الملكية')
            if db.execute("SELECT 1 FROM journal_entries WHERE project_id=? AND opening=0 AND status='posted' AND date<=?",(project,entry_date)).fetchone():raise ValueError('أدخل الافتتاحي قبل أول حركة مرحلة؛ راجع تاريخ البداية')
        entry=db.execute('INSERT INTO journal_entries(project_id,date,description,created_by,opening) VALUES(?,?,?,?,?)',(project,entry_date,description,actor,int(opening))).lastrowid
        db.executemany('INSERT INTO journal_lines(entry_id,account_id,debit_cents,credit_cents) VALUES(?,?,?,?)',[(entry,*v) for v in values])
        if stock:
            item=db.execute('SELECT id FROM inventory_items WHERE id=? AND project_id=?',(stock['item_id'],project)).fetchone()
            if not item:raise ValueError('الصنف لا يتبع المشروع')
            if stock['value_cents']!=sum(d for _,d,c in values):raise ValueError('قيمة المخزون لا تطابق القيد')
            db.execute('INSERT INTO inventory_intents(entry_id,item_id,direction,quantity_milli,value_cents) VALUES(?,?,?,?,?)',(entry,stock['item_id'],stock['direction'],stock['quantity_milli'],stock['value_cents']))
        db.execute('INSERT INTO audit_log(actor,action,entity_id,after_data) VALUES(?,?,?,?)',(actor,'create_entry',entry,json.dumps(lines)))
    return entry

def post_entry(db,actor,entry):
    with db:
        db.execute('BEGIN IMMEDIATE')
        e=db.execute('SELECT * FROM journal_entries WHERE id=?',(entry,)).fetchone()
        if not e: raise ValueError('القيد غير موجود')
        authorize(db,actor,e['project_id'],'post')
        lock=db.execute('SELECT lock_date FROM projects WHERE id=?',(e['project_id'],)).fetchone()[0]
        if lock and e['date']<=lock: raise ValueError('الفترة مغلقة')
        if e['status']!='draft': raise ValueError('القيد ليس مسودة')
        n,d,c=db.execute('SELECT count(*),sum(debit_cents),sum(credit_cents) FROM journal_lines WHERE entry_id=?',(entry,)).fetchone()
        if n<2 or d!=c or not d: raise ValueError('قيد غير متزن')
        from inventory_engine import apply_stock
        apply_stock(db,e)
        number=e['entry_no'] or db.execute('SELECT coalesce(max(entry_no),0)+1 FROM journal_entries WHERE project_id=?',(e['project_id'],)).fetchone()[0]
        db.execute("UPDATE journal_entries SET status='posted',entry_no=?,version=version+1 WHERE id=?",(number,entry))
        db.execute('INSERT INTO audit_log(actor,action,entity_id) VALUES(?,?,?)',(actor,'post_entry',entry))

def list_entries(db,actor,project):
    authorize(db,actor,project)
    return [dict(r) for r in db.execute("SELECT * FROM journal_entries WHERE project_id=? AND status<>'deleted' ORDER BY date DESC,id DESC",(project,))]


def manage_entry(db,actor,entry_id,action,description=None,expected_version=None):
    if action not in ('edit','delete','unpost'):raise ValueError('عملية غير صالحة')
    with db:
        db.execute('BEGIN IMMEDIATE')
        entry=db.execute('SELECT * FROM journal_entries WHERE id=?',(entry_id,)).fetchone()
        if not entry:raise ValueError('القيد غير موجود')
        authorize(db,actor,entry['project_id'],'settings')
        if entry['status']=='deleted':raise ValueError('القيد محذوف')
        lock=db.execute('SELECT lock_date FROM projects WHERE id=?',(entry['project_id'],)).fetchone()[0]
        if lock and entry['date']<=lock:raise ValueError('الفترة مغلقة')
        if expected_version is None or entry['version']!=expected_version:raise ValueError('تعارض نسخة القيد؛ حدّث الصفحة')
        if action=='edit':
            if entry['status']!='draft' or not description or not description.strip():raise ValueError('التعديل لمسودة ذات بيان صحيح فقط')
            db.execute('UPDATE journal_entries SET description=?,version=version+1 WHERE id=?',(description.strip(),entry_id))
        else:
            if entry['status']=='posted':
                if action=='delete':raise ValueError('ألغِ ترحيل القيد أولًا')
                intent=db.execute('SELECT * FROM inventory_intents WHERE entry_id=?',(entry_id,)).fetchone()
                if intent:
                    movement=db.execute('SELECT * FROM inventory_movements WHERE entry_id=? ORDER BY id DESC LIMIT 1',(entry_id,)).fetchone()
                    last=db.execute('SELECT max(id) FROM inventory_movements WHERE item_id=?',(intent['item_id'],)).fetchone()[0]
                    if not movement or last!=movement['id']:raise ValueError('ألغِ الحركات المخزنية اللاحقة أولًا لحماية متوسط التكلفة')
                    db.execute('UPDATE inventory_items SET quantity_milli=quantity_milli-?,value_cents=value_cents-? WHERE id=?',(movement['quantity_milli'],movement['value_cents'],intent['item_id']))
                    db.execute('DELETE FROM inventory_movements WHERE id=?',(movement['id'],))
                db.execute("UPDATE journal_entries SET status='draft',version=version+1 WHERE id=?",(entry_id,))
            elif action=='unpost':raise ValueError('القيد ليس مرحلًا')
            if action=='delete':db.execute("UPDATE journal_entries SET status='deleted',version=version+1 WHERE id=?",(entry_id,))
        after=db.execute('SELECT * FROM journal_entries WHERE id=?',(entry_id,)).fetchone()
        db.execute('INSERT INTO audit_log(actor,action,entity_id,before_data,after_data) VALUES(?,?,?,?,?)',(actor,action,entry_id,json.dumps(dict(entry)),json.dumps(dict(after))))

def edit_draft_lines(db,actor,entry_id,version,entry_date,description,lines):
    date.fromisoformat(entry_date)
    if not description.strip() or len(lines)<2:raise ValueError('البيان وطرفا القيد مطلوبان')
    values=[(int(l['account_id']),cents(l['debit']),cents(l['credit'])) for l in lines]
    if any((d>0)==(c>0) for _,d,c in values) or sum(d-c for _,d,c in values):raise ValueError('القيد غير متزن')
    with db:
        db.execute('BEGIN IMMEDIATE')
        entry=db.execute('SELECT * FROM journal_entries WHERE id=?',(entry_id,)).fetchone()
        if not entry:raise ValueError('القيد غير موجود')
        authorize(db,actor,entry['project_id'],'settings')
        if entry['status']!='draft' or entry['version']!=version:raise ValueError('القيد ليس مسودة أو النسخة تغيرت')
        lock=db.execute('SELECT lock_date FROM projects WHERE id=?',(entry['project_id'],)).fetchone()[0]
        if lock and min(entry_date,entry['date'])<=lock:raise ValueError('الفترة مغلقة')
        if db.execute('SELECT 1 FROM inventory_intents WHERE entry_id=?',(entry_id,)).fetchone():raise ValueError('عدّل حركة المخزون بإلغاء المسودة وإنشاء حركة جديدة لضمان اتساق الكمية والتكلفة')
        for account,_,_ in values:
            if not db.execute('SELECT id FROM accounts WHERE id=? AND level=4 AND active=1',(account,)).fetchone():raise ValueError('حساب غير صالح')
        if entry['opening']:
            for account,_,_ in values:
                if db.execute('SELECT category FROM accounts WHERE id=?',(account,)).fetchone()[0] not in ('asset','liability','equity'):raise ValueError('الافتتاحي لا يسمح بحسابات النتيجة')
        before=[dict(r) for r in db.execute('SELECT * FROM journal_lines WHERE entry_id=?',(entry_id,))]
        db.execute('DELETE FROM journal_lines WHERE entry_id=?',(entry_id,))
        db.executemany('INSERT INTO journal_lines(entry_id,account_id,debit_cents,credit_cents) VALUES(?,?,?,?)',[(entry_id,*v) for v in values])
        db.execute('UPDATE journal_entries SET date=?,description=?,version=version+1 WHERE id=?',(entry_date,description.strip(),entry_id))
        db.execute('INSERT INTO audit_log(actor,action,entity_id,before_data,after_data) VALUES(?,?,?,?,?)',(actor,'edit_lines',entry_id,json.dumps({'entry':dict(entry),'lines':before}),json.dumps({'date':entry_date,'description':description,'lines':lines})))
