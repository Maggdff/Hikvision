"""Development-only single-use launch grants; never verifies Firebase or spends real coins."""
import secrets
import time

class FixtureAuthority:
    version = "0.5.0-review"
    def __init__(self, slug):
        self.slug, self.grants, self.sessions = slug, {}, {}

    def issue(self, player):
        if not player.startswith("fixture:") or len(player)>100:
            raise ValueError("synthetic fixture identities only")
        t=secrets.token_urlsafe(32)
        self.grants[t]=(player, time.monotonic()+30)
        return t

    def consume(self, value, slug, version):
        if slug!=self.slug or version!=self.version or not isinstance(value,str):
            return None
        grant=self.grants.pop(value,None)
        if not grant or grant[1]<=time.monotonic():
            return None
        t=secrets.token_urlsafe(32)
        self.sessions[t]=(grant[0],time.monotonic()+1800)
        return t

    def get(self, token):
        v=self.sessions.get(token)
        if v and time.monotonic()<v[1]:
            return v[0]
        self.sessions.pop(token,None)
        return None
