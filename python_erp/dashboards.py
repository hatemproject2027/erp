from auth import authorize

def snapshot(db,actor,project):
    authorize(db,actor,project)
    rows=[dict(row) for row in db.execute("SELECT a.code,a.category,sum(l.debit_cents-l.credit_cents) balance FROM journal_lines l JOIN journal_entries e ON e.id=l.entry_id JOIN accounts a ON a.id=l.account_id WHERE e.project_id=? AND e.status='posted' GROUP BY a.id",(project,)).fetchall()]
    total=lambda category:sum(r['balance'] for r in rows if r['category']==category)
    return {'assets':total('asset'),'revenue':-total('revenue'),'expenses':total('expense'),'profit':-total('revenue')-total('expense'),'cash':sum(r['balance'] for r in rows if r['code'] in ('1710','1720')),'receivables':sum(r['balance'] for r in rows if r['code'].startswith('16')),'payables':-sum(r['balance'] for r in rows if r['code'].startswith('231'))}

def money(v):return f"{'-' if v<0 else ''}{abs(v)//100:,}.{abs(v)%100:02d} ج.م"

def dashboard(db,user,project):
    import streamlit as st
    import plotly.express as px
    import pandas as pd
    from print_utils import export_controls
    values=snapshot(db,user['id'],project)
    labels={'assets':'الأصول','cash':'الخزنة والبنوك','receivables':'الذمم المدينة','payables':'الذمم الدائنة','revenue':'الإيرادات','expenses':'المصروفات','profit':'صافي الربح'}
    cols=st.columns(4)
    for i,(key,label) in enumerate(labels.items()):cols[i%4].metric(label,money(values[key]))
    frame=pd.DataFrame([{'البند':labels[k],'قروش':values[k]} for k in ('revenue','expenses','profit')])
    st.plotly_chart(px.bar(frame,x='البند',y='قروش',color='البند'),use_container_width=True)
    items=[dict(r) for r in db.execute('SELECT name,unit,quantity_milli,value_cents FROM inventory_items WHERE project_id=?',(project,))]
    st.subheader('كميات وقيم المخزون');st.dataframe(items,hide_index=True)
    export_controls('ملخص لوحة القيادة',[{'البند':labels[k],'قروش':v} for k,v in values.items()])

def consolidated_dashboard(db,user):
    import streamlit as st
    import pandas as pd
    import plotly.express as px
    from chat_system import chat_panel
    from print_utils import export_controls
    authorize(db,user['id'],action='report')
    st.subheader('Haten ERP System — ملخص المشروعات')
    st.warning('هذه مجاميع إدارية قبل الاستبعادات بين المشروعات؛ لا تمثل قوائم مالية موحّدة معتمدة.')
    projects=[dict(row) for row in db.execute('SELECT id,name FROM projects').fetchall()];rows=[]
    for p in projects:rows.append({'المشروع':p['name'],**snapshot(db,user['id'],p['id'])})
    st.dataframe(rows,hide_index=True)
    for key,label in [('assets','أصول المجموعة'),('cash','السيولة المتاحة'),('revenue','الإيرادات'),('profit','الربح')]:st.metric(label,money(sum(r[key] for r in rows)))
    st.plotly_chart(px.bar(pd.DataFrame(rows),x='المشروع',y=['revenue','profit'],barmode='group'),use_container_width=True)
    export_controls('ملخص المشروعات',rows)
    channel=st.selectbox('قناة المشروع',projects,format_func=lambda p:p['name'])
    chat_panel(db,user,channel['id'])
