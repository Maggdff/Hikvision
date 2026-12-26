"""Single-authority Royal Gem Wheel practice rounds and a durable SQLite point ledger.

Client-supplied time, outcomes, and balances never enter these methods.
A whole draw/settlement, including the optional payout, commits atomically.
"""
from __future__ import annotations

import re
import secrets
import sqlite3
import time
from contextlib import contextmanager
from pathlib import Path
from types import MappingProxyType
from typing import Callable, Iterable, Iterator

FRUITS = ("ruby", "sapphire", "emerald", "amethyst", "citrine", "opal", "aquamarine", "tourmaline")
POINTS = range(5, 2**31, 5)
INITIAL_POINTS = 100
REFILL_POINTS = 100
MAX_ENTRIES = 1
PAYOUT_MULTIPLIER = 8
PAYOUT_MULTIPLIERS = MappingProxyType({treasure: PAYOUT_MULTIPLIER for treasure in FRUITS})
PAYTABLE_VERSION = 1  # Retain historical mappings if rules are changed in a later release.
_PAYTABLES = MappingProxyType({PAYTABLE_VERSION: PAYOUT_MULTIPLIERS})
APPLICATION_ID = 0x5247454D  # RGEM / exclusively Royal Gem Wheel SQLite databases.
HISTORY_SIZE = 10
DAY_MS = 86_400_000

_ENTRY_TABLE_COLUMNS = """
  player_id TEXT NOT NULL REFERENCES players(id),
  round_id INTEGER NOT NULL REFERENCES rounds(id),
  fruit TEXT NOT NULL CHECK (fruit IN ('ruby','sapphire','emerald','amethyst','citrine','opal','aquamarine','tourmaline')),
  points INTEGER NOT NULL CHECK (points >= 5 AND points % 5 = 0),
  entered_at INTEGER,
  PRIMARY KEY (player_id, round_id, fruit)
"""

_SCHEMA = f"""
CREATE TABLE IF NOT EXISTS game_clock (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  epoch_ms INTEGER NOT NULL,
  last_now_ms INTEGER NOT NULL,
  open_ms INTEGER NOT NULL CHECK (open_ms > 0),
  reveal_ms INTEGER NOT NULL CHECK (reveal_ms > 0)
);
CREATE TABLE IF NOT EXISTS players (
  id TEXT PRIMARY KEY,
  balance INTEGER NOT NULL CHECK (balance >= 0)
);
CREATE TABLE IF NOT EXISTS rounds (
  id INTEGER PRIMARY KEY CHECK (id > 0),
  opens_at INTEGER NOT NULL,
  closes_at INTEGER NOT NULL,
  ends_at INTEGER NOT NULL,
  outcome TEXT CHECK (outcome IN ('ruby','sapphire','emerald','amethyst','citrine','opal','aquamarine','tourmaline')),
  paytable_version INTEGER NOT NULL DEFAULT 1 CHECK (paytable_version > 0),
  max_entries INTEGER NOT NULL DEFAULT 1 CHECK (max_entries BETWEEN 1 AND {MAX_ENTRIES}),
  allows_repeat INTEGER NOT NULL DEFAULT 0 CHECK (allows_repeat IN (0,1)),
  CHECK (opens_at < closes_at AND closes_at < ends_at)
);
CREATE INDEX IF NOT EXISTS rounds_unrevealed ON rounds (closes_at) WHERE outcome IS NULL;
CREATE TABLE IF NOT EXISTS entries ({_ENTRY_TABLE_COLUMNS});
CREATE INDEX IF NOT EXISTS entries_round_fruit ON entries (round_id, fruit);
CREATE TABLE IF NOT EXISTS entry_taps (
  player_id TEXT NOT NULL REFERENCES players(id),
  round_id INTEGER NOT NULL REFERENCES rounds(id),
  tap_id TEXT NOT NULL CHECK (length(tap_id)=32),
  fruit TEXT NOT NULL,
  points INTEGER NOT NULL CHECK (points >= 5 AND points % 5 = 0),
  happened_at INTEGER NOT NULL,
  PRIMARY KEY (player_id,round_id,tap_id)
);
CREATE TABLE IF NOT EXISTS ledger (
  id INTEGER PRIMARY KEY,
  player_id TEXT NOT NULL REFERENCES players(id),
  round_id INTEGER REFERENCES rounds(id),
  reason TEXT NOT NULL CHECK (reason IN ('initial','entry','settlement','refill')),
  amount INTEGER NOT NULL,
  net INTEGER NOT NULL,
  happened_at INTEGER NOT NULL,
  UNIQUE (player_id, round_id, reason),
  CHECK ((reason IN ('entry','settlement')) = (round_id IS NOT NULL))
);
CREATE INDEX IF NOT EXISTS ledger_day_net ON ledger (player_id, happened_at) WHERE reason = 'settlement';
CREATE UNIQUE INDEX IF NOT EXISTS ledger_initial ON ledger (player_id) WHERE reason = 'initial';
"""


