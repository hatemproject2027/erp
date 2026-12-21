from auth import authorize
from datetime import date
CASH_CODES={'1710','1720'}

def indirect_cash_flow(db,actor,project,start,end):
    authorize(db,actor,project,'report');date.fromisoformat(start);date.fromisoformat(end)
    if start>end:raise ValueError('فترة غير صالحة')
    lines=[dict(r) for r in db.execute("SELECT e.id,e.date,e.opening,a.code,a.category,a.cash_flow,l.debit_cents-l.credit_cents net FROM journal_lines l JOIN journal_entries e ON e.id=l.entry_id JOIN accounts a ON a.id=l.account_id WHERE e.project_id=? AND e.status='posted' AND e.date<=? ORDER BY e.id,l.id",(project,end))]
    opening=sum(r['net'] for r in lines if r['code'] in CASH_CODES and (r['date']<start or r['opening']))
    closing=sum(r['net'] for r in lines if r['code'] in CASH_CODES)
    period=[r for r in lines if r['date']>=start and not r['opening']]
    cash_entries={r['id'] for r in period if r['code'] in CASH_CODES}
    profit=-sum(r['net'] for r in period if r['category'] in ('revenue','expense'))
    adjustment=sum(r['net'] for r in period if r['id'] not in cash_entries and r['category'] in ('revenue','expense'))
    flows={'operating':profit+adjustment,'investing':0,'financing':0};unclassified={}
    for r in period:
        if r['id'] not in cash_entries or r['code'] in CASH_CODES or r['category'] in ('revenue','expense'):continue
        # Balance movements in cash-affecting entries only: noncash exchanges excluded.
        flow=r['cash_flow']
        if flow not in flows:unclassified[r['code']]=unclassified.get(r['code'],0)-r['net']
        else:flows[flow]-=r['net']
    net=sum(flows.values());difference=closing-opening-net
    return {'profit':profit,'noncash_adjustment':adjustment,'opening_cash':opening,'closing_cash':closing,'flows':flows,'net_cash_flow':net,'difference':difference,'unclassified':unclassified}

def cash_flow_panel(db,user,project,start,end):
    import streamlit as st
    from print_utils import export_controls
    report=indirect_cash_flow(db,user['id'],project,start,end)
    labels={'operating':'صافي التدفق التشغيلي','investing':'صافي التدفق الاستثماري','financing':'صافي التدفق التمويلي'}
    rows=[{'البند':'صافي الربح','قروش':report['profit']},{'البند':'تسوية نتيجة القيود غير النقدية','قروش':report['noncash_adjustment']}]+[{'البند':labels[k],'قروش':v} for k,v in report['flows'].items()]+[{'البند':'صافي تغير النقدية المصنف','قروش':report['net_cash_flow']},{'البند':'نقدية أول الفترة','قروش':report['opening_cash']},{'البند':'نقدية آخر الفترة','قروش':report['closing_cash']},{'البند':'فرق المطابقة','قروش':report['difference']}]
    st.dataframe(rows,hide_index=True)
    if report['unclassified']:st.warning('القائمة غير مكتملة: صنّف الحسابات التالية من إعدادات الدليل');st.json(report['unclassified'])
    elif report['difference']:st.error('يوجد فرق مطابقة؛ راجع التصنيفات والقيود')
    else:st.success('صافي التدفقات يطابق تغير رصيد الخزنة والبنوك')
    st.caption('النقدية هي الحسابان 1710 و1720. السياسة الحالية تدرج نتيجة النشاط النقدية ضمن التشغيل. القيود المركبة التي تجمع تبادلات غير نقدية وحركات نقدية تحتاج مراجعة وتصنيف يدوي قبل اعتماد العرض؛ المطابقة العددية وحدها لا تثبت صحة التصنيف.')
    export_controls('التدفقات النقدية غير المباشرة',rows)
