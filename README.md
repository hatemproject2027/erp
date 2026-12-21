# Haten ERP System — Python edition

المتطلبات الفعالة الآن هي Python + Streamlit + SQLite + Plotly، والأدوار: مدير نظام، مدير مشروع واحد، ومالك قارئ مع إمكانية الشات لاحقًا.

الكود الجديد في [python_erp](python_erp/README.md). النسخة السابقة محفوظة في فرع archive/react-supabase وتبقى ملفاتها مرجعًا مؤقتًا؛ لم يُحذف الموقع المنشور أو بيانات Supabase.

```powershell
cd python_erp
python -m pip install -r requirements.txt
python bootstrap_admin.py
python -m streamlit run app.py
```

الحالة: أساس تنفيذي جزئي؛ ليس نظام إنتاج مكتملًا. نجحت خمسة اختبارات للمحرك الجديد تشمل الاتزان والعزل وقفل الفترات وصلاحيات المدير والمالك. التفاصيل والأجزاء المتبقية في python_erp/README.md.
