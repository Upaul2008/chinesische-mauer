# Erzeugt roblox_api.json aus luau-lsp's globalTypes.d.luau (Klassen, Oberklasse, Member-Art).
# Aufruf: python3 tests/gen_api.py pfad/zu/globalTypes.d.luau
import re, sys, json
src = open(sys.argv[1], encoding="utf-8").read()
meta = json.loads(src.split("\n", 1)[0].split("#METADATA#", 1)[1])
classes = {}
cur = None
for line in src.split("\n"):
    m = re.match(r"declare extern type (\w+)(?: extends (\w+))? with", line) or re.match(r"declare class (\w+)(?: extends (\w+))?", line)
    if m:
        name = m.group(1)
        if name.startswith("Enum"):
            cur = None
            continue
        cur = {"s": m.group(2), "m": {}}
        classes[name] = cur
        continue
    if line.strip() == "end":
        cur = None
        continue
    if cur is None:
        continue
    s = line.strip()
    if s.startswith("@["):
        continue
    m = re.match(r"function (\w+)\(", s)
    if m:
        cur["m"][m.group(1)] = "f"
        continue
    m = re.match(r"\[?\"?(\w+)\"?\]?\s*:\s*(.+)$", s)
    if m:
        t = m.group(2)
        if t.startswith("RBXScriptSignal"):
            cur["m"][m.group(1)] = "e"
        else:
            base = t.split("<")[0].strip().rstrip("?")
            cur["m"][m.group(1)] = "p:" + base
# Nur Klassen, die von Instance abstammen
def isinst(n):
    while n:
        if n in ("Instance", "Object"):
            return True
        n = classes.get(n, {}).get("s")
    return False
out = {n: c for n, c in classes.items() if isinst(n)}
json.dump({"classes": out, "creatable": meta.get("CREATABLE_INSTANCES", [])}, open(sys.argv[2] if len(sys.argv) > 2 else "roblox_api.json", "w"), separators=(",", ":"))
print(len(out), "Klassen")
