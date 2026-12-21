from datetime import datetime
from auth import authorize
from accounting_engine import cents

def create_booking(db,actor,project,item,start,end,customer,amount,deposit='0'):
    authorize(db,actor,project,'create')
    if project not in (4,5):raise ValueError('الحجوزات للأتيليه والملعب فقط')
    a,b=datetime.fromisoformat(start),datetime.fromisoformat(end)
    if a.tzinfo is not None or b.tzinfo is not None or b<=a:raise ValueError('أدخل بداية ونهاية صحيحتين بتوقيت القاهرة المحلي')
    if not customer.strip():raise ValueError('اسم العميل مطلوب')
    value,security=cents(amount),cents(deposit)
    with db:
        db.execute('BEGIN IMMEDIATE')
        if not db.execute('SELECT id FROM inventory_items WHERE id=? AND project_id=?',(item,project)).fetchone():raise ValueError('الصنف لا يتبع المشروع')
        lock=db.execute('SELECT lock_date FROM projects WHERE id=?',(project,)).fetchone()[0]
        if lock and a.date().isoformat()<=lock:raise ValueError('الفترة مغلقة')
        start,end=a.isoformat(),b.isoformat()
        if db.execute("SELECT 1 FROM bookings WHERE project_id=? AND item_id=? AND status='confirmed' AND start_at<? AND end_at>?",(project,item,end,start)).fetchone():raise ValueError('الفترة تتعارض مع حجز مؤكد')
        booking=db.execute('INSERT INTO bookings(project_id,item_id,start_at,end_at,customer,amount_cents,deposit_cents,created_by) VALUES(?,?,?,?,?,?,?,?)',(project,item,start,end,customer.strip(),value,security,actor)).lastrowid
        db.execute('INSERT INTO audit_log(actor,action,entity_id) VALUES(?,?,?)',(actor,'create_booking',booking))
    return booking

def list_bookings(db,actor,project):
    authorize(db,actor,project)
    return [dict(r) for r in db.execute('SELECT b.*,i.name item_name FROM bookings b JOIN inventory_items i ON i.id=b.item_id WHERE b.project_id=? ORDER BY b.start_at DESC',(project,))]

def cancel_booking(db,actor,booking):
    with db:
        db.execute('BEGIN IMMEDIATE')
        row=db.execute('SELECT * FROM bookings WHERE id=?',(booking,)).fetchone()
        if not row:raise ValueError('الحجز غير موجود')
        authorize(db,actor,row['project_id'],'settings')
        lock=db.execute('SELECT lock_date FROM projects WHERE id=?',(row['project_id'],)).fetchone()[0]
        if lock and row['start_at'][:10]<=lock:raise ValueError('الفترة مغلقة')
        if row['status']!='confirmed':raise ValueError('الحجز ملغى بالفعل')
        db.execute("UPDATE bookings SET status='cancelled' WHERE id=?",(booking,))
        db.execute('INSERT INTO audit_log(actor,action,entity_id) VALUES(?,?,?)',(actor,'cancel_booking',booking))

def booking_page(db,user,project):
    import streamlit as st
    from datetime import date
    from inventory_engine import list_items
    from print_utils import export_controls
    st.subheader('الحجوزات والتأجير')
    st.info('الحجوزات تشغيلية، والمبالغ تعاقدية؛ سجّل القيود والمتحصلات والتأمينات منفصلة في اليومية. جميع الأوقات محلية بتوقيت القاهرة.')
    rows=list_bookings(db,user['id'],project);st.dataframe(rows,hide_index=True)
    confirmed=[r for r in rows if r['status']=='confirmed']
    st.metric('الحجوزات المؤكدة',len(confirmed));st.metric('إجمالي الساعات المحجوزة',str(sum((datetime.fromisoformat(r['end_at'])-datetime.fromisoformat(r['start_at'])).total_seconds()/3600 for r in confirmed)))
    export_controls('حجوزات المشروع',rows)
    items=list_items(db,user['id'],project)
    if user['role']!='owner' and items:
        with st.form('booking'):
            item=st.selectbox('المورد / الصنف',items,format_func=lambda i:i['name'])
            start=st.text_input('البداية YYYY-MM-DDTHH:MM',date.today().isoformat()+'T18:00');end=st.text_input('النهاية YYYY-MM-DDTHH:MM',date.today().isoformat()+'T19:00')
            customer=st.text_input('اسم العميل');amount=st.text_input('القيمة التعاقدية بالجنيه','0.00');deposit=st.text_input('التأمين التعاقدي بالجنيه','0.00')
            if st.form_submit_button('تأكيد الحجز'):
                try:create_booking(db,user['id'],project,item['id'],start,end,customer,amount,deposit);st.rerun()
                except (ValueError,PermissionError) as exc:st.error(str(exc))
    elif not items:st.info('يجب أن يعرّف المدير المورد كصنف أولًا، مثل ملعب 1 أو فستان محدد.')
    if user['role']=='admin' and confirmed:
        target=st.selectbox('حجز للإلغاء',confirmed,format_func=lambda r:f"{r['id']} — {r['customer']}")
        confirm=st.checkbox('تأكيد إلغاء الحجز')
        if st.button('إلغاء الحجز',disabled=not confirm):
            try:cancel_booking(db,user['id'],target['id']);st.rerun()
            except (ValueError,PermissionError) as exc:st.error(str(exc))
