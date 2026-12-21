from auth import authorize
from datetime import date

def trial_balance(db,actor,project,start,end):
    authorize(db,actor,project,'report');date.fromisoformat(start);date.fromisoformat(end)
    if start>end:raise ValueError('الفترة غير صالحة')
    rows=[dict(row) for row in db.execute("SELECT a.code,a.name,a.category,e.date,e.opening,l.debit_cents,l.credit_cents FROM journal_lines l JOIN journal_entries e ON e.id=l.entry_id JOIN accounts a ON a.id=l.account_id WHERE e.project_id=? AND e.status='posted' AND e.date<=? ORDER BY a.code,e.date,e.id",(project,end)).fetchall()]
    result={}
    for r in rows:
        item=result.setdefault(r['code'],dict(code=r['code'],name=r['name'],category=r['category'],opening=0,debit=0,credit=0,closing=0))
        net=r['debit_cents']-r['credit_cents']
        if r['date']<start or r['opening']:item['opening']+=net
        else:item['debit']+=r['debit_cents'];item['credit']+=r['credit_cents']
        item['closing']+=net
    return list(result.values())

def financial_statements_page(db,user,project):
    import streamlit as st
    import pandas as pd
    from datetime import date
    from print_utils import export_controls
    st.subheader('التقارير المالية')
    start=st.date_input('بداية الفترة',date(date.today().year,1,1));end=st.date_input('نهاية الفترة',date.today())
    try:rows=trial_balance(db,user['id'],project,start.isoformat(),end.isoformat())
    except (ValueError,PermissionError) as exc:st.error(str(exc));return
    def total(category,field):return sum(r[field] for r in rows if r['category']==category)
    def movement(category):return total(category,'debit')-total(category,'credit')
    revenue=-movement('revenue');expenses=movement('expense');profit=revenue-expenses;oci=-movement('oci')
    tabs=st.tabs(['ميزان المراجعة','الدخل','الدخل الشامل','المركز المالي','الأستاذ','التغير في حقوق الملكية','الإيضاحات','التحليل المالي','التدفقات النقدية'])
    with tabs[0]:
        display_rows=[]
        for r in rows:
            display_rows.append({'الكود':r['code'],'الحساب':r['name'],'افتتاحي مدين':max(r['opening'],0),'افتتاحي دائن':max(-r['opening'],0),'حركة مدين':r['debit'],'حركة دائن':r['credit'],'ختامي مدين':max(r['closing'],0),'ختامي دائن':max(-r['closing'],0)})
        frame=pd.DataFrame(display_rows);st.dataframe(frame,hide_index=True);st.caption('كل القيم بالقروش؛ لا تُستخدم أرقام عشرية عائمة في الحسابات.')
        st.write('فرق الميزان:',sum(r['closing'] for r in rows));export_controls('ميزان المراجعة',display_rows)
    with tabs[1]:
        values=income_breakdown(rows);st.dataframe(values);export_controls('قائمة الدخل',values)
    with tabs[2]:
        values=[{'البند':'صافي الربح','قروش':profit},{'البند':'الدخل الشامل الآخر','قروش':oci},{'البند':'إجمالي الدخل الشامل','قروش':profit+oci}];st.dataframe(values);export_controls('الدخل الشامل',values)
    with tabs[3]:
        assets=total('asset','closing');liabilities=-total('liability','closing');equity=-total('equity','closing')-total('revenue','closing')-total('expense','closing')-total('oci','closing')
        values=[{'البند':'الأصول','قروش':assets},{'البند':'الالتزامات','قروش':liabilities},{'البند':'حقوق الملكية ونتيجة النشاط','قروش':equity}];st.dataframe(values);st.write('فرق المعادلة:',assets-liabilities-equity);export_controls('المركز المالي',values)
    with tabs[4]:
        accounts=[dict(row) for row in db.execute('SELECT id,code,name FROM accounts WHERE level=4').fetchall()];a=st.selectbox('الحساب',accounts,format_func=lambda x:x['code']+' — '+x['name'])
        lines=[dict(row) for row in db.execute("SELECT e.date,e.description,e.opening,l.debit_cents,l.credit_cents FROM journal_lines l JOIN journal_entries e ON e.id=l.entry_id WHERE e.project_id=? AND e.status='posted' AND e.date<=? AND l.account_id=? ORDER BY e.date,e.entry_no,l.id",(project,end.isoformat(),a['id'])).fetchall()]
        running=sum(r['debit_cents']-r['credit_cents'] for r in lines if r['date']<start.isoformat() or r['opening']);values=[{'البيان':'رصيد أول المدة','الرصيد':running}]
        for r in lines:
            if r['date']>=start.isoformat() and not r['opening']:running+=r['debit_cents']-r['credit_cents'];values.append({**dict(r),'الرصيد':running})
        st.dataframe(values);export_controls('الأستاذ',values)

    with tabs[5]:
        equity_open=-sum(r['opening'] for r in rows if r['category'] in ('equity','revenue','expense','oci'))
        capital_movement=-sum(r['debit']-r['credit'] for r in rows if r['category']=='equity')
        values=[{'البند':'حقوق الملكية أول الفترة','قروش':equity_open},{'البند':'صافي حركة حسابات رأس المال والاحتياطيات والأرباح المرحلة','قروش':capital_movement},{'البند':'نتيجة الفترة','قروش':profit},{'البند':'الدخل الشامل الآخر','قروش':oci},{'البند':'حقوق الملكية آخر الفترة','قروش':equity_open+capital_movement+profit+oci}]
        st.dataframe(values);export_controls('التغير في حقوق الملكية',values)
        st.caption('عرض إجمالي أولي؛ الحركات بين حسابات الأرباح المرحلة وحسابات النتيجة تحتاج تعريف قيود الإقفال قبل اعتماد القائمة.')
    with tabs[6]:
        st.subheader('تفصيل أرصدة الحسابات')
        st.dataframe(rows,hide_index=True);export_controls('الإيضاحات',rows)
        st.caption('لم تُنفذ أعمار الديون أو الإهلاك الدوري بعد لعدم اكتمال بيانات الاستحقاق وسجل الأصول.')

    with tabs[7]:
        values=financial_ratios(rows)
        st.dataframe(values,hide_index=True)
        st.caption('الهوامش معروضة كنسب عشرية؛ القيمة الفارغة تعني أن المقام صفري أو سالب. حدود المتداول تعتمد على أكواد الدليل 15–17 و23.')
        export_controls('التحليل المالي',values)

    with tabs[8]:
        from cash_flow import cash_flow_panel
        cash_flow_panel(db,user,project,start.isoformat(),end.isoformat())

