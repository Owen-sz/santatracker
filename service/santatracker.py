#!/usr/bin/python3
import gzip
import json
import math
import os
import sys
import threading
import time
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

NAME = "sh.jaiden.SantaTracker"
PATH = "/sh/jaiden/SantaTracker"
XML = f"""<node><interface name="{NAME}">
  <method name="GetState"><arg name="state" type="s" direction="out"/></method>
</interface></node>"""

URL = "https://route.noradsanta.org/"
ROOT = "Santa.js"
ROOT_MAX_AGE = 15 * 60
MAX_BYTES = 8 * 1024 * 1024
STEP = 5
IDLE_SECONDS = 60

FIXTURE = os.environ.get("SANTA_FIXTURE")
SPEED = float(os.environ.get("SANTA_SPEED", 1))
STARTED = time.time()


def ts(s):
    if s.startswith("0000"):
        return -math.inf
    if s.startswith("9999"):
        return math.inf
    whole, _, frac = s.rstrip("Z").partition(".")
    base = datetime.strptime(whole, "%Y-%m-%dT%H:%M:%S").replace(tzinfo=timezone.utc)
    return base.timestamp() + float("0." + (frac or "0"))


FAKE_NOW = ts(os.environ["SANTA_FAKE_NOW"]) if "SANTA_FAKE_NOW" in os.environ else None


def clock():
    return time.time() if FAKE_NOW is None else FAKE_NOW + (time.time() - STARTED) * SPEED


def season(now):
    year = datetime.fromtimestamp(now, timezone.utc).year
    for y in (year, year + 1):
        start, end = (datetime(y, 12, d, h, tzinfo=timezone.utc).timestamp() for d, h in ((24, 6), (26, 0)))
        if now < end:
            return start, end, datetime(y, 12, 24, 11, tzinfo=timezone.utc).timestamp()


def cache_dir():
    if d := os.environ.get("CACHE_DIRECTORY"):
        return Path(d)
    return Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "santatracker"


def parse(raw):
    if raw[:2] == b"\x1f\x8b":
        raw = gzip.decompress(raw)
    text = raw.decode("utf-8-sig")
    return json.loads(text[text.index("(") + 1 : text.rindex(")")])


def load(name):
    """Get a route file, from disk if we have a usable copy."""
    if name != os.path.basename(name) or not name.endswith(".js"):
        raise ValueError(f"unexpected route file name {name!r}")
    if FIXTURE:
        return parse((Path(FIXTURE) / name).read_bytes())
    path = cache_dir() / name
    try:
        if name != ROOT or 0 <= time.time() - path.stat().st_mtime < ROOT_MAX_AGE:
            return parse(path.read_bytes())
    except (OSError, ValueError):
        pass
    req = urllib.request.Request(
        URL + name, headers={"User-Agent": "santatracker/1.0 (+https://github.com/nothingneko/santatracker)"})
    with urllib.request.urlopen(req, timeout=8) as r:
        raw = r.read(MAX_BYTES + 1)
    if len(raw) > MAX_BYTES:
        raise ValueError("route file is too big")
    data = parse(raw)
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_suffix(f".{os.getpid()}.tmp")
        tmp.write_bytes(raw)
        tmp.replace(path)
        for old in path.parent.glob("*.js"):
            if old.name not in (ROOT, name):
                old.unlink(missing_ok=True)
    except OSError:
        pass
    return data


def span(item):
    a, b = item["interval"].split("/")
    return ts(a), ts(b)


def at(items, t):
    return next((i for i in items if span(i)[0] <= t < span(i)[1]), None)


def geodetic(x, y, z):
    a, b = 6378137.0, 6356752.314245
    e2, ep2 = 1 - (b / a) ** 2, (a / b) ** 2 - 1
    p = math.hypot(x, y)
    th = math.atan2(z * a, p * b)
    lat = math.atan2(z + ep2 * b * math.sin(th) ** 3, p - e2 * a * math.cos(th) ** 3)
    n = a / math.sqrt(1 - e2 * math.sin(lat) ** 2)
    alt = p * math.cos(lat) + z * math.sin(lat) - a * a / n
    return math.degrees(lat), math.degrees(math.atan2(y, x)), alt


def positions(pos):
    epoch, v = ts(pos["epoch"]), pos["cartesianVelocity"]
    rows = [v[i : i + 7] for i in range(0, len(v), 7)]
    out, i, t = [], 0, rows[0][0]
    while t <= rows[-1][0]:
        while i < len(rows) - 2 and rows[i + 1][0] <= t:
            i += 1
        r0, r1 = rows[i], rows[i + 1]
        h = r1[0] - r0[0]
        s = (t - r0[0]) / h
        p = [
            (2 * s**3 - 3 * s**2 + 1) * r0[k] + (s**3 - 2 * s**2 + s) * h * r0[k + 3]
            + (3 * s**2 - 2 * s**3) * r1[k] + (s**3 - s**2) * h * r1[k + 3]
            for k in (1, 2, 3)
        ]
        speed = math.hypot(*(r0[k] + (r1[k] - r0[k]) * s for k in (4, 5, 6)))
        lat, lon, _ = geodetic(*p)
        out.append([round(epoch + t, 1), round(lat, 3), round(lon, 3), round(speed * 3.6)])
        t += STEP
    return out