def _clock_ms() -> int:
    return time.time_ns() // 1_000_000


class Engine:
    """One instance per service is sufficient; several processes may share one DB.

    Round geometry is fixed on database creation. A restarted service takes the
    same epoch/durations even if it is launched with different local defaults.
    """

    def __init__(
        self,
        db_path: str | Path,
        clock_ms: Callable[[], int] | None = None,
        open_ms: int = 10000,
        reveal_ms: int = 5000,
    ) -> None:
        if type(open_ms) is not int or type(reveal_ms) is not int or min(open_ms, reveal_ms) <= 0:
            raise ValueError("invalid_round_duration")
        self._path = str(db_path)
        self._clock = clock_ms if clock_ms is not None else _clock_ms
        self._memory = self._path == ":memory:"
        self._keeper: sqlite3.Connection | None = None
        if self._memory:
            self._path = f"file:royal-gem-wheel-{secrets.token_hex(16)}?mode=memory&cache=shared"
            self._keeper = self._connect(keeper=True)  # Keep SQLite's transient DB alive on this engine only.
        # Identify the database before enabling WAL or applying any schema/ledger
        # changes. In particular never run against the Lucky Fruit save database.
        try:
            with self._write() as conn:
                app_id = conn.execute("PRAGMA application_id").fetchone()[0]
                if app_id == 0:
                    symbols = conn.execute(
                        "SELECT 1 FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' LIMIT 1"
                    ).fetchone()
                    if symbols:
                        raise ValueError("foreign_database")
                    conn.execute(f"PRAGMA application_id={APPLICATION_ID}")
                elif app_id != APPLICATION_ID:
                    raise ValueError("foreign_database")
        except BaseException:
            self.close()
            raise
        conn = self._connect()
        try:
            journal_mode = conn.execute("PRAGMA journal_mode=WAL").fetchone()[0]
            if not self._memory and journal_mode.lower() != "wal":
                raise RuntimeError("SQLite file database did not enter WAL mode")
            conn.executescript(_SCHEMA)
        finally:
            conn.close()
        with self._write() as conn:
            self._migrate(conn)
            now = self._clock()
            conn.execute(
                "INSERT OR IGNORE INTO game_clock (id,epoch_ms,last_now_ms,open_ms,reveal_ms) VALUES(1,?,?,?,?)",
                (now, now, open_ms, reveal_ms),
            )
            self._tick(conn)

    def close(self) -> None:
        """File databases have no idle connection; discard an optional memory DB."""
        if self._keeper is not None:
            self._keeper.close()
            self._keeper = None

    def _connect(self, *, keeper: bool = False) -> sqlite3.Connection:
        conn = sqlite3.connect(self._path, isolation_level=None, timeout=10.0,
                               uri=self._memory, check_same_thread=not keeper)
        conn.row_factory = sqlite3.Row
        conn.execute("PRAGMA foreign_keys=ON")
        conn.execute("PRAGMA synchronous=FULL")
        return conn

    @contextmanager
    def _write(self) -> Iterator[sqlite3.Connection]:
        conn = self._connect()
        try:
            # This is the serialization point for time, entry, draw, and ledger mutations.
            conn.execute("BEGIN IMMEDIATE")
            yield conn
            conn.commit()
        except BaseException:
            conn.rollback()
            raise
        finally:
            conn.close()

    @staticmethod
    def _migrate(conn: sqlite3.Connection) -> None:
        # Entire schema change and first tick share one SQLite writer lock. Existing
        # rounds keep both their payout table and entry rules, including open rounds.
        columns = {column["name"] for column in conn.execute("PRAGMA table_info(rounds)")}
        if "paytable_version" not in columns:
            conn.execute(
                "ALTER TABLE rounds ADD COLUMN paytable_version INTEGER NOT NULL "
                "DEFAULT 1 CHECK (paytable_version > 0)"
            )
        if "max_entries" not in columns:
            conn.execute(
                "ALTER TABLE rounds ADD COLUMN max_entries INTEGER NOT NULL "
                f"DEFAULT 1 CHECK (max_entries BETWEEN 1 AND {MAX_ENTRIES})"
            )
        migrate_repeats = "allows_repeat" not in columns
        if migrate_repeats:
            conn.execute("ALTER TABLE rounds ADD COLUMN allows_repeat INTEGER NOT NULL "
                         "DEFAULT 0 CHECK (allows_repeat IN (0,1))")
        fields = {column["name"]: column["pk"] for column in conn.execute("PRAGMA table_info(entries)")}
        if fields.get("fruit") == 3 and not migrate_repeats:
            return
        if (fields.get("player_id"), fields.get("round_id"), fields.get("fruit")) not in ((1, 2, 0), (1, 2, 3)):
            raise RuntimeError("Unrecognized Royal Gem Wheel entry schema")
        conn.execute(f"CREATE TABLE entries_multi ({_ENTRY_TABLE_COLUMNS})")
        if fields.get("fruit") == 3:
            conn.execute("""INSERT INTO entries_multi(player_id,round_id,fruit,points,entered_at)
                            SELECT player_id,round_id,fruit,points,entered_at FROM entries ORDER BY rowid""")
        else:
            conn.execute(
                """INSERT INTO entries_multi(player_id,round_id,fruit,points,entered_at)
                   SELECT e.player_id,e.round_id,e.fruit,e.points,l.happened_at FROM entries e
                   LEFT JOIN ledger l ON l.player_id=e.player_id AND l.round_id=e.round_id AND l.reason='entry'
                   ORDER BY e.rowid"""
            )
        conn.execute("DROP TABLE entries")
        conn.execute("ALTER TABLE entries_multi RENAME TO entries")
        conn.execute("CREATE INDEX entries_round_fruit ON entries (round_id, fruit)")

    @staticmethod
    def _validate_player(player_id: str) -> None:
        if type(player_id) is not str or not player_id or len(player_id) > 128:
            raise ValueError("invalid_player")

    def has_player(self, player_id: str) -> bool:
        """Check that an opaque transport identity was issued by this server."""
        self._validate_player(player_id)
        conn = self._connect()
        try:
            return conn.execute("SELECT 1 FROM players WHERE id=?", (player_id,)).fetchone() is not None
        finally:
            conn.close()

    @staticmethod
    def _ensure_player(conn: sqlite3.Connection, player_id: str, now: int) -> None:
        created = conn.execute(
            "INSERT OR IGNORE INTO players(id,balance) VALUES(?,?)",
            (player_id, INITIAL_POINTS),
        )
        if created.rowcount:
            conn.execute(
                "INSERT INTO ledger(player_id,reason,amount,net,happened_at) VALUES(?,'initial',?,0,?)",
                (player_id, INITIAL_POINTS, now),
            )

    @staticmethod
    def _settle(conn: sqlite3.Connection, round_row: sqlite3.Row) -> None:
        # Called only at/after close under the same transaction as the outcome and payout.
        paytable = _PAYTABLES[round_row["paytable_version"]]
        winner = FRUITS[secrets.randbelow(len(FRUITS))]  # Uniform; multipliers do not affect the draw.
        multiplier = paytable[winner]
        round_id, closes_at = round_row["id"], round_row["closes_at"]
        conn.execute(
            """INSERT INTO ledger(player_id,round_id,reason,amount,net,happened_at)
               SELECT player_id,round_id,'settlement',
                      SUM(CASE WHEN fruit=? THEN points*? ELSE 0 END),
                      SUM(CASE WHEN fruit=? THEN points*? ELSE 0 END)-SUM(points),
                      ?
                 FROM entries WHERE round_id=? GROUP BY player_id,round_id""",
            (winner, multiplier, winner, multiplier, closes_at, round_id),
        )
        conn.execute(
            """UPDATE players
                  SET balance=balance+(
                      SELECT points*? FROM entries WHERE player_id=players.id AND round_id=? AND fruit=?
                  )
                WHERE id IN (SELECT player_id FROM entries WHERE round_id=? AND fruit=?)""",
            (multiplier, round_id, winner, round_id, winner),
        )
        conn.execute("UPDATE rounds SET outcome=? WHERE id=?", (winner, round_id))

    def _tick(self, conn: sqlite3.Connection) -> tuple[int, sqlite3.Row, bool]:
        config = conn.execute("SELECT * FROM game_clock WHERE id=1").fetchone()
        # Persisting the high-water mark prevents replay/reopen after a clock rollback.
        now = max(self._clock(), config["last_now_ms"])
        if now != config["last_now_ms"]:
            conn.execute("UPDATE game_clock SET last_now_ms=? WHERE id=1", (now,))
        step = config["open_ms"] + config["reveal_ms"]
        round_id = (now - config["epoch_ms"]) // step + 1
        opens = config["epoch_ms"] + (round_id - 1) * step
        closes, ends = opens + config["open_ms"], opens + step
        # A long outage might skip many unserved slots. Settle any started ones once,
        # including the current slot if its reveal was first observed now.
        new_round = conn.execute(
            "INSERT OR IGNORE INTO rounds(id,opens_at,closes_at,ends_at,paytable_version,max_entries,allows_repeat) VALUES(?,?,?,?,?,?,0)",
            (round_id, opens, closes, ends, PAYTABLE_VERSION, MAX_ENTRIES),
        ).rowcount > 0
        expired = conn.execute(
            "SELECT * FROM rounds WHERE outcome IS NULL AND closes_at<=? ORDER BY id",
            (now,),
        ).fetchall()
        for row in expired:
            self._settle(conn, row)
        current = conn.execute("SELECT * FROM rounds WHERE id=?", (round_id,)).fetchone()
        return now, current, new_round or bool(expired)

    def advance(self) -> bool:
        """Advance/settle without a player request; true means phase or round changed."""
        with self._write() as conn:
            return self._tick(conn)[2]

    @staticmethod
    def _public_history(conn: sqlite3.Connection) -> list[sqlite3.Row]:
        return conn.execute(
            "SELECT id AS roundId,outcome FROM rounds WHERE outcome IS NOT NULL ORDER BY id DESC LIMIT ?",
            (HISTORY_SIZE,),
        ).fetchall()

    def _state(
        self, conn: sqlite3.Connection, player_id: str, now: int, current: sqlite3.Row,
        public: list[sqlite3.Row] | None = None,
    ) -> dict:
        round_id = current["id"]
        entries = [dict(entry) for entry in conn.execute(
            "SELECT fruit,points FROM entries WHERE player_id=? AND round_id=? ORDER BY entered_at,rowid",
            (player_id, round_id),
        )]
        balance = conn.execute("SELECT balance FROM players WHERE id=?", (player_id,)).fetchone()[0]
        day = now - now % DAY_MS
        daily_net = conn.execute(
            "SELECT COALESCE(SUM(net),0) FROM ledger WHERE player_id=? AND reason='settlement' AND happened_at>=? AND happened_at<?",
            (player_id, day, day + DAY_MS),
        ).fetchone()[0]
        mine = conn.execute(
            """SELECT r.id AS roundId,r.outcome,l.net AS delta,l.amount>0 AS won
                 FROM ledger l JOIN rounds r ON r.id=l.round_id
                WHERE l.player_id=? AND l.reason='settlement'
                ORDER BY r.id DESC LIMIT ?""",
            (player_id, HISTORY_SIZE),
        ).fetchall()
        if public is None:
            public = self._public_history(conn)
        return {
            "serverNow": now,
            "round": {
                "id": round_id, "opensAt": current["opens_at"], "closesAt": current["closes_at"],
                "endsAt": current["ends_at"], "phase": "open" if current["outcome"] is None else "reveal",
                "outcome": current["outcome"],
                "multipliers": dict(_PAYTABLES[current["paytable_version"]]),
                "maxEntries": current["max_entries"], "allowsRepeat": bool(current["allows_repeat"]),
            },
            "player": {
                "balance": balance, "dailyNet": daily_net,
                "entry": dict(entries[0]) if entries else None,  # Compatibility for older readers.
                "entries": entries,
                "history": [dict(e, won=bool(e["won"])) for e in mine],
            },
            "history": [dict(e) for e in public],
        }

    def snapshots(self, player_ids: Iterable[str]) -> dict[str, dict]:
        """Batch private views from one round, deadline, and server timestamp."""
        if isinstance(player_ids, (str, bytes)):
            raise ValueError("invalid_player_ids")
        unique: dict[str, None] = {}
        for player_id in player_ids:
            self._validate_player(player_id)
            unique[player_id] = None
        if not unique:
            return {}
        with self._write() as conn:
            now, current, _ = self._tick(conn)
            public = self._public_history(conn)
            result = {}
            for player_id in unique:
                self._ensure_player(conn, player_id, now)
                result[player_id] = self._state(conn, player_id, now, current, public)
            return result

    def snapshot(self, player_id: str) -> dict:
        self._validate_player(player_id)
        with self._write() as conn:
            now, current, _ = self._tick(conn)
            self._ensure_player(conn, player_id, now)
            return self._state(conn, player_id, now, current)

    def enter(self, player_id: str, round_id: int, fruit: str, points: int, tap_id: str | None = None) -> dict:
        self._validate_player(player_id)
        if type(round_id) is not int or round_id <= 0:
            raise ValueError("invalid_round")
        if type(fruit) is not str or fruit not in FRUITS:
            raise ValueError("invalid_fruit")
        if type(points) is not int or points not in POINTS:
            raise ValueError("invalid_points")
        if tap_id is not None and (type(tap_id) is not str or not re.fullmatch("[a-f0-9]{32}", tap_id)):
            raise ValueError("invalid_request")
        # Validation failures must not roll back advancement or its clock watermark.
        with self._write() as conn:
            now, current, _ = self._tick(conn)
            self._ensure_player(conn, player_id, now)
            if round_id != current["id"] or now >= current["closes_at"]:
                failure = "round_closed"
            else:
                receipt = None if tap_id is None else conn.execute(
                    "SELECT fruit,points FROM entry_taps WHERE player_id=? AND round_id=? AND tap_id=?",
                    (player_id, round_id, tap_id),
                ).fetchone()
                if receipt is not None and tuple(receipt) == (fruit, points):
                    return self._state(conn, player_id, now, current)
                total, duplicate = conn.execute(
                    "SELECT COUNT(*),MAX(fruit=?) FROM entries WHERE player_id=? AND round_id=?",
                    (fruit, player_id, round_id),
                ).fetchone()
                if receipt is not None:
                    failure = "tap_conflict"
                elif duplicate and (tap_id is None or not current["allows_repeat"]):
                    failure = "already_entered"
                elif not duplicate and total >= current["max_entries"]:
                    failure = "entry_limit"
                elif not conn.execute(
                    "UPDATE players SET balance=balance-? WHERE id=? AND balance>=?",
                    (points, player_id, points),
                ).rowcount:
                    failure = "insufficient_balance"
                else:
                    conn.execute(
                        """INSERT INTO entries(player_id,round_id,fruit,points,entered_at) VALUES(?,?,?,?,?)
                           ON CONFLICT(player_id,round_id,fruit) DO UPDATE SET points=entries.points+excluded.points""",
                        (player_id, round_id, fruit, points, now),
                    )
                    conn.execute(
                        """INSERT INTO ledger(player_id,round_id,reason,amount,net,happened_at)
                           VALUES(?,?,'entry',?,0,?)
                           ON CONFLICT(player_id,round_id,reason) DO UPDATE SET amount=ledger.amount+excluded.amount""",
                        (player_id, round_id, -points, now),
                    )
                    if tap_id is not None:
                        conn.execute(
                            "INSERT INTO entry_taps(player_id,round_id,tap_id,fruit,points,happened_at) VALUES(?,?,?,?,?,?)",
                            (player_id, round_id, tap_id, fruit, points, now),
                        )
                    return self._state(conn, player_id, now, current)
        raise ValueError(failure)

    def refill(self, player_id: str) -> dict:
        self._validate_player(player_id)
        with self._write() as conn:
            now, current, _ = self._tick(conn)
            self._ensure_player(conn, player_id, now)
            if conn.execute(
                "UPDATE players SET balance=balance+? WHERE id=? AND balance<?",
                (REFILL_POINTS, player_id, 5),
            ).rowcount:
                conn.execute(
                    "INSERT INTO ledger(player_id,reason,amount,net,happened_at) VALUES(?,'refill',?,0,?)",
                    (player_id, REFILL_POINTS, now),
                )
                return self._state(conn, player_id, now, current)
        raise ValueError("refill_unavailable")
