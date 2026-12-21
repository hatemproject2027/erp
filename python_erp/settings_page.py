from auth import authorize,hash_password
import json

def save_user(db,actor,username,role,project,password='',active=True):
    authorize(db,actor,action='settings')
    if role not in ('admin','manager','owner') or not username.strip():raise ValueError('بيانات المستخدم غير صالحة')
    if role=='manager' and not db.execute('SELECT id FROM projects WHERE id=?',(project,)).fetchone():raise ValueError('اختر مشروعًا للمدير')
    target=db.execute('SELECT * FROM users WHERE username=?',(username.strip(),)).fetchone()
    if target and target['id']==actor:raise ValueError('لا يمكن تعديل حسابك الإداري من هذه الشاشة')
    digest=hash_password(password) if password else (target['password_hash'] if target else None)
    if not digest:raise ValueError('كلمة المرور مطلوبة للمستخدم الجديد')
    with db:
        db.execute('INSERT INTO users(username,password_hash,role,project_id,active) VALUES(?,?,?,?,?) ON CONFLICT(username) DO UPDATE SET password_hash=excluded.password_hash,role=excluded.role,project_id=excluded.project_id,active=excluded.active',(username.strip(),digest,role,project if role=='manager' else None,int(active)))
        db.execute('INSERT INTO audit_log(actor,action,after_data) VALUES(?,?,?)',(actor,'save_user',json.dumps({'username':username,'role':role,'project':project,'active':active})))

def settings_page(db,user):
    import streamlit as st
    import pandas as pd
    authorize(db,user['id'],action='settings')
    tabs=st.tabs(['المستخدمون','المشروعات والإقفال','سجل التدقيق','النسخ الاحتياطي','دليل الحسابات'])
    with tabs[0]:
        st.dataframe(pd.DataFrame([dict(r) for r in db.execute('SELECT id,username,role,project_id,active FROM users')]),hide_index=True)
        with st.form('users'):
            name=st.text_input('اسم المستخدم');password=st.text_input('كلمة المرور الجديدة (اتركها فارغة للإبقاء عليها)',type='password')
            role=st.selectbox('الدور',['manager','admin','owner']);projects=[dict(row) for row in db.execute('SELECT * FROM projects').fetchall()]
            project=st.selectbox('مشروع المدير',projects,format_func=lambda p:p['name'])['id'];active=st.checkbox('حساب فعال',True)
            if st.form_submit_button('حفظ المستخدم'):
                try:save_user(db,user['id'],name,role,project,password,active);st.rerun()
                except (ValueError,PermissionError) as exc:st.error(str(exc))
    with tabs[1]:
        projects=[dict(row) for row in db.execute('SELECT * FROM projects').fetchall()];p=st.selectbox('المشروع',projects,format_func=lambda x:x['name'])
        with st.form('project_settings'):
            name=st.text_input('اسم المشروع',p['name']);budget=st.text_input('الموازنة بالجنيه',str(p['budget_cents']//100));lock=st.text_input('تاريخ الإقفال YYYY-MM-DD (فارغ لفتح الفترة)',p['lock_date'] or '')
            if st.form_submit_button('حفظ الإعدادات'):
                try:
                    from accounting_engine import cents
                    from datetime import date
                    if lock:date.fromisoformat(lock)
                    if not name.strip():raise ValueError('الاسم مطلوب')
                    with db:
                        db.execute('UPDATE projects SET name=?,budget_cents=?,lock_date=? WHERE id=?',(name,cents(budget),lock or None,p['id']))
                        db.execute('INSERT INTO audit_log(actor,action,entity_id,after_data) VALUES(?,?,?,?)',(user['id'],'project_settings',p['id'],json.dumps({'name':name,'lock':lock,'budget':budget})))
                    st.success('تم الحفظ')
                except ValueError as exc:st.error(str(exc))
    with tabs[2]:st.dataframe(pd.DataFrame([dict(r) for r in db.execute('SELECT * FROM audit_log ORDER BY id DESC LIMIT 500')]),hide_index=True)
    with tabs[3]:
        from backup import create_backup
        st.info('النسخة تضم لقطة SQLite متسقة وجميع المرفقات المسجلة. خزّنها في مكان آمن.')
        if st.button('تجهيز نسخة احتياطية'):
            try:
                content=create_backup(db,user['id'])
                st.download_button('تنزيل قاعدة البيانات والمرفقات ZIP',content,file_name='haten-erp-backup.zip',mime='application/zip')
            except (ValueError,OSError,PermissionError) as exc:st.error(str(exc))

    with tabs[4]:
        from chart_of_accounts import chart_panel
        chart_panel(db,user)
