"""Same-origin HTTP and push-only WebSocket adapter for Golden Dragon."""
from __future__ import annotations

import argparse
import asyncio
from collections import defaultdict, deque
from concurrent.futures import ThreadPoolExecutor
from contextlib import suppress
from dataclasses import dataclass, field
from http import HTTPStatus
import json
import logging
import os
from pathlib import Path, PurePosixPath
import re
import secrets
import time
from urllib.parse import urlsplit

from aiohttp import WSMsgType, web

from . import fruit_engine, royal_engine, dragon_engine
from .fixture import FixtureAuthority
ENGINES = {"lucky-fruit": fruit_engine.Engine, "royal-gem-wheel": royal_engine.Engine, "golden-dragon": dragon_engine.Engine}

LOG = logging.getLogger(__name__)
TOKEN = re.compile(r"[0-9a-f]{64}\Z")
ASSET_EXTENSIONS = {
    ".html", ".js", ".mjs", ".css", ".svg", ".png", ".jpg", ".jpeg", ".webp",
    ".avif", ".ico", ".woff", ".woff2", ".mp3", ".ogg", ".wav", ".txt", ".json", ".glb",
}
WS_LIMIT = 512
PLAYER_WS_LIMIT = 4
ACTIONS = frozenset({"roundId", "fruit", "points"})
JSON_SIZE = 2048
MUTATION_STATUS = {
    "invalid_round": HTTPStatus.BAD_REQUEST,
    "invalid_fruit": HTTPStatus.BAD_REQUEST,
    "invalid_points": HTTPStatus.BAD_REQUEST,
    "round_closed": HTTPStatus.CONFLICT,
    "tap_conflict": HTTPStatus.CONFLICT,
    "already_entered": HTTPStatus.CONFLICT,
    "entry_limit": HTTPStatus.CONFLICT,
    "insufficient_balance": HTTPStatus.CONFLICT,
    "refill_unavailable": HTTPStatus.CONFLICT,
}


def json_reply(payload, *, status=200):
    return web.json_response(payload, status=status, headers={
        "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff",
        "Referrer-Policy": "same-origin",
    })


def error_reply(code, status):
    return json_reply({"ok": False, "error": code}, status=status)


def canonical_origin(origin):
    if not origin:
        return None
    try:
        url = urlsplit(origin)
        # Accessing .port also rejects malformed or out-of-range port values.
        _ = url.port
    except ValueError as err:
        raise ValueError("origin must be a canonical HTTP(S) origin") from err
    if (
        url.scheme not in {"http", "https"} or not url.hostname or url.username
        or url.password or url.query or url.fragment or url.path not in {"", "/"}
        or any(ch.isspace() for ch in origin)
    ):
        raise ValueError("origin must be a canonical HTTP(S) origin")
    if url.netloc.lower() != url.netloc:
        raise ValueError("origin hostname must be lowercase")
    netloc = url.netloc
    if (url.scheme, url.port) in {("http", 80), ("https", 443)}:
        netloc = netloc.rsplit(":", 1)[0]
    return f"{url.scheme}://{netloc}"


@dataclass(eq=False)
class Peer:
    ws: web.WebSocketResponse
    queue: asyncio.Queue = field(default_factory=lambda: asyncio.Queue(maxsize=1))

    def replace(self, event):
        # Slow peers keep at most the newest state; no unbounded outbound backlog.
        if self.queue.full():
            self.queue.get_nowait()
        self.queue.put_nowait(event)


