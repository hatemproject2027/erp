from decimal import Decimal,ROUND_HALF_UP
from auth import authorize

def quantity(value):
    v=Decimal(str(value))
    if not v.is_finite() or v<=0 or v!=v.quantize(Decimal('.001')):raise ValueError('الكمية موجبة وبحد أقصى 3 منازل')
    return int(v*1000)

def issue_cost(stock_quantity,stock_value,requested):
    if requested<=0 or requested>stock_quantity:raise ValueError('رصيد المخزون غير كافٍ')
    if requested==stock_quantity:return stock_value
    return int((Decimal(stock_value)*requested/stock_quantity).quantize(Decimal('1'),rounding=ROUND_HALF_UP))

def add_item(db,actor,project,name,unit):
    authorize(db,actor,project,'settings')
    if not name.strip() or not unit.strip():raise ValueError('اسم الصنف ووحدة القياس مطلوبان')
    with db:
        item=db.execute('INSERT INTO inventory_items(project_id,name,unit) VALUES(?,?,?)',(project,name.strip(),unit.strip())).lastrowid
        db.execute('INSERT INTO audit_log(actor,action,entity_id) VALUES(?,?,?)',(actor,'add_item',item))
    return item

def list_items(db,actor,project):
    authorize(db,actor,project)
    return [dict(r) for r in db.execute('SELECT * FROM inventory_items WHERE project_id=? ORDER BY name',(project,))]

def apply_stock(db,entry):
    intent=db.execute('SELECT * FROM inventory_intents WHERE entry_id=?',(entry['id'],)).fetchone()
    if not intent:return
    item=db.execute('SELECT * FROM inventory_items WHERE id=? AND project_id=?',(intent['item_id'],entry['project_id'])).fetchone()
    if not item:raise ValueError('الصنف لا يتبع المشروع')
    q,v=intent['quantity_milli'],intent['value_cents']
    if intent['direction']=='out':
        if issue_cost(item['quantity_milli'],item['value_cents'],q)!=v:raise ValueError('تغير متوسط التكلفة؛ أعد إنشاء مسودة الصرف بالسعر الحالي')
        q,v=-q,-v
    db.execute('UPDATE inventory_items SET quantity_milli=quantity_milli+?,value_cents=value_cents+? WHERE id=?',(q,v,item['id']))
    db.execute('INSERT INTO inventory_movements(project_id,item_id,entry_id,quantity_milli,value_cents) VALUES(?,?,?,?,?)',(entry['project_id'],item['id'],entry['id'],q,v))
