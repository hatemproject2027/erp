from auth import authorize
import json

def save_account(db,actor,code,name,category,parent_id,flow=None,active=True):
    authorize(db,actor,action='settings')
    if not code.isdigit() or len(code) not in (1,2,3,4) or not name.strip():raise ValueError('أدخل كودًا من 1 إلى 4 أرقام واسمًا صحيحًا')
    if category not in ('asset','liability','equity','revenue','expense','oci'):raise ValueError('تصنيف غير صالح')
    if flow not in (None,'operating','investing','financing'):raise ValueError('تصنيف تدفق غير صالح')
    with db:
        db.execute('BEGIN IMMEDIATE')
        if len(code)>1:
            parent=db.execute('SELECT * FROM accounts WHERE id=?',(parent_id,)).fetchone()
            if not parent or parent['code']!=code[:-1] or parent['category']!=category:raise ValueError('الأب يجب أن يطابق بادئة الكود والتصنيف')
        elif parent_id is not None:raise ValueError('الحساب الجذري بلا أب')
        old=db.execute('SELECT * FROM accounts WHERE code=?',(code,)).fetchone()
        if old and old['category']!=category:
            if db.execute('SELECT 1 FROM journal_lines WHERE account_id=?',(old['id'],)).fetchone() or db.execute('SELECT 1 FROM accounts WHERE parent_id=?',(old['id'],)).fetchone():raise ValueError('لا يمكن تغيير تصنيف حساب مستخدم أو له فروع')
        db.execute('INSERT INTO accounts(code,name,parent_id,level,category,cash_flow,active) VALUES(?,?,?,?,?,?,?) ON CONFLICT(code) DO UPDATE SET name=excluded.name,parent_id=excluded.parent_id,category=excluded.category,cash_flow=excluded.cash_flow,active=excluded.active',(code,name.strip(),parent_id,len(code),category,flow,int(active)))
        db.execute('INSERT INTO audit_log(actor,action,before_data,after_data) VALUES(?,?,?,?)',(actor,'save_account',json.dumps(dict(old)) if old else None,json.dumps({'code':code,'name':name,'category':category,'cash_flow':flow,'active':active})))

def delete_account(db,actor,account_id):
    authorize(db,actor,action='settings')
    with db:
        db.execute('BEGIN IMMEDIATE')
        old=db.execute('SELECT * FROM accounts WHERE id=?',(account_id,)).fetchone()
        if not old:raise ValueError('الحساب غير موجود')
        if db.execute('SELECT 1 FROM journal_lines WHERE account_id=?',(account_id,)).fetchone() or db.execute('SELECT 1 FROM accounts WHERE parent_id=?',(account_id,)).fetchone():raise ValueError('الحساب عليه حركة أو فروع؛ عطّله بدل حذفه')
        db.execute('DELETE FROM accounts WHERE id=?',(account_id,))
        db.execute('INSERT INTO audit_log(actor,action,entity_id,before_data) VALUES(?,?,?,?)',(actor,'delete_account',account_id,json.dumps(dict(old))))

def chart_panel(db,user):
    import streamlit as st
    import pandas as pd
    authorize(db,user['id'],action='settings')
    accounts=[dict(r) for r in db.execute('SELECT * FROM accounts ORDER BY code')]
    st.dataframe(pd.DataFrame(accounts),hide_index=True)
    with st.form('chart_account'):
        code=st.text_input('الكود (الموجود للتعديل أو جديد للإضافة)');name=st.text_input('اسم الحساب')
        category=st.selectbox('التصنيف',['asset','liability','equity','revenue','expense','oci'])
        parent=st.selectbox('الحساب الأب',[None]+accounts,format_func=lambda a:'بدون أب' if a is None else a['code']+' — '+a['name'])
        flow=st.selectbox('تصنيف التدفق النقدي',[None,'operating','investing','financing'],format_func=lambda f:{None:'غير مصنف','operating':'تشغيلي','investing':'استثماري','financing':'تمويلي'}[f])
        active=st.checkbox('الحساب فعال',True)
        if st.form_submit_button('حفظ الحساب'):
            try:save_account(db,user['id'],code,name,category,parent['id'] if parent else None,flow,active);st.rerun()
            except (ValueError,PermissionError) as exc:st.error(str(exc))
    with st.expander('حذف حساب غير مستخدم'):
        target=st.selectbox('الحساب المراد حذفه',accounts,format_func=lambda a:a['code']+' — '+a['name'])
        confirm=st.checkbox('أؤكد حذف الحساب')
        if st.button('حذف الحساب',disabled=not confirm):
            try:delete_account(db,user['id'],target['id']);st.rerun()
            except (ValueError,PermissionError) as exc:st.error(str(exc))