class Runtime:
    def __init__(self, db_path, engine_opts, static_dir, origin, secure_cookie, tick_interval):
        self.engine = None
        self.db_path = db_path
        self.engine_opts = engine_opts
        self.executor = None
        self.lock = asyncio.Lock()
        self.static_dir = Path(static_dir).resolve()
        self.origin = origin
        self.secure_cookie = secure_cookie
        self.cookie_name = "__Host-gd_sid" if secure_cookie else "gd_sid"
        self.tick_interval = tick_interval
        self.peers = defaultdict(set)
        self.connections = 0
        self.revision = 0
        self.round_key = None
        self.task = None
        self.issued = deque()

    def same_origin(self, request, *, referer=False):
        wanted = self.origin or f"{request.scheme}://{request.host}"
        origins = request.headers.getall("Origin", [])
        if origins:
            return len(origins) == 1 and origins[0] == wanted
        if referer:
            try:
                ref = urlsplit(request.headers.get("Referer", ""))
                return canonical_origin(f"{ref.scheme}://{ref.netloc}") == wanted
            except ValueError:
                return False
        return False

    async def call(self, fn, *args):
        return await asyncio.get_running_loop().run_in_executor(self.executor, fn, *args)

    async def player(self, request):
        return self.authority.get(request.cookies.get(self.cookie_name, ""))
        
    def take_session_slot(self):
        now = time.monotonic()
        while self.issued and self.issued[0] <= now - 60:
            self.issued.popleft()
        if len(self.issued) >= 1200:
            return False
        self.issued.append(now)
        return True

    def _fan_out(self, player_id, state):
        payload = {"type": "state", "state": {**state, "revision": self.revision}}
        for peer in self.peers.get(player_id, ()):
            peer.replace(payload)

    @staticmethod
    def key(state):
        clock = state["round"]
        return clock["id"], clock["phase"]

    async def _fan_all(self, always=()):
        # All event-loop state is serialized under lock; SQLite is off-loop.
        # Capture socket keys once: disconnects during the worker call are allowed.
        player_ids = set(self.peers).union(always)
        if not player_ids:
            self.round_key = None
            return {}
        states = await self.call(self.engine.snapshots, player_ids)
        if states:
            self.round_key = self.key(next(iter(states.values())))
        for player_id, state in states.items():
            self._fan_out(player_id, state)
        return states

    async def snapshot(self, player_id, state=None, *, changed=False):
        state = await self.call(self.engine.snapshot, player_id) if state is None else state
        key = self.key(state)
        round_changed = self.round_key is not None and key != self.round_key
        self.round_key = key
        if changed or round_changed:
            self.revision += 1
        if round_changed:
            state = (await self._fan_all((player_id,)))[player_id]
        elif changed:
            self._fan_out(player_id, state)
        return {**state, "revision": self.revision}

    async def run_forever(self):
        while True:
            async with self.lock:
                if await self.call(self.engine.advance):
                    self.revision += 1
                    await self._fan_all()
            await asyncio.sleep(self.tick_interval)

    async def writer(self, peer):
        try:
            while True:
                update = await peer.queue.get()
                await asyncio.wait_for(peer.ws.send_json(update), timeout=4)
        except (ConnectionError, TimeoutError, RuntimeError):
            with suppress(ConnectionError, RuntimeError, TimeoutError):
                await peer.ws.close(code=1011, message=b"Write failed", drain=False)


RUNTIME = web.AppKey("golden-dragon-runtime", Runtime)


async def health(request):
    task = request.app[RUNTIME].task
    healthy = task is not None and not task.done()
    return json_reply({"ok": healthy}, status=200 if healthy else 503)


async def session(request):
    rt = request.app[RUNTIME]
    if ((request.headers.getall("Origin", []) and not rt.same_origin(request))
        or request.headers.get("Sec-Fetch-Site") == "cross-site"):
        return error_reply("forbidden_origin", 403)
    async with rt.lock:
        player_id = await rt.player(request)
        if player_id is None:
            return error_reply("session_required", 401)
        return json_reply(await rt.snapshot(player_id))


async def exchange(request):
    rt = request.app[RUNTIME]
    if not rt.same_origin(request, referer=True) or request.content_type != "application/x-www-form-urlencoded":
        return error_reply("forbidden", 403)
    body = await request.post()
    if sorted(body.keys()) != ["grant", "slug", "version"]:
        return error_reply("invalid_form", 400)
    token = rt.authority.consume(body["grant"], body["slug"], body["version"])
    if not token:
        return error_reply("invalid_grant", 401)
    response = web.HTTPSeeOther("/")
    response.set_cookie(rt.cookie_name, token, secure=False, httponly=True,
                        samesite="Strict", path="/", max_age=1800)
    response.headers["Cache-Control"] = "no-store"
    raise response

async def fixture_form(request):
    # Fragment grant is not sent in the GET/access-log. A single native-style POST
    # consumes the per-player, per-game capability. No guest accounts from the web.
    rt=request.app[RUNTIME]
    return web.Response(text="""<!doctype html><meta charset=utf-8><title>VoiceUp · Local Fixture</title>
    <form method=post action=/arcade/session><input type=hidden name=grant><input type=hidden name=slug>
    <input type=hidden name=version value=0.5.0-review><button>دخول المعاينة المحلية</button></form>
    <script>const f=document.forms[0];f.elements.grant.value=location.hash.slice(1);
    history.replaceState(null,'',location.pathname);f.elements.slug.value='""" + rt.slug + """';</script>""",content_type="text/html",
    headers={"Cache-Control":"no-store","Referrer-Policy":"same-origin"})

