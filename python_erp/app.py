import streamlit as st
import pandas as pd
from inventory_page import inventory_page
from journal_voucher import voucher_panel
from bookings import booking_page
from dashboards import dashboard,consolidated_dashboard
from journal_editor import edit_panel
from attachments import attachments_panel
from chat_system import chat_panel
from settings_page import settings_page
from financial_statements import financial_statements_page
from datetime import date
from database import connect,initialize
from auth import login,current_user,change_password
from accounting_engine import save_entry,post_entry,list_entries,manage_entry
st.set_page_config(page_title='Haten ERP System',layout='wide')
st.markdown('<style>html,body,[data-testid="stAppViewContainer"]{direction:rtl}h1,h2,h3,p,label{text-align:right}</style>',unsafe_allow_html=True)
st.title('Haten ERP System')
db=connect();initialize(db)
if 'actor' not in st.session_state:
    with st.form('login'):
        st.subheader('تسجيل الدخول')
        username=st.text_input('اسم المستخدم');password=st.text_input('كلمة المرور',type='password')
        if st.form_submit_button('دخول'):
            user=login(db,username,password)
            if user: st.session_state.actor=user['id'];st.rerun()
            else: st.error('بيانات الدخول غير صحيحة أو الحساب غير مفعل')
    st.info('لإنشاء أول مدير شغّل python bootstrap_admin.py من الطرفية على الخادم.')
    st.stop()
try: user=current_user(db,st.session_state.actor)
except PermissionError: st.session_state.clear();st.rerun()
with st.sidebar.expander('تغيير كلمة المرور'):
    with st.form('change_password'):
        old=st.text_input('كلمة المرور الحالية',type='password')
        new=st.text_input('كلمة المرور الجديدة (12 حرفًا على الأقل)',type='password')
        confirmation=st.text_input('تأكيد كلمة المرور',type='password')
        if st.form_submit_button('تغيير'):
            try:
                if new!=confirmation:raise ValueError('كلمتا المرور غير متطابقتين')
                change_password(db,user['id'],old,new);st.success('تم تغيير كلمة المرور')
            except ValueError as exc:st.error(str(exc))
if st.sidebar.button('تسجيل الخروج'): st.session_state.clear();st.rerun()
projects=[dict(row) for row in db.execute('SELECT id,name FROM projects'+(' WHERE id=?' if user['role']=='manager' else ''),(user['project_id'],) if user['role']=='manager' else ()).fetchall()]
project=st.sidebar.selectbox('المشروع',projects,format_func=lambda p:p['name'])['id']
pages=['لوحة القيادة','قيود اليومية','المخزون']+([] if user['role']=='manager' else ['التقارير المالية','ملخص المشروعات'])+(['إعدادات البرنامج'] if user['role']=='admin' else [])
if project in (4,5):pages.append('الحجوزات')
page=st.sidebar.radio('التنقل',pages)
entries=list_entries(db,user['id'],project)
if page=='ملخص المشروعات':
    consolidated_dashboard(db,user)
elif page=='لوحة القيادة':
    dashboard(db,user,project)
    st.subheader('لوحة القيادة')
    st.metric('القيود المرحلة',sum(e['status']=='posted' for e in entries))
    st.metric('مسودات لا تدخل التقارير',sum(e['status']=='draft' for e in entries))
    st.dataframe(pd.DataFrame(entries),hide_index=True,use_container_width=True)
    chat_panel(db,user,project)
elif page=='إعدادات البرنامج':
    settings_page(db,user)
elif page=='التقارير المالية':
    financial_statements_page(db,user,project)
elif page=='الحجوزات':
    booking_page(db,user,project)
elif page=='المخزون':
    inventory_page(db,user,project)
elif page=='قيود اليومية':
    if user['role']!='owner':
        with st.expander('إضافة قيد جديد'):
            accounts=[dict(row) for row in db.execute('SELECT id,code,name FROM accounts WHERE level=4 AND active=1 ORDER BY code').fetchall()]
            lookup={f"{a['code']} — {a['name']}":a['id'] for a in accounts}
            with st.form('entry'):
                dt=st.date_input('التاريخ',date.today());desc=st.text_input('البيان')
                opening=st.checkbox('قيد أرصدة أول المدة',disabled=user['role']!='admin')
                frame=st.data_editor(pd.DataFrame([{'الحساب':next(iter(lookup)),'مدين':'0.00','دائن':'0.00'}]*2),num_rows='dynamic',column_config={'الحساب':st.column_config.SelectboxColumn(options=list(lookup),required=True)},hide_index=True)
                if st.form_submit_button('حفظ مسودة'):
                    try:
                        lines=[{'account_id':lookup[r['الحساب']],'debit':r['مدين'],'credit':r['دائن']} for _,r in frame.iterrows()]
                        save_entry(db,user['id'],project,dt.isoformat(),desc,lines,opening=opening);st.success('تم الحفظ');st.rerun()
                    except (ValueError,PermissionError) as exc:st.error(str(exc))
    st.dataframe(pd.DataFrame(entries),hide_index=True,use_container_width=True)
    if user['role']!='owner':
        drafts=[e for e in entries if e['status']=='draft']
        if drafts:
            selected=st.selectbox('قيد للترحيل',drafts,format_func=lambda e:f"{e['id']} — {e['description']}")
            if st.button('ترحيل'):
                try:post_entry(db,user['id'],selected['id']);st.rerun()
                except (ValueError,PermissionError) as exc:st.error(str(exc))
else:
    balances=[dict(row) for row in db.execute("SELECT a.code,a.name,sum(l.debit_cents) debit_cents,sum(l.credit_cents) credit_cents FROM journal_lines l JOIN journal_entries e ON e.id=l.entry_id JOIN accounts a ON a.id=l.account_id WHERE e.project_id=? AND e.status='posted' GROUP BY a.id ORDER BY a.code",(project,)).fetchall()]
    st.caption('القيم بالقروش للحفاظ على الدقة؛ واجهة التقارير التفصيلية قيد التنفيذ.')
    st.dataframe(pd.DataFrame([dict(r) for r in balances]),hide_index=True,use_container_width=True)
if page=='قيود اليومية':
    if user['role']=='admin' and entries:
        with st.expander('إدارة القيد — المدير فقط'):
            selected=st.selectbox('القيد',entries,format_func=lambda e:f"{e['id']} — {e['description']}",key='manage_entry')
            with st.form('manage'):
                action=st.selectbox('العملية',['edit','unpost','delete'],format_func=lambda a:{'edit':'تعديل البيان فقط','unpost':'إلغاء الترحيل','delete':'حذف المسودة'}[a])
                description=st.text_input('البيان الجديد',selected['description'])
                confirmed=st.checkbox('أؤكد تنفيذ العملية على القيد المختار')
                if st.form_submit_button('تنفيذ',disabled=not confirmed):
                    try:manage_entry(db,user['id'],selected['id'],action,description,selected['version']);st.rerun()
                    except (ValueError,PermissionError) as exc:st.error(str(exc))
    edit_panel(db,user,entries)
    voucher_panel(db,user,entries)
    attachments_panel(db,user,entries)
db.close()



