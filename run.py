#!/usr/bin/env python3
"""Offline checks: syntax of every file, calendar/title rules, module references.
Needs a Lua 5.3/5.4 shared library. The simulation (tests/sim.lua) is a rough fake of Roblox, not the real engine."""
import ctypes, ctypes.util, glob, os, re, sys
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
lib = ctypes.CDLL(ctypes.util.find_library("lua5.4") or "liblua5.4.so.0")
lib.luaL_newstate.restype = ctypes.c_void_p
lib.lua_tolstring.restype = ctypes.c_char_p
for f in (lib.luaL_openlibs, lib.lua_tolstring, lib.luaL_loadstring, lib.lua_pcallk):
    f.argtypes = None
L = ctypes.c_void_p(lib.luaL_newstate()); lib.luaL_openlibs(L)
def lua(code, run=True):
    rc = lib.luaL_loadstring(L, code.encode())
    if rc == 0 and run:
        rc = lib.lua_pcallk(L, 0, 0, 0, ctypes.c_ssize_t(0), None)
    if rc != 0:
        msg = lib.lua_tolstring(L, -1, None).decode()
        lib.lua_settop(L, 0)
        return msg
    lib.lua_settop(L, 0)

fail = 0
files = sorted(glob.glob("src/**/*.lua", recursive=True))
for f in files:
    err = lua(open(f).read(), run=False)
    if err: print("SYNTAX", f, err); fail += 1
print("syntax checked:", len(files), "files")

code = "local Calendar=(function() %s end)()\nlocal Titles=(function() %s end)()\n" % (
    open("src/shared/Calendar.lua").read(), open("src/shared/Titles.lua").read())
code += r'''
local function at(y,m,d,h) return os.time{year=y,month=m,day=d,hour=h or 12} - os.time{year=1970,month=1,day=1,hour=0} end
os.date("*t")
for t = at(2026,1,1), at(2030,12,31), 86400 do
  local inv, g = Calendar.invasion(t), Calendar.grand(t)
  assert(os.date("!%A", inv.start) == "Saturday" and inv.finish - inv.start == 172800, "weekend")
  assert(os.date("!%A", g.start) == "Monday" and g.finish - g.start == 604800, "grand week")
  assert(os.date("!%m", g.finish - 1) == os.date("!%m", g.start), "week inside month")
  assert(os.date("!%m", g.finish + 6*86400 + 86399) ~= os.date("!%m", g.finish - 1), "last full week")
  assert(Calendar.year(t) == tonumber(os.date("!%Y", t)), "year")
end
assert(Calendar.isActive(Calendar.invasion(at(2026,12,26)), at(2026,12,26)))
assert(Calendar.isActive(Calendar.invasion(at(2026,12,27,23)), at(2026,12,27,23)))
assert(not Calendar.isActive(Calendar.invasion(at(2026,12,28)), at(2026,12,28)))
assert(Calendar.finalPeriod(at(2026,12,23), 21) and not Calendar.finalPeriod(at(2026,12,1), 21))
local c, m = {"a","b"}, {a=10,b=10}
assert(Titles.pirateKing({x={a=100,b=20}, y={a=20,b=100}}, c, m) == nil, "split leads stay vacant")
assert(Titles.pirateKing({x={a=100,b=100}, y={a=20,b=99}}, c, m) == "x")
assert(Titles.pirateKing({x={a=100,b=100}, y={a=100,b=100}}, c, m) == nil, "tie")
assert(Titles.pirateKing({x={a=9,b=100}}, c, m) == nil, "minimum")
assert(Titles.overall({x={a=100,b=20}, y={a=90,b=90}}, c, m) == "y")
assert(Titles.overall({x={a=100}}, c, m) == nil)
'''
err = lua(code)
if err: print("RULES FAIL", err); fail += 1
else: print("calendar + title rules: passed")

mods = {os.path.basename(f)[:-4]: open(f).read() for f in glob.glob("src/server/Services/*.lua") + glob.glob("src/shared/*.lua")}
alias = {"A": "Activities", "C": "Competition"}
everything = "".join(mods.values())
defs = {}
for name, s in mods.items():
    local = [k for k, v in alias.items() if v == name] + [name, "Config" if name == "Config" else name]
    found = set()
    for n in local:
        found |= set(re.findall(r"\b%s\.(\w+)\s*(?:,\s*[\w.]+\s*)?=(?!=)" % n, s))
        found |= set(re.findall(r"function %s\.(\w+)" % n, s))
        m = re.search(r"local %s = \{(.*)\}" % n, s)
        if m: found |= set(re.findall(r"(\w+)\s*=", m.group(1)))
    if name == "Config": found |= set(re.findall(r"^C\.(\w+)", s, re.M))
    found |= set(re.findall(r"\b%s\.(\w+)\s*=(?!=)" % name, everything))
    found |= set(re.findall(r"function %s\.(\w+)" % name, everything))
    defs[name] = found
for f in files:
    s = open(f).read()
    for name in re.findall(r"local (\w+) = require\(", s):
        if name not in mods: continue
        for member in set(re.findall(r"(?<![\w.])%s\.(\w+)" % name, s)):
            if member not in defs[name]: print("REF", f, name + "." + member); fail += 1
print("module reference check done")

sent = set(re.findall(r'send\("(\w+)"', open("src/client/Main.client.lua").read())) | {"equipSword", "buySword", "equipPower", "buyPower"}
server = "".join(mods.values())
handled = set(re.findall(r'(?:Core\.action|^action)\("(\w+)"', server, re.M))
print("client actions without handler:", sorted(sent - handled) or "none")
fail += len(sent - handled)
sys.stdout.flush()
err = lua('if dofile("tests/scenario.lua") > 0 then io.flush() error("simulation failed") end io.flush()')
if err: print(err); fail += 1
sys.exit(1 if fail else 0)
