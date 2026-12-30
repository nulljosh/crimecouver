#!/usr/bin/env python3
"""MCP server for Crimecouver: drive the running game from Claude. Start the game with `-- --play --remote` first.
Register once: claude mcp add crimecouver -- python3 <this file>
By hand: python3 tools/game_mcp.py goto '{"place": "Shoppers"}'"""
import json, socket, sys

S = {"type": "string"}; N = {"type": "number"}
TOOLS = {
    "state": ("Where the player is, what they are driving, health, cash, stars and the current objective.", {}, []),
    "hold": ("Hold controls down for s seconds. actions: forward, back, left, right, run, jump. On foot or driving.", {"actions": {"type": "array", "items": S}, "s": N}, ["actions"]),
    "use": ("Press E: get in or out of a car, talk to someone, enter a shop.", {}, []),
    "shoot": ("Fire the gun once.", {}, []),
    "punch": ("Swing a punch at whoever is in front. Three in a row is a combo.", {}, []),
    "dodge": ("Dodge. Timed right it beats their punch and doubles yours.", {}, []),
    "map": ("Open or close the map.", {}, []),
    "switch": ("Switch to another character who has joined: Joshua, Ben, Dad or Sarah.", {"who": S}, ["who"]),
    "goto": ("Set a waypoint at a shop or place by name. In a car, auto drive takes you there.", {"place": S}, ["place"]),
    "car": ("Bring the character's own car round and get in.", {}, []),
    "autodrive": ("Turn auto drive on or off (needs a car and a waypoint).", {}, []),
    "screenshot": ("Save a picture of the game and return its path.", {}, []),
}

def ask(cmd, args):
    try:
        with socket.create_connection(("127.0.0.1", 8777), 3) as c:
            c.settimeout(10); c.sendall((json.dumps({**args, "cmd": cmd}) + "\n").encode()); buf = b""
            while not buf.endswith(b"\n"):
                got = c.recv(65536)
                if not got: break
                buf += got
        return json.loads(buf)
    except (OSError, ValueError) as e:
        return {"error": f"the game is not listening ({e}). Start it with --remote."}

def serve():
    for line in sys.stdin:
        try: m = json.loads(line)
        except ValueError: continue
        if "id" not in m: continue
        meth, p = m.get("method"), m.get("params") or {}; out = {"jsonrpc": "2.0", "id": m["id"]}
        if meth == "initialize": out["result"] = {"protocolVersion": p.get("protocolVersion", "2025-06-18"), "capabilities": {"tools": {}}, "serverInfo": {"name": "crimecouver", "version": "1"}}
        elif meth == "ping": out["result"] = {}
        elif meth == "tools/list": out["result"] = {"tools": [{"name": k, "description": d, "inputSchema": {"type": "object", "properties": q, "required": r}} for k, (d, q, r) in TOOLS.items()]}
        elif meth == "tools/call" and p.get("name") in TOOLS:
            r = ask(p["name"], p.get("arguments") or {}); out["result"] = {"content": [{"type": "text", "text": json.dumps(r)}], "isError": "error" in r}
        else: out["error"] = {"code": -32601, "message": "unknown method or tool"}
        print(json.dumps(out), flush=True)

if __name__ == "__main__":
    if len(sys.argv) > 1: print(json.dumps(ask(sys.argv[1], json.loads(sys.argv[2]) if len(sys.argv) > 2 else {}), indent=1))
    else: serve()
