"""Runs GoldMaster in Lua 5.1 (lupa) against wowmock.lua, then the tests, then checks that every
global, C_ namespace function and event the addon used exists on the WoW: Forever client.

Usage:  python tests/run_tests.py        (needs: pip install lupa)
"""
import os
import sys

import lupa.lua51 as lua51

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
ADDON = os.path.join(ROOT, "GoldMaster")
DATA = os.path.join(HERE, "data")

# Lua and Blizzard globals that aren't functions in the Forever function dump (tables, constants,
# Blizzard UI objects), each checked by hand against the Forever branch of the UI source.
KNOWN_TABLES = {
    # Lua
    "string", "table", "math", "pairs", "ipairs", "type", "tostring", "tonumber", "select", "pcall", "error",
    "next", "unpack", "setmetatable", "getmetatable", "rawget", "rawset", "assert", "print", "date", "time",
    # Blizzard UI objects and constants
    "UIParent", "GameTooltip", "ItemRefTooltip", "Minimap", "RaidWarningFrame", "UISpecialFrames",
    "StaticPopupDialogs", "YES", "NO", "BackdropTemplateMixin", "ChatTypeInfo", "SOUNDKIT", "RAID_CLASS_COLORS",
    "NUM_BAG_SLOTS", "NUM_TOTAL_EQUIPPED_BAG_SLOTS", "WOW_PROJECT_ID", "Enum", "TooltipDataProcessor",
    "ItemLocation", "AuctionHouseFrame", "SlashCmdList",
}

OWN_GLOBALS = {
    "GoldMasterDB", "GoldMasterCharDB", "SLASH_GOLDMASTER1", "SLASH_GOLDMASTER2", "GoldMaster_OnCompartmentClick",
    "GoldMaster_OnCompartmentEnter", "GoldMaster_OnCompartmentLeave", "GoldMaster_Binding", "BINDING_HEADER_GOLDMASTER",
    "BINDING_NAME_GOLDMASTER_BUY", "BINDING_NAME_GOLDMASTER_POST", "BINDING_NAME_GOLDMASTER_CANCEL",
    "BINDING_NAME_GOLDMASTER_SCAN", "BINDING_NAME_GOLDMASTER_SNIPE", "BINDING_NAME_GOLDMASTER_TOGGLE",
    # named frames
    "GoldMasterFrame", "GoldMasterCopy", "GoldMasterAHPanel", "GoldMasterMinimapButton",
}


def read_list(name):
    with open(os.path.join(DATA, name), encoding="utf-8") as f:
        return {l.strip() for l in f if l.strip() and not l.startswith("#")}