def unique_object(pairs):
    obj = {}
    for key, value in pairs:
        if key in obj:
            raise ValueError("duplicate key")
        obj[key] = value
    return obj


async def action(request):
    rt = request.app[RUNTIME]
    if not rt.same_origin(request, referer=True):
        return error_reply("forbidden_origin", 403)
    async with rt.lock:
        player_id = await rt.player(request)
    if player_id is None:
        return error_reply("session_required", 401)
    if request.content_type != "application/json":
        return error_reply("invalid_request", 400)
    try:
        data = json.loads(await request.read(), object_pairs_hook=unique_object)
    except ConnectionResetError:
        return error_reply("request_interrupted", 400)
    except web.HTTPRequestEntityTooLarge:
        return error_reply("body_too_large", 413)
    except (ValueError, UnicodeError, RecursionError):
        return error_reply("invalid_request", 400)
    if not isinstance(data, dict):
        return error_reply("invalid_request", 400)
    entering = request.path == "/api/enter"
    if entering:
        if (
            (data.keys() != ACTIONS and data.keys() != ACTIONS | {"tapId"})
            or ("tapId" in data and (type(data["tapId"]) is not str or not re.fullmatch("[a-f0-9]{32}", data["tapId"])))
            or type(data["roundId"]) is not int or not (0 < data["roundId"] < 2**53)
            or type(data["fruit"]) is not str or not re.fullmatch("[a-z]{1,24}", data["fruit"])
            or type(data["points"]) is not int or not (0 < data["points"] < 2**31)
        ):
            return error_reply("invalid_request", 400)
    elif data:
        return error_reply("invalid_request", 400)
    async with rt.lock:
        try:
            state = await rt.call(rt.engine.enter, player_id, data["roundId"],
                                  data["fruit"], data["points"], data.get("tapId")) if entering \
                else await rt.call(rt.engine.refill, player_id)
        except ValueError as e:
            code = str(e)
            # Observe a possible deadline crossing even when a late action is rejected.
            await rt.snapshot(player_id)
            return error_reply(code, MUTATION_STATUS.get(code, HTTPStatus.BAD_REQUEST))
        return json_reply({"ok": True, "state": await rt.snapshot(player_id, state, changed=True)})


async def websocket(request):
    rt = request.app[RUNTIME]
    if not rt.same_origin(request):
        return error_reply("forbidden_origin", 403)
    ws = web.WebSocketResponse(heartbeat=20, compress=False, max_msg_size=1024)
    peer = Peer(ws)
    writer = None
    lease = None
    player_id = None
    reserved = False
    try:
        async with rt.lock:
            player_id = await rt.player(request)
            if player_id is None:
                return error_reply("session_required", 401)
            peers = rt.peers.get(player_id)
            if rt.connections >= WS_LIMIT or (peers and len(peers) >= PLAYER_WS_LIMIT):
                return error_reply("rate_limited", 429)
            rt.connections += 1
            rt.peers[player_id].add(peer)
            reserved = True
            peer.replace({"type": "state", "state": await rt.snapshot(player_id)})
        try:
            await ws.prepare(request)
        except ConnectionResetError:
            return error_reply("peer_closed", 400)
        writer = asyncio.create_task(rt.writer(peer))
        async def recheck_lease():
            while True:
                await asyncio.sleep(2)
                if await rt.player(request) != player_id:
                    await ws.close(code=1008,message=b"Session expired")
                    return
        lease = asyncio.create_task(recheck_lease())
        async for msg in ws:
            if msg.type in {WSMsgType.TEXT, WSMsgType.BINARY}:
                await ws.close(code=1008, message=b"Use HTTP for actions")
                break
    finally:
        if lease:
            lease.cancel()
            with suppress(asyncio.CancelledError):
                await lease
        if writer:
            writer.cancel()
            with suppress(asyncio.CancelledError):
                await writer
        if reserved:
            remaining = rt.peers[player_id]
            remaining.discard(peer)
            if not remaining:
                del rt.peers[player_id]
            rt.connections -= 1
    return ws


