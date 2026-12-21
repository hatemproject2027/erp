import streamlit as st
import pandas as pd
from datetime import date
from accounting_engine import edit_draft_lines

def edit_panel(db,user,entries):
    if user['role']!='admin':return
    drafts=[e for e in entries if e['status']=='draft']
    if not drafts:return
    with st.expander('تعديل سطور المسودة'):
        entry=st.selectbox('المسودة',drafts,format_func=lambda e:f"{e['id']} — {e['description']}",key='line_edit_entry')
        if db.execute('SELECT 1 FROM inventory_intents WHERE entry_id=?',(entry['id'],)).fetchone():
            st.info('هذه مسودة مخزنية؛ احذفها وأنشئ حركة جديدة لضمان اتساق الكمية والتكلفة.');return
        accounts=[dict(row) for row in db.execute('SELECT id,code,name FROM accounts WHERE level=4 AND active=1 ORDER BY code').fetchall()]
        lookup={f"{a['code']} — {a['name']}":a['id'] for a in accounts};reverse={v:k for k,v in lookup.items()}
        rows=[dict(row) for row in db.execute('SELECT * FROM journal_lines WHERE entry_id=?',(entry['id'],)).fetchall()]
        def amount(v):return f'{v//100}.{v%100:02d}'
        frame=pd.DataFrame([{'الحساب':reverse.get(r['account_id'],''),'مدين':amount(r['debit_cents']),'دائن':amount(r['credit_cents'])} for r in rows])
        with st.form(f"edit_lines_{entry['id']}_{entry['version']}"):
            dt=st.date_input('تاريخ القيد',date.fromisoformat(entry['date']));description=st.text_input('البيان',entry['description'])
            edited=st.data_editor(frame,num_rows='dynamic',hide_index=True,column_config={'الحساب':st.column_config.SelectboxColumn(options=list(lookup),required=True)})
            if st.form_submit_button('حفظ التعديلات'):
                try:
                    lines=[{'account_id':lookup[r['الحساب']],'debit':r['مدين'],'credit':r['دائن']} for _,r in edited.iterrows()]
                    edit_draft_lines(db,user['id'],entry['id'],entry['version'],dt.isoformat(),description,lines);st.rerun()
                except (ValueError,PermissionError,KeyError) as exc:st.error(str(exc))
