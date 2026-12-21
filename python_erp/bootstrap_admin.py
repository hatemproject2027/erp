import getpass
from database import connect,initialize
from auth import hash_password
if __name__=='__main__':
    db=connect();initialize(db)
    username=input('Admin username: ').strip()
    password=getpass.getpass('Password (12+ characters): ')
    with db:
        if db.execute("SELECT 1 FROM users WHERE role='admin'").fetchone(): raise SystemExit('An administrator already exists')
        db.execute("INSERT INTO users(username,password_hash,role) VALUES(?,?,'admin')",(username,hash_password(password)))
    print('Administrator created')