async def static(request):
    root = request.app[RUNTIME].static_dir
    relative = request.match_info["asset"] or "index.html"
    if relative == "engine.js":
        raise web.HTTPNotFound()
    parts = PurePosixPath(relative).parts
    if (not parts or any(part.startswith(".") for part in parts)
        or "\\" in relative or Path(relative).suffix.lower() not in ASSET_EXTENSIONS):
        raise web.HTTPNotFound()
    try:
        file = (root / relative).resolve()
        if not file.is_relative_to(root) or not file.is_file():
            raise web.HTTPNotFound()
    except (ValueError, RuntimeError, OSError):
        raise web.HTTPNotFound() from None
    return web.FileResponse(file, headers={
        "Cache-Control": "no-cache", "X-Content-Type-Options": "nosniff",
        "Referrer-Policy": "same-origin",
    })


async def startup(app):
    rt = app[RUNTIME]
    rt.executor = ThreadPoolExecutor(max_workers=1, thread_name_prefix="golden-dragon-sqlite")
    try:
        rt.engine = await rt.call(lambda: ENGINES[rt.slug](rt.db_path, **rt.engine_opts))
        await rt.call(rt.engine.advance)
    except BaseException:
        rt.executor.shutdown(wait=True, cancel_futures=True)
        raise
    rt.task = asyncio.create_task(rt.run_forever(), name="golden-dragon-round-clock")

    def report_error(task):
        if not task.cancelled() and task.exception():
            LOG.error("Round scheduler stopped", exc_info=task.exception())

    rt.task.add_done_callback(report_error)


async def shutdown(app):
    rt = app[RUNTIME]
    if rt.task is not None:
        rt.task.cancel()
        with suppress(asyncio.CancelledError, Exception):
            await rt.task
    sockets = [peer.ws for peers in rt.peers.values() for peer in peers]
    if sockets:
        await asyncio.gather(*(ws.close(code=1001, message=b"Server shutdown", drain=False)
                               for ws in sockets), return_exceptions=True)


async def cleanup(app):
    rt = app[RUNTIME]
    if rt.executor is not None:
        try:
            if rt.engine is not None:
                await rt.call(rt.engine.close)
        finally:
            rt.executor.shutdown(wait=True, cancel_futures=True)


def create_app(*, slug, authority, db_path, static_dir, clock_ms=None, open_ms=10000, reveal_ms=5000,
               origin=None, secure_cookie=False, tick_interval=.05):
    origin = canonical_origin(origin)
    if not origin or urlsplit(origin).hostname != "127.0.0.1" or slug not in ENGINES or not isinstance(authority, FixtureAuthority) or authority.slug != slug:
        raise ValueError("loopback fixture only")
    if secure_cookie and origin is not None and not origin.startswith("https://"):
        raise ValueError("secure-cookie requires an HTTPS public origin")
    if tick_interval <= 0:
        raise ValueError("tick interval must be positive")
    static_root = Path(static_dir).resolve()
    if str(db_path) != ":memory:" and Path(db_path).resolve().is_relative_to(static_root):
        raise ValueError("database must be outside the static root")
    opts = {"open_ms": open_ms, "reveal_ms": reveal_ms}
    if clock_ms is not None:
        opts["clock_ms"] = clock_ms
    app = web.Application(client_max_size=JSON_SIZE)
    app[RUNTIME] = Runtime(db_path, opts, static_root, origin, secure_cookie, tick_interval)
    rt = app[RUNTIME]
    rt.slug = slug
    rt.cookie_name = "voiceup_preview_" + slug
    rt.authority = authority
    app.router.add_get("/preview-entry", fixture_form)
    app.router.add_post("/arcade/session", exchange)
    app.router.add_get("/healthz", health, allow_head=False)
    app.router.add_get("/api/session", session, allow_head=False)
    app.router.add_post("/api/enter", action)
    app.router.add_post("/api/refill", action)
    app.router.add_get("/ws", websocket, allow_head=False)
    app.router.add_get("/{asset:.*}", static)
    async def restrict_features(req, response):
        response.headers['Permissions-Policy']='camera=(), microphone=(), geolocation=()'
        response.headers['X-Frame-Options']='DENY'
    app.on_response_prepare.append(restrict_features)
    app.on_startup.append(startup)
    app.on_shutdown.append(shutdown)
    app.on_cleanup.append(cleanup)
    return app


