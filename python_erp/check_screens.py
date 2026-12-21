import os,tempfile
from pathlib import Path
from streamlit.testing.v1 import AppTest
with tempfile.TemporaryDirectory() as folder:
 os.environ['HATEN_DATA_DIR']=folder
 from database import connect,initialize
 db=connect();initialize(db)
 db.execute("INSERT INTO users(id,username,password_hash,role) VALUES(1,'test_admin','unused','admin')");db.commit();db.close()
 app=AppTest.from_file(str(Path(__file__).with_name('app.py'))).run()
 app.session_state['actor']=1;app.run()
 assert not app.exception,str(app.exception)
 pages=list(app.sidebar.radio[0].options)
 for page in pages:
  app.sidebar.radio[0].set_value(page).run()
  assert not app.exception,(page,str(app.exception))
 print('Authenticated UI screens passed:',len(pages))
