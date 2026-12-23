"""Update 1.1 of the four published apps (Checkers, Chess, MyOffice, My Family Tree): the new version record, "What's new", site links,
the two new age-rating questions, the newest build. MODE=look only reads. It never submits anything: the owner presses that button himself."""
import base64, json, os, re, sys, time
import jwt, requests
KID, ISS, KEY = os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"], os.environ["ASC_KEY"]
if "BEGIN" not in KEY: KEY = base64.b64decode(KEY).decode()
FILL = os.environ.get("MODE") == "fill"
B = "https://api.appstoreconnect.apple.com"; SITE = "https://arestilabs.com"; VER = "1.1"
APPS = {"6828566267": "Checkers", "6823191045": "Chess", "6812275191": "MyOffice", "6812227993": "Family"}
NEW = {"en": "• Privacy Policy and Terms of Use are now available inside the app\n• Minor improvements", "ru": "• Политика конфиденциальности и условия использования теперь доступны прямо в приложении\n• Небольшие улучшения"}
EDIT = ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"); bad = []
def H(): return {"Authorization": "Bearer " + jwt.encode({"iss": ISS, "iat": int(time.time()), "exp": int(time.time()) + 900, "aud": "appstoreconnect-v1"}, KEY, algorithm="ES256", headers={"kid": KID})}
def call(m, p, body=None):
    r = requests.request(m, B + p, headers=H(), json=body, timeout=90)
    if r.status_code >= 300: print("ERR", m, p, r.status_code, r.text[:600]); bad.append(p); return {}
    return r.json() if r.text else {}
def res(t, i=None, at=None, rel=None):
    d = {"type": t}
    if i: d["id"] = i
    if at is not None: d["attributes"] = at
    if rel: d["relationships"] = {k: {"data": v} for k, v in rel.items()}
    return {"data": d}
