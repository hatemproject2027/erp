import streamlit as st
import pandas as pd
from auth import authorize
from inventory_engine import list_items,add_item,quantity,issue_cost
from accounting_engine import save_entry,cents

def inventory_page(db,user,project):
    st.subheader('المخزون وحركات التكلفة')
    st.info('الوارد بالقيمة الفعلية، والصرف بمتوسط التكلفة المرجح. الرصيد يتحدث عند ترحيل القيد فقط؛ الصرف ليس فاتورة بيع أو تأجير.')
    items=list_items(db,user['id'],project)
    st.dataframe(pd.DataFrame(items),hide_index=True)
    if user['role']=='admin':
        with st.expander('تعريف صنف'):
            with st.form('new_item'):
                name=st.text_input('اسم الصنف');unit=st.text_input('الوحدة')
                if st.form_submit_button('إضافة'):
                    try:add_item(db,user['id'],project,name,unit);st.rerun()
                    except (ValueError,PermissionError) as exc:st.error(str(exc))
    if user['role']=='owner' or not items:return
    accounts=[dict(row) for row in db.execute('SELECT id,code,name FROM accounts WHERE level=4 AND active=1 ORDER BY code').fetchall()]
    with st.form('stock_move'):
        item=st.selectbox('الصنف',items,format_func=lambda x:x['name'])
        direction=st.selectbox('الحركة',['in','out'],format_func=lambda x:'وارد مخزني' if x=='in' else 'صرف بالتكلفة')
        qty=st.text_input('الكمية','1');value=st.text_input('إجمالي تكلفة الوارد (جنيه)','0.00')
        inventory_account=st.selectbox('حساب المخزون',accounts,format_func=lambda a:f"{a['code']} — {a['name']}")
        contra=st.selectbox('الحساب المقابل',accounts,index=min(1,len(accounts)-1),format_func=lambda a:f"{a['code']} — {a['name']}")
        dt=st.date_input('تاريخ الحركة');desc=st.text_input('بيان الحركة')
        if st.form_submit_button('حفظ قيد حركة مخزنية'):
            try:
                q=quantity(qty);v=cents(value) if direction=='in' else issue_cost(item['quantity_milli'],item['value_cents'],q)
                if v<=0 or inventory_account['id']==contra['id']:raise ValueError('أدخل تكلفة موجبة وحسابين مختلفين')
                amount=f'{v//100}.{v%100:02d}'
                debit,credit=(inventory_account['id'],contra['id']) if direction=='in' else (contra['id'],inventory_account['id'])
                save_entry(db,user['id'],project,dt.isoformat(),desc,[{'account_id':debit,'debit':amount,'credit':'0'},{'account_id':credit,'debit':'0','credit':amount}],stock={'item_id':item['id'],'direction':direction,'quantity_milli':q,'value_cents':v})
                st.success('حُفظت المسودة. رحّلها من شاشة قيود اليومية لتحديث المخزون.')
            except (ValueError,PermissionError) as exc:st.error(str(exc))