def toc_files():
    files = []
    with open(os.path.join(ADDON, "GoldMaster.toc"), encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line and not line.startswith("#"):
                files.append(line.replace("\\", "/"))
    return files


def main():
    rt = lua51.LuaRuntime(unpack_returned_tuples=True)
    g = rt.globals()

    def load(path, env=None):
        with open(path, encoding="utf-8") as f:
            src = f.read()
        chunk = rt.eval("""function(src, name, env)
            local f, err = loadstring(src, name)
            if not f then error(err) end
            if env then setfenv(f, env) end
            return f
        end""")(src, "@" + os.path.relpath(path, ROOT).replace("\\", "/"), env)
        return chunk

    load(os.path.join(HERE, "wowmock.lua"))()
    rt.execute("MOCK.trackClickCalls(); MOCK.wrapNamespaces()")
    # The addon runs in an environment that logs every global it reads or writes.
    env = rt.execute("""
        GLOBAL_READS, GLOBAL_WRITES = {}, {}
        return setmetatable({}, {
            __index = function(_, k) GLOBAL_READS[k] = true; return _G[k] end,
            __newindex = function(_, k, v) GLOBAL_WRITES[k] = true; _G[k] = v end,
        })
    """)
    ns = rt.table()
    g.GM = ns
    for rel in toc_files():
        load(os.path.join(ADDON, rel), env)("GoldMaster", ns)
    rt.execute('MOCK.fire("ADDON_LOADED", "GoldMaster"); MOCK.fire("PLAYER_LOGIN"); MOCK.fire("PLAYER_ENTERING_WORLD"); MOCK.advance(1)')

    for name in sorted(os.listdir(HERE)):
        if name.startswith("test_") and name.endswith(".lua"):
            load(os.path.join(HERE, name))()
    rt.execute("FINISH()")
    if os.environ.get("GM_DUMP_METHODS"):
        print("No-op widget methods: " + " ".join(sorted(g.MOCK.noopMethods.keys())))

    problems = []
    errs = list(g.MOCK.errors.values())
    if errs:
        problems.append("Lua errors:\n  " + "\n  ".join(errs))
    addon_errs = list(ns.errors.values())
    if addon_errs:
        problems.append("Errors caught by ns.safe:\n  " + "\n  ".join(addon_errs))
    blocked = list(g.MOCK.blocked.values())
    if blocked:
        problems.append("Restricted calls the game would block:\n  " + "\n  ".join(blocked))

    forever_globals = read_list("forever_globals.txt")
    forever_ns = read_list("forever_namespaces.txt")
    forever_events = read_list("forever_events.txt")

    reads = set(g.GLOBAL_READS.keys())
    writes = set(g.GLOBAL_WRITES.keys())
    unknown = sorted(r for r in reads if not str(r).startswith("C_") and r not in forever_globals
                     and r not in KNOWN_TABLES and r not in OWN_GLOBALS and r != "_G")
    if unknown:
        problems.append("Globals not on the Forever client: " + ", ".join(map(str, unknown)))
    unknown_ns = sorted(k for k in g.MOCK.nsAccess.keys() if k not in forever_ns and not k.startswith("C_Timer."))
    timer_ns = {"C_Timer.After", "C_Timer.NewTicker", "C_Timer.NewTimer"}
    unknown_ns += sorted(k for k in g.MOCK.nsAccess.keys() if k.startswith("C_Timer.") and k not in timer_ns)
    if unknown_ns:
        problems.append("C_ functions not on the Forever client: " + ", ".join(unknown_ns))
    unknown_events = sorted(e for e in g.MOCK.registered.keys() if e not in forever_events
                            and e not in ("ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD"))
    if unknown_events:
        problems.append("Events not on the Forever client: " + ", ".join(unknown_events))
    leaks = sorted(w for w in writes if w not in OWN_GLOBALS)
    if leaks:
        problems.append("Unintended global writes: " + ", ".join(map(str, leaks)))

    # Static check of every source file, for code paths the tests don't reach: C_x.y calls, events
    # registered with ns.on, and bare global function calls.
    import re
    lua_builtins = {"and", "or", "not", "if", "then", "for", "while", "return", "function", "local", "end", "in",
                    "do", "else", "elseif", "until", "repeat"}
    for dirpath, _, files in os.walk(ADDON):
        for fn in files:
            if not fn.endswith(".lua"):
                continue
            path = os.path.join(dirpath, fn)
            rel = os.path.relpath(path, ROOT)
            src = open(path, encoding="utf-8").read()
            code = re.sub(r'"(?:[^"\\\n]|\\.)*"', '""', src)   # string literals out first
            code = re.sub(r"--[^\n]*", "", code)                  # then comments
            for m in re.finditer(r"\b(C_[A-Za-z]+)\.([A-Za-z_]+)", code):
                name = m.group(1) + "." + m.group(2)
                if name not in forever_ns and not name.startswith("C_Timer."):
                    problems.append("%s: %s is not on the Forever client" % (rel, name))
            for m in re.finditer(r'ns\.on\("([A-Z_]+)"', src):
                if m.group(1) not in forever_events and m.group(1) not in ("PLAYER_LOGIN", "ADDON_LOADED"):
                    problems.append("%s: event %s is not on the Forever client" % (rel, m.group(1)))
            # bare calls like Foo( that aren't locals, methods or fields
            local_names = set(re.findall(r"local\s+function\s+([A-Za-z_][A-Za-z0-9_]*)", code))
            for line in code.split("\n"):
                for decl in re.findall(r"local\s+([A-Za-z_][A-Za-z0-9_,\s]*)", line):
                    for n in decl.split(","):
                        local_names.add(n.strip().split("=")[0].strip())
            for m in re.finditer(r"(?<![\w.:])([A-Z][A-Za-z0-9_]*)\s*\(", code):
                name = m.group(1)
                if (name not in forever_globals and name not in KNOWN_TABLES and name not in OWN_GLOBALS
                        and name not in local_names and name not in lua_builtins):
                    problems.append("%s: global function %s() is not on the Forever client" % (rel, name))
    problems[:] = list(dict.fromkeys(problems))

    print("Checked %d globals, %d C_ functions, %d events against the Forever client."
          % (len(reads), len(list(g.MOCK.nsAccess.keys())), len(list(g.MOCK.registered.keys()))))
    if problems:
        print("\n".join(problems))
        sys.exit(1)
    if g.RESULTS.failed > 0:
        sys.exit(1)


if __name__ == "__main__":
    main()