def stops(packets):
    out = []
    for p in packets.values():
        shows = p.get("billboard", {}).get("show")
        xyz = p.get("position", {}).get("cartesian")
        if p["id"] == "Santa" or not xyz or not isinstance(shows, list):
            continue
        seen = min((span(s)[0] for s in shows if s["boolean"]), default=math.inf)
        if math.isfinite(seen):
            lat, lon, _ = geodetic(*xyz)
            out.append([round(lat, 2), round(lon, 2), seen])
    return sorted(out, key=lambda s: s[2])


def state(now):
    opens, _, takeoff = season(now)
    if now < opens:
        return {"phase": "waiting", "start": takeoff, "expires": min(opens, now + 6 * 3600)}

    doc = next(p["document"] for p in load(ROOT) if "document" in p)
    chunk = at(doc, now)
    if not chunk:
        raise ValueError("no route data now")
    packets = {p["id"]: p for p in load(chunk["string"])}
    santa, route = packets["Santa"], packets["route"]
    start, end = (ts(x) for x in santa["availability"].split("/"))
    if end < opens:
        raise ValueError("NORAD is still serving prev year")

    expires = min(span(chunk)[1], now + 6 * 3600)
    if now >= end:
        return {"phase": "home", "start": start, "end": end, "expires": expires}
    if not route.get("previous") or santa["position"].get("cartesianVelocity") is None:
        return {"phase": "waiting", "start": start, "end": end, "expires": expires}

    legs = []
    for prev in route["previous"]:
        a, b = span(prev)
        if math.isfinite(b):
            nxt = at(route.get("next", []), max(a, start))
            legs.append({"from": max(a, start), "to": b, "last": prev["string"],
                         "next": nxt["string"] if nxt else None})

    gifts = at(route["presents"], max(now, start))["number"]
    if isinstance(gifts, list):
        t0, n0, t1, n1 = gifts
        base = ts(at(route["presents"], max(now, start))["epoch"]) + t0
        rate = (n1 - n0) / (t1 - t0)
    else:
        base, n0, rate = start, gifts, 0
    return {
        "phase": "flying" if now >= start else "waiting", "start": start, "end": end, "expires": expires,
        "positions": positions(santa["position"]), "legs": legs, "stops": stops(packets),
        "gifts": {"t": base, "n": n0, "rate": rate},
    }


def reply():
    now = clock()
    out = state(now)
    out["clock"] = {"now": clock(), "speed": SPEED}
    return json.dumps(out, separators=(",", ":"), allow_nan=False)


def serve():
    import gi
    gi.require_version("Gio", "2.0")
    from gi.repository import Gio, GLib

    loop = GLib.MainLoop()
    waiting = []
    idle = 0

    def touch():
        nonlocal idle
        if idle:
            GLib.source_remove(idle)
        idle = GLib.timeout_add_seconds(IDLE_SECONDS, timed_out)

    def timed_out():
        nonlocal idle
        if waiting:
            return GLib.SOURCE_CONTINUE
        idle = 0
        loop.quit()
        return GLib.SOURCE_REMOVE

    def finish(result, error):
        for call in waiting:
            if error:
                call.return_dbus_error(NAME + ".Error.Unavailable", error)
            else:
                call.return_value(GLib.Variant("(s)", (result,)))
        waiting.clear()
        touch()
        return GLib.SOURCE_REMOVE

    def work():
        try:
            args = (reply(), None)
        except Exception as e:
            print(f"couldn't get Santa's position: {type(e).__name__}: {e}", file=sys.stderr, flush=True)
            args = (None, f"{type(e).__name__}: {e}")
        GLib.idle_add(finish, *args)

    def on_call(_conn, _sender, _path, _iface, _method, _params, call):
        touch()
        waiting.append(call)
        if len(waiting) == 1:
            threading.Thread(target=work, daemon=True).start()

    def on_bus(conn, _name):
        register = getattr(conn, "register_object_with_closures2", None) or conn.register_object
        register(PATH, Gio.DBusNodeInfo.new_for_xml(XML).interfaces[0], on_call, None, None)

    owner = Gio.bus_own_name(Gio.BusType.SESSION, NAME, Gio.BusNameOwnerFlags.NONE,
                             on_bus, None, lambda *_: loop.quit())
    touch()
    loop.run()
    Gio.bus_unown_name(owner)


def main():
    if sys.argv[1:] == ["--once"]:
        try:
            print(reply())
        except Exception as e:
            sys.exit(f"{type(e).__name__}: {e}")
    elif sys.argv[1:]:
        sys.exit("usage: santatracker [--once]")
    else:
        serve()


if __name__ == "__main__":
    main()
