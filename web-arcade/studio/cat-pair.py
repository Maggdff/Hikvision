from pathlib import Path
import subprocess,sys,os
tool=Path('cat/preview/tools/cat-global-preview')
server=subprocess.Popen(['node',tool/'serve.mjs'],stdout=subprocess.PIPE)
try:
 session=Path('studio/out/qa-players.json')
 session.write_bytes(server.stdout.readline())
 os.environ.setdefault('ARCADE_CHROMIUM','C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe')
 subprocess.run([sys.executable,tool/'browser_test.py',session,'evidence/two'],check=True)
finally:server.terminate();server.wait()
