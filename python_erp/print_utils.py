import io,html

def export_controls(title,rows):
    import streamlit as st
    import pandas as pd
    from pdf_export import create_pdf
    try:
        pdf=create_pdf(title,rows)
        st.download_button('تنزيل PDF عربي',pdf,file_name=title+'.pdf',mime='application/pdf',key=title+'_pdf')
    except (ValueError,ImportError) as exc:
        st.warning('تصدير PDF غير متاح: '+str(exc))
    frame=pd.DataFrame(rows);output=io.BytesIO()
    # Disable automatic formula conversion for untrusted text cells.
    safe=frame.map(lambda v:"'"+v if isinstance(v,str) and v.startswith(('=','+','-','@')) else v)
    safe.to_excel(output,index=False,engine='openpyxl')
    st.download_button('تصدير Excel',output.getvalue(),file_name=title+'.xlsx',key=title+'_excel')
    document=f'<!doctype html><html lang="ar" dir="rtl"><meta charset="utf-8"><style>body{{font-family:Tahoma;direction:rtl;padding:30px}}table{{width:100%;border-collapse:collapse}}td,th{{border:1px solid #ccc;padding:8px;text-align:right}}@media print{{button{{display:none}}}}</style><title>{html.escape(title)}</title><h1>{html.escape(title)}</h1>'+frame.to_html(index=False,escape=True)+'<button onclick="window.print()">طباعة / حفظ PDF</button></html>'
    st.download_button('تنزيل نسخة للطباعة / PDF',document.encode(),file_name=title+'.html',mime='text/html',key=title+'_html')
