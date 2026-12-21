from pathlib import Path
import secrets,json
from auth import authorize
from database import DATA
MAX_SIZE=10*1024*1024

def entry_access(db,actor,entry_id,action='read'):
    entry=db.execute('SELECT * FROM journal_entries WHERE id=?',(entry_id,)).fetchone()
    if not entry or entry['status']=='deleted':raise ValueError('القيد غير متاح')
    user=authorize(db,actor,entry['project_id'],action)
    return entry,user

def upload_attachment(db,actor,entry_id,name,content):
    entry,user=entry_access(db,actor,entry_id,'create')
    if not content or len(content)>MAX_SIZE:raise ValueError('الحد الأقصى 10 ميجابايت لكل ملف')
    suffix=Path(name).suffix.lower()
    signatures={'.pdf':b'%PDF-','.png':b'\x89PNG\r\n\x1a\n','.jpg':b'\xff\xd8\xff','.jpeg':b'\xff\xd8\xff'}
    if suffix not in signatures or not content.startswith(signatures[suffix]):raise ValueError('يُسمح بملفات JPG وPNG وPDF صحيحة فقط')
    with db:
        db.execute('BEGIN IMMEDIATE')
        lock=db.execute('SELECT lock_date FROM projects WHERE id=?',(entry['project_id'],)).fetchone()[0]
        if lock and entry['date']<=lock:raise ValueError('الفترة مغلقة')
        if user['role']=='manager' and (entry['created_by']!=actor or entry['status']!='draft'):raise PermissionError('إضافة المرفقات لمسوداتك فقط')
        relative=Path('attachments')/f"project_{entry['project_id']}"/(secrets.token_hex(20)+suffix)
        path=DATA/relative;path.parent.mkdir(parents=True,exist_ok=True)
        try:
            path.write_bytes(content)
            attachment=db.execute('INSERT INTO journal_attachments(entry_id,path,original_name,created_by) VALUES(?,?,?,?)',(entry_id,relative.as_posix(),Path(name).name,actor)).lastrowid
            db.execute('INSERT INTO audit_log(actor,action,entity_id,after_data) VALUES(?,?,?,?)',(actor,'upload_attachment',attachment,json.dumps({'entry_id':entry_id,'name':Path(name).name})))
        except Exception:
            path.unlink(missing_ok=True);raise
    return attachment

def list_attachments(db,actor,entry_id):
    entry_access(db,actor,entry_id)
    return [dict(r) for r in db.execute('SELECT id,original_name FROM journal_attachments WHERE entry_id=?',(entry_id,))]

def read_attachment(db,actor,attachment_id):
    row=db.execute('SELECT * FROM journal_attachments WHERE id=?',(attachment_id,)).fetchone()
    if not row:raise ValueError('المرفق غير موجود')
    entry_access(db,actor,row['entry_id'])
    path=(DATA/row['path']).resolve();root=(DATA/'attachments').resolve()
    if not path.is_relative_to(root):raise ValueError('مسار غير صالح')
    return row['original_name'],path.read_bytes()

def attachments_panel(db,user,entries):
    import streamlit as st
    st.subheader('مستندات القيود')
    if not entries:st.info('أضف قيدًا أولًا.');return
    entry=st.selectbox('القيد المرتبط بالمستند',entries,format_func=lambda e:f"{e['id']} — {e['description']}",key='attachment_entry')
    if user['role']!='owner':
        with st.form('attachments'):
            files=st.file_uploader('مستندات JPG / PNG / PDF',type=['jpg','jpeg','png','pdf'],accept_multiple_files=True)
            if st.form_submit_button('رفع المستندات'):
                try:
                    for file in files:upload_attachment(db,user['id'],entry['id'],file.name,file.getvalue())
                    st.success('تم الرفع')
                except (PermissionError,ValueError,OSError) as exc:st.error(str(exc))
    for attachment in list_attachments(db,user['id'],entry['id']):
        try:
            name,content=read_attachment(db,user['id'],attachment['id'])
            with st.expander(name):
                if Path(name).suffix.lower() in ('.png','.jpg','.jpeg'):st.image(content)
                else:st.caption('نزّل PDF لمعاينته في قارئ المستندات.')
                if user['role']=='admin':
                    confirmed=st.checkbox('تأكيد إزالة المرفق',key=f"remove_confirm_{attachment['id']}")
                    if st.button('إزالة',disabled=not confirmed,key=f"remove_{attachment['id']}"):
                        try:delete_attachment(db,user['id'],attachment['id']);st.rerun()
                        except (ValueError,PermissionError) as exc:st.error(str(exc))
                st.download_button('تنزيل',content,file_name=name,key=f"attachment_{attachment['id']}")
        except OSError:st.warning('الملف غير موجود على الخادم؛ راجع النسخ الاحتياطية.')

def delete_attachment(db,actor,attachment_id):
    with db:
        db.execute('BEGIN IMMEDIATE')
        row=db.execute('SELECT * FROM journal_attachments WHERE id=?',(attachment_id,)).fetchone()
        if not row:raise ValueError('المرفق غير موجود')
        entry,_=entry_access(db,actor,row['entry_id'],'settings')
        lock=db.execute('SELECT lock_date FROM projects WHERE id=?',(entry['project_id'],)).fetchone()[0]
        if lock and entry['date']<=lock:raise ValueError('الفترة مغلقة')
        db.execute('DELETE FROM journal_attachments WHERE id=?',(attachment_id,))
        db.execute('INSERT INTO audit_log(actor,action,entity_id,before_data) VALUES(?,?,?,?)',(actor,'delete_attachment',attachment_id,json.dumps(dict(row))))
    # Physical file retained for audited recovery, inaccessible through attachment APIs.
