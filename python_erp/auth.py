import hashlib,hmac,secrets

def hash_password(password):
    if len(password)<12: raise ValueError('كلمة المرور 12 حرفًا على الأقل')
    salt=secrets.token_hex(16)
    digest=hashlib.pbkdf2_hmac('sha256',password.encode(),bytes.fromhex(salt),600_000).hex()
    return f'pbkdf2_sha256$600000${salt}${digest}'

def verify_password(password,stored):
    try:
        algorithm,rounds,salt,digest=stored.split('$')
        if algorithm!='pbkdf2_sha256': return False
        return hmac.compare_digest(hashlib.pbkdf2_hmac('sha256',password.encode(),bytes.fromhex(salt),int(rounds)).hex(),digest)
    except (ValueError,TypeError): return False

def login(db,username,password):
    user=db.execute('SELECT * FROM users WHERE username=? AND active=1',(username,)).fetchone()
    return dict(user) if user and verify_password(password,user['password_hash']) else None

def current_user(db,actor):
    user=db.execute('SELECT * FROM users WHERE id=? AND active=1',(actor,)).fetchone()
    if not user: raise PermissionError('الحساب غير متاح')
    return user

def authorize(db,actor,project=None,action='read'):
    user=current_user(db,actor)
    if user['role']=='admin': return user
    if user['role']=='owner' and action in ('read','report','chat'): return user
    if user['role']=='manager' and project==user['project_id'] and action in ('read','create','post','chat'): return user
    raise PermissionError('لا تملك صلاحية هذه العملية')

def change_password(db,actor,old_password,new_password):
    user=current_user(db,actor)
    if not verify_password(old_password,user['password_hash']):raise ValueError('كلمة المرور الحالية غير صحيحة')
    digest=hash_password(new_password)
    with db:
        db.execute('UPDATE users SET password_hash=? WHERE id=?',(digest,actor))
        db.execute('INSERT INTO audit_log(actor,action,entity_id) VALUES(?,?,?)',(actor,'change_own_password',actor))
