"""Launch all three recovered games, bound exclusively to loopback."""
import argparse, asyncio
from pathlib import Path
from aiohttp import web
from server.app import create_app, ENGINES
from server.fixture import FixtureAuthority
ROOT=Path(__file__).resolve().parent
async def main(db_dir, base_port):
    db_dir.mkdir(parents=True,exist_ok=True)
    if db_dir.resolve().is_relative_to((ROOT/"clients").resolve()):
        raise ValueError("database cannot be inside any game bundle")
    marker=db_dir/".voiceup-synthetic-arcade"
    if not marker.exists():
        if any(db_dir.iterdir()):
            raise ValueError("use a new, empty directory; existing application databases must not be used")
        marker.write_text("fixture-v1", encoding="utf-8")
    elif marker.read_text(encoding="utf-8")!="fixture-v1":
        raise ValueError("unrecognized fixture directory")
    runners=[]
    try:
        for offset,slug in enumerate(ENGINES):
            port=base_port+offset
            origin=f"http://127.0.0.1:{port}"
            auth=FixtureAuthority(slug)
            app=create_app(slug=slug,authority=auth,db_path=db_dir/(slug+".db"),origin=origin,static_dir=ROOT/"clients"/slug)
            r=web.AppRunner(app,access_log=None);await r.setup();runners.append(r)
            await web.TCPSite(r,"127.0.0.1",port).start()
            print(f"{slug}: {origin}/preview-entry#{auth.issue('fixture:local-demo')}",flush=True)
        await asyncio.Event().wait()
    finally:
        for r in runners:await r.cleanup()
if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("--db-dir",type=Path,required=True);p.add_argument("--base-port",type=int,default=48631);a=p.parse_args()
    try:asyncio.run(main(a.db_dir,a.base_port))
    except KeyboardInterrupt:pass