def ref(t, i): return {"type": t, "id": i}
def show(d): return {k: v for k, v in d.items() if v not in ("NONE", False)}
def mask(s): return re.sub(r"\+?\d[\d ()-]{7,}\d", "<phone>", re.sub(r"\S+@\S+", "<mail>", s))
def look(app, name):
    print("=====", name)
    vs = call("GET", f"/v1/apps/{app}/appStoreVersions?filter[platform]=IOS&limit=5").get("data", [])
    for v in vs:
        a = v["attributes"]; b = call("GET", f"/v1/appStoreVersions/{v['id']}/build").get("data")
        print("version", a["versionString"], a["appStoreState"], a.get("releaseType"), "build", b and b["attributes"]["version"])
        for l in call("GET", f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations").get("data", []):
            x = l["attributes"]; print("  ", x["locale"], "| support", x.get("supportUrl"), "| marketing", x.get("marketingUrl"), "| new:", repr((x.get("whatsNew") or "")[:60]))
        d = call("GET", f"/v1/appStoreVersions/{v['id']}/appStoreReviewDetail").get("data")
        if d:
            n = d["attributes"].get("notes") or ""; print("   notes", len(n), "| demo account:", d["attributes"].get("demoAccountRequired"))
            for s in re.split(r"(?<=[.!?])\s+|\n", n):
                if re.search(r"\bads?\b|advert|admob|version|1\.0|iPad|arestilabs|claude\.ai", s, re.I): print("     ·", mask(s)[:220])
    for i in call("GET", f"/v1/apps/{app}/appInfos").get("data", []):
        ar = call("GET", f"/v1/appInfos/{i['id']}/ageRatingDeclaration").get("data"); at = ar["attributes"] if ar else {}
        print("info", i["attributes"].get("appStoreState"), "age", show(at), "| new questions:", {k: v for k, v in at.items() if re.search("ocation|dating|social", k)})
        for l in call("GET", f"/v1/appInfos/{i['id']}/appInfoLocalizations").get("data", []): print("  ", l["attributes"]["locale"], l["attributes"].get("privacyPolicyUrl"))
    print("builds", [(b["attributes"]["version"], b["attributes"]["processingState"]) for b in call("GET", f"/v1/builds?filter[app]={app}&sort=-uploadedDate&limit=4").get("data", [])])
def fill(app, name):
    print("=====", name)
    vs = call("GET", f"/v1/apps/{app}/appStoreVersions?filter[platform]=IOS&limit=5").get("data", [])
    v = next((x for x in vs if x["attributes"]["appStoreState"] in EDIT), None)
    if not v:
        v = call("POST", "/v1/appStoreVersions", res("appStoreVersions", None, {"platform": "IOS", "versionString": VER, "releaseType": "MANUAL"}, {"app": ref("apps", app)})).get("data")
        if not v: return
        print("version", VER, "created")
    v = v["id"]; time.sleep(3)
    for l in call("GET", f"/v1/appStoreVersions/{v}/appStoreVersionLocalizations").get("data", []):
        loc = l["attributes"]["locale"]
        call("PATCH", f"/v1/appStoreVersionLocalizations/{l['id']}", res("appStoreVersionLocalizations", l["id"], {"whatsNew": NEW["ru" if loc.startswith("ru") else "en"], "supportUrl": SITE, "marketingUrl": SITE}))
    for i in call("GET", f"/v1/apps/{app}/appInfos").get("data", []):
        if i["attributes"].get("appStoreState") not in EDIT: continue
        for l in call("GET", f"/v1/appInfos/{i['id']}/appInfoLocalizations").get("data", []):
            if l["attributes"].get("privacyPolicyUrl") != SITE + "/privacy": call("PATCH", f"/v1/appInfoLocalizations/{l['id']}", res("appInfoLocalizations", l["id"], {"privacyPolicyUrl": SITE + "/privacy"})); print("privacy link fixed", l["attributes"]["locale"])
        ar = call("GET", f"/v1/appInfos/{i['id']}/ageRatingDeclaration").get("data"); at = ar["attributes"]
        no = {k: False for k, x in at.items() if x is None and re.search("ocation|dating|social", k)}  # only the unanswered new ones
        if no: call("PATCH", f"/v1/ageRatingDeclarations/{ar['id']}", res("ageRatingDeclarations", ar["id"], no)); print("age: answered NO:", list(no))
    bs = call("GET", f"/v1/builds?filter[app]={app}&filter[preReleaseVersion.version]={VER}&sort=-uploadedDate&limit=3").get("data", [])
    ok = next((b["id"] for b in bs if b["attributes"]["processingState"] == "VALID"), None)
    if ok: call("PATCH", f"/v1/appStoreVersions/{v}/relationships/build", {"data": ref("builds", ok)}); print("build is put into the version")
    for g in call("GET", f"/v1/apps/{app}/betaGroups").get("data", []) if ok else []:
        x = g["attributes"]
        if x.get("isInternalGroup"):
            if not x.get("hasAccessToAllBuilds"): call("POST", f"/v1/betaGroups/{g['id']}/relationships/builds", {"data": [ref("builds", ok)]})
            print("TestFlight group", x["name"], "| gets the build | testers", len(call("GET", f"/v1/betaGroups/{g['id']}/betaTesters?limit=50").get("data", [])))
    if not ok: print("no ready", VER, "build yet", [(b["attributes"]["version"], b["attributes"]["processingState"]) for b in bs]); bad.append("build")
for a, n in APPS.items():
    if FILL: fill(a, n)
    look(a, n)
ar = call("GET", "/v1/apps/6851065803/appInfos")["data"][0]["id"]
print("Logic Quintet age keys:", sorted(k for k in call("GET", f"/v1/appInfos/{ar}/ageRatingDeclaration")["data"]["attributes"]))
print("NOT SUBMITTED", "with errors: " + ", ".join(bad) if bad else "OK"); sys.exit(1 if bad else 0)
