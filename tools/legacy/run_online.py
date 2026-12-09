"""Run actual game networking with a temporary account service and database.
Never contacts the production account service or touches real player accounts.
Logs go to ~/tmp/legacy-online-latest. Child processes are always cleaned up.
"""
import importlib.util
import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import threading
import time
from http.server import ThreadingHTTPServer
ROOT=Path(__file__).resolve().parents[2]
SERVER=ROOT.parent/'void_of_exile_account/server'
spec=importlib.util.spec_from_file_location('void_accounts',SERVER/'void_accounts.py')
a=importlib.util.module_from_spec(spec);spec.loader.exec_module(a)
GODOT=Path('/home/hugo/Godot/godot_voxel_editor')
LOG=Path('/home/hugo/tmp/legacy-online-latest');LOG.mkdir(parents=True,exist_ok=True)

def free_port(kind=socket.SOCK_STREAM):
 with socket.socket(socket.AF_INET,kind) as s:
  s.bind(('127.0.0.1',0));return s.getsockname()[1]

def main():
 with tempfile.TemporaryDirectory(prefix='legacy-online-') as name:
  temp=Path(name)
  store=a.Store(str(temp/'accounts.db'))
  aid=store.create_account('p2','12345')
  store.db().execute('UPDATE accounts SET xp=? WHERE id=?',(sum(a.xp_to_next(n) for n in range(1,3)),aid))
  store.grant_legacy('p2',25)
  store.create_character(aid,'archer',5);store.create_character(aid,'wizard',5)
  # Model the account round trip while the player keeps walking on Shift.
  original_identity=a.Handler.api_identity
  def delayed_identity(handler, body):
   if body.get('operation')=='dash': time.sleep(.35)
   return original_identity(handler,body)
  a.ROUTES[("POST","/server/identity")]=delayed_identity
  a.Handler.store=store
  a.Handler.config=dict(a.DEFAULT_CONFIG,server_keys={'legacy-fixture':'Legacy fixture'},database=str(temp/'accounts.db'))
  http=ThreadingHTTPServer(('127.0.0.1',0),a.Handler)
  http.daemon_threads=True
  threading.Thread(target=http.serve_forever,daemon=True).start()
  port=free_port(socket.SOCK_DGRAM)
  url=f'http://127.0.0.1:{http.server_port}'
  children=[]
  try:
   env=dict(os.environ,XDG_DATA_HOME=str(temp/'server-data'))
   with (LOG/'server.log').open('w') as log:
    server=subprocess.Popen([str(GODOT),'--headless','--path',str(ROOT),'res://scenes/server/dedicated.tscn','--',f'--config={temp}/server',f'--port={port}',f'--accounts={url}','--key=legacy-fixture','--set=realms.preload=false','--set=server.lan_discovery=false','--set=server.public=false'],env=env,stdout=log,stderr=subprocess.STDOUT)
    children.append(server)
    deadline=time.monotonic()+30
    while time.monotonic()<deadline:
     if server.poll() is not None: raise RuntimeError('fixture server exited; see server.log')
     if 'listening on UDP' in (LOG/'server.log').read_text():break
     time.sleep(.1)
    else: raise RuntimeError('server did not start')
    with (LOG/'client.log').open('w') as out:
     client=subprocess.Popen([str(GODOT),'--headless','--path',str(ROOT),'res://tools/legacy/online.tscn','--',f'--online=127.0.0.1:{port}',f'--account={url}','--login=p2:12345','--qa-quick'],env=dict(os.environ,XDG_DATA_HOME=str(temp/'client-data')),stdout=out,stderr=subprocess.STDOUT)
     children.append(client)
     result=client.wait(timeout=175)
    print((LOG/'client.log').read_text())
    if result: return result
    state=store.legacy_state(aid)
    assert state['point_floor']==25 and state['earned']==25
    assert store.progress(aid,2)['level']<50
    assert 'void_void_step' in state['selected'] and state['cooldowns'].get('battle_focus',0)>0
    assert store.db().execute('SELECT COUNT(*) FROM character_blessings').fetchone()[0]==1
    print('Database verification passed: shared Legacy, persisted cooldown, one character blessing.')
    return 0
  finally:
   for child in reversed(children):
    if child.poll() is None:
     child.terminate()
     try:child.wait(timeout=8)
     except subprocess.TimeoutExpired:child.kill();child.wait()
   http.shutdown();http.server_close();store.db().close()

if __name__=='__main__':sys.exit(main())