def income_breakdown(rows):
    def amount(prefix):
        return sum(r['debit']-r['credit'] for r in rows if r['code'].startswith(prefix))
    revenue=-amount('4')+amount('49')
    cost=amount('5');selling=amount('61');finance=amount('68');tax=amount('69')
    administrative=sum(r['debit']-r['credit'] for r in rows if r['code'].startswith('6') and not r['code'].startswith(('61','68','69')))
    other=-amount('49');gross=revenue-cost;operating=gross-selling-administrative+other;before_tax=operating-finance
    return [{'البند':'إيرادات النشاط','قروش':revenue},{'البند':'تكلفة النشاط','قروش':cost},{'البند':'مجمل الربح','قروش':gross},{'البند':'مصروفات البيع والتسويق','قروش':selling},{'البند':'مصروفات إدارية وتشغيلية','قروش':administrative},{'البند':'إيرادات أخرى','قروش':other},{'البند':'الربح التشغيلي EBIT','قروش':operating},{'البند':'تكاليف التمويل','قروش':finance},{'البند':'الربح قبل الضريبة','قروش':before_tax},{'البند':'ضريبة الدخل','قروش':tax},{'البند':'صافي الربح','قروش':before_tax-tax}]

def financial_ratios(rows):
    def balance(prefix):return sum(r['closing'] for r in rows if r['code'].startswith(prefix))
    income=income_breakdown(rows);revenue=income[0]['قروش'];gross=income[2]['قروش'];net=income[-1]['قروش']
    assets=sum(r['closing'] for r in rows if r['category']=='asset')
    liabilities=-sum(r['closing'] for r in rows if r['category']=='liability')
    current=sum(balance(prefix) for prefix in ('15','16','17'));current_debt=-balance('23')
    def ratio(n,d):
        from decimal import Decimal
        return None if d<=0 else str((Decimal(n)/Decimal(d)).quantize(Decimal('.0001')))
    return [{'المؤشر':'نسبة التداول','القيمة':ratio(current,current_debt)},{'المؤشر':'هامش مجمل الربح','القيمة':ratio(gross,revenue)},{'المؤشر':'هامش صافي الربح','القيمة':ratio(net,revenue)},{'المؤشر':'الالتزامات إلى الأصول','القيمة':ratio(liabilities,assets)},{'المؤشر':'النقدية إلى الأصول','القيمة':ratio(balance('1710')+balance('1720'),assets)}]
