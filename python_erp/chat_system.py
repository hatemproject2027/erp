from auth import authorize

def messages(db,actor,project):
    authorize(db,actor,project,'chat')
    return [dict(r) for r in db.execute('SELECT * FROM chat_messages WHERE project_id=? ORDER BY id DESC LIMIT 100',(project,))][::-1]

def send_message(db,actor,project,text):
    user=authorize(db,actor,project,'chat')
    if not text.strip() or len(text)>10000:raise ValueError('الرسالة مطلوبة وبحد أقصى 10000 حرف')
    with db:db.execute('INSERT INTO chat_messages(project_id,sender_id,sender_name,sender_role,message) VALUES(?,?,?,?,?)',(project,actor,user['username'],user['role'],text.strip()))

def chat_panel(db,user,project):
    import streamlit as st
    st.subheader('محادثة المشروع')
    roles={'admin':'🟢 المحاسب / المدير المالي','manager':'🔵 مدير المشروع','owner':'🟣 مالك المشروع'}
    if st.button('تحديث المحادثة'):st.rerun()
    for m in messages(db,user['id'],project):
        with st.chat_message('user'):
            st.write(f"{m['sender_name']} · {roles[m['sender_role']]}")
            st.write(m['message']);st.caption(m['timestamp']+' UTC')
    with st.form('chat',clear_on_submit=True):
        text=st.text_area('رسالة')
        if st.form_submit_button('إرسال'):
            try:send_message(db,user['id'],project,text);st.rerun()
            except (ValueError,PermissionError) as exc:st.error(str(exc))
