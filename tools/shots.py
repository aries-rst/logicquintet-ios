"""Starts the app in the simulator on the asked screens and saves pictures: shots.py App.app outdir sudoku_ru go_en ..."""
import json, subprocess, sys, time
app, out, names = sys.argv[1], sys.argv[2], sys.argv[3:]
def sh(*a, **k): return subprocess.run(a, capture_output=True, text=True, **k)
rt = [r for r in json.loads(sh("xcrun", "simctl", "list", "runtimes", "-j").stdout)["runtimes"] if r["isAvailable"] and r["platform"] == "iOS"]
rt.sort(key=lambda r: [int(x) for x in r["version"].split(".")]); r = rt[-1]
ty = [t for t in r["supportedDeviceTypes"] if "Pro Max" in t["name"]]; t = sorted(ty, key=lambda t: t["name"])[-1]
print(r["name"], t["name"])
u = sh("xcrun", "simctl", "create", "shots", t["identifier"], r["identifier"]).stdout.strip()
sh("xcrun", "simctl", "boot", u); sh("xcrun", "simctl", "bootstatus", u, "-b")
sh("xcrun", "simctl", "status_bar", u, "override", "--time", "9:41", "--batteryState", "charged", "--batteryLevel", "100", "--cellularBars", "4", "--wifiBars", "3")
print(sh("xcrun", "simctl", "install", u, app).stderr); b = "com.aries-rst.logicquintet.app"
for n in names:
    sh("xcrun", "simctl", "terminate", u, b); e = sh("xcrun", "simctl", "launch", u, b, "-shot", n).stderr
    time.sleep(9); e += sh("xcrun", "simctl", "io", u, "screenshot", "--type=png", f"{out}/{n}.png").stderr
    print(n, "" if "Wrote" in e else e)
print(sh("bash", "-c", "ls ~/Library/Logs/DiagnosticReports | grep -i logic").stdout)
