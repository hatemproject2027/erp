from auth import authorize

def journal_voucher(db,actor,entry_id):
    entry=db.execute('SELECT * FROM journal_entries WHERE id=?',(entry_id,)).fetchone()
    if not entry or entry['status']=='deleted':raise ValueError('القيد غير موجود')
    authorize(db,actor,entry['project_id'],'read')
    rows=db.execute('SELECT a.code,a.name,l.debit_cents,l.credit_cents FROM journal_lines l JOIN accounts a ON a.id=l.account_id WHERE l.entry_id=? ORDER BY l.id',(entry_id,)).fetchall()
    def amount(v):return f'{v//100}.{v%100:02d}'
    return f"سند قيد {entry['entry_no'] or entry['id']} | {entry['date']} | {entry['description']} | {entry['status']}",[{'الحساب':r['code']+' — '+r['name'],'مدين EGP':amount(r['debit_cents']),'دائن EGP':amount(r['credit_cents'])} for r in rows]

def voucher_panel(db,user,entries):
    import streamlit as st
    from print_utils import export_controls
    if not entries:return
    with st.expander('طباعة سند قيد / PDF / Excel'):
        entry=st.selectbox('القيد للطباعة',entries,format_func=lambda e:f"{e['id']} — {e['description']}",key='print_entry')
        title,rows=journal_voucher(db,user['id'],entry['id']);st.caption(title);export_controls(title,rows)
