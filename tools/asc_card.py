"""Fills the App Store Connect card of Logic Quintet: texts, categories, age rating, review notes, free price, the purchase, screenshots, TestFlight group.
It never submits anything for review: the owner presses that button himself. Start: Actions -> Store card -> Run workflow."""
import base64, glob, hashlib, json, os, re, sys, time
import jwt, requests
KID, ISS, KEY = os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"], os.environ["ASC_KEY"]
if "BEGIN" not in KEY: KEY = base64.b64decode(KEY).decode()
B = "https://api.appstoreconnect.apple.com"; BUNDLE = "com.aries-rst.logicquintet.app"; IAP_ID = "com.ariesrst.logicquintet.app.premium"; IAP_PRICE = "9.99"
SITE = "https://arestilabs.com"; PRIV = SITE + "/privacy"; EDIT = ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED")
bad = []
def H(): return {"Authorization": "Bearer " + jwt.encode({"iss": ISS, "iat": int(time.time()), "exp": int(time.time()) + 900, "aud": "appstoreconnect-v1"}, KEY, algorithm="ES256", headers={"kid": KID})}
def call(m, p, body=None, quiet=False):
    r = requests.request(m, p if p.startswith("http") else B + p, headers=H(), json=body, timeout=90)
    if r.status_code >= 300:
        if not quiet: print("ERR", m, p, r.status_code, r.text[:700]); bad.append(p)
        return {}
    return r.json() if r.text else {}
def pages(p):
    out, url = [], B + p
    while url: j = call("GET", url); out += j.get("data", []); url = j.get("links", {}).get("next")
    return out
def res(t, i=None, at=None, rel=None):
    d = {"type": t}
    if i: d["id"] = i
    if at is not None: d["attributes"] = at
    if rel: d["relationships"] = {k: {"data": v} for k, v in rel.items()}
    return {"data": d}
def ref(t, i): return {"type": t, "id": i}

T = json.load(open("store/card.json", encoding="utf-8"))
for l, t in T["loc"].items(): assert len(t["name"]) <= 30 and len(t["sub"]) <= 30 and len(t["kw"]) <= 100 and len(t["promo"]) <= 170 and len(t["desc"]) <= 4000, l

apps = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}").get("data")
if not apps: sys.exit("There is no app record in App Store Connect yet")
APP = apps[0]["id"]; print("APP", APP, apps[0]["attributes"]["name"])
call("PATCH", f"/v1/apps/{APP}", res("apps", APP, {"contentRightsDeclaration": "DOES_NOT_USE_THIRD_PARTY_CONTENT"}))

# ---- name, categories ----
ai = call("GET", f"/v1/apps/{APP}/appInfos")["data"]
info = ([a for a in ai if a["attributes"].get("appStoreState") in EDIT] or ai)[0]["id"]
call("PATCH", f"/v1/appInfos/{info}", res("appInfos", info, None, {"primaryCategory": ref("appCategories", "GAMES"), "primarySubcategoryOne": ref("appCategories", "GAMES_PUZZLE"), "primarySubcategoryTwo": ref("appCategories", "GAMES_BOARD")}))
ls = {l["attributes"]["locale"]: l["id"] for l in call("GET", f"/v1/appInfos/{info}/appInfoLocalizations")["data"]}
for loc, t in T["loc"].items():
    at = {"name": t["name"], "subtitle": t["sub"], "privacyPolicyUrl": PRIV}
    if loc in ls: call("PATCH", f"/v1/appInfoLocalizations/{ls[loc]}", res("appInfoLocalizations", ls[loc], at))
    else: call("POST", "/v1/appInfoLocalizations", res("appInfoLocalizations", None, dict(at, locale=loc), {"appInfo": ref("appInfos", info)}))
# ---- the version ----
vs = call("GET", f"/v1/apps/{APP}/appStoreVersions?filter[platform]=IOS&limit=5")["data"]
v = [x for x in vs if x["attributes"]["appStoreState"] in EDIT][0]["id"]
call("PATCH", f"/v1/appStoreVersions/{v}", res("appStoreVersions", v, {"copyright": "2026 Rustamjon Suvanqulov", "releaseType": "MANUAL"}))
vl = {l["attributes"]["locale"]: l["id"] for l in call("GET", f"/v1/appStoreVersions/{v}/appStoreVersionLocalizations")["data"]}
for loc, t in T["loc"].items():
    at = {"description": t["desc"], "keywords": t["kw"], "promotionalText": t["promo"], "supportUrl": SITE, "marketingUrl": SITE}
    if loc in vl: call("PATCH", f"/v1/appStoreVersionLocalizations/{vl[loc]}", res("appStoreVersionLocalizations", vl[loc], at))
    else: vl[loc] = call("POST", "/v1/appStoreVersionLocalizations", res("appStoreVersionLocalizations", None, dict(at, locale=loc), {"appStoreVersion": ref("appStoreVersions", v)})).get("data", {}).get("id")
# ---- age rating: nothing of the list; the app shows ads ----
ar = call("GET", f"/v1/appInfos/{info}/ageRatingDeclaration").get("data")
if ar and ar["attributes"].get("advertising") is not None: print("age rating is already answered, left as is:", {k: v for k, v in ar["attributes"].items() if v not in ("NONE", False)})
elif ar:
    at = {k: "NONE" for k in "alcoholTobaccoOrDrugUseOrReferences contests gamblingSimulated horrorOrFearThemes matureOrSuggestiveThemes medicalOrTreatmentInformation profanityOrCrudeHumor sexualContentGraphicAndNudity sexualContentOrNudity violenceCartoonOrFantasy violenceRealistic violenceRealisticProlongedGraphicOrSadistic gunsOrOtherWeapons".split()}
    at.update({"gambling": False, "unrestrictedWebAccess": False, "lootBox": False, "advertising": True, "healthOrWellnessTopics": False, "messagingAndChat": False, "parentalControls": False, "ageAssurance": False, "userGeneratedContent": False})
    for _ in range(14):
        r = requests.patch(B + f"/v1/ageRatingDeclarations/{ar['id']}", headers=H(), json=res("ageRatingDeclarations", ar["id"], at), timeout=60)
        if r.status_code < 300: print("age rating ok"); break
        u = re.search(r"[Uu]nknown attribute '?(\w+)", r.text) or re.search(r"'(\w+)' is not a valid", r.text) or re.search(r"attribute '(\w+)'", r.text) or re.search(r"/data/attributes/(\w+)", r.text)
        print("age retry", r.status_code, r.text[:300])
        if u and u.group(1) in at: del at[u.group(1)]
        elif u: at[u.group(1)] = False
        else: bad.append("age"); break
# ---- review notes; the phone is taken from the other app of the owner ----
rd = {"contactFirstName": "Rustamjon", "contactLastName": "Suvanqulov", "contactEmail": "games.dev4u@gmail.com", "demoAccountRequired": False, "notes": T["notes"]}
for a in call("GET", "/v1/apps?limit=50").get("data", []):
    if a["id"] == APP or rd.get("contactPhone"): continue
    for x in call("GET", f"/v1/apps/{a['id']}/appStoreVersions?limit=1", quiet=True).get("data", []):
        d = call("GET", f"/v1/appStoreVersions/{x['id']}/appStoreReviewDetail", quiet=True).get("data")
        if d and d["attributes"].get("contactPhone"): rd["contactPhone"] = d["attributes"]["contactPhone"]
ex = call("GET", f"/v1/appStoreVersions/{v}/appStoreReviewDetail").get("data")
if ex: call("PATCH", f"/v1/appStoreReviewDetails/{ex['id']}", res("appStoreReviewDetails", ex["id"], rd))
else: call("POST", "/v1/appStoreReviewDetails", res("appStoreReviewDetails", None, rd, {"appStoreVersion": ref("appStoreVersions", v)}))
# ---- the app is free, everywhere ----
if not call("GET", f"/v1/apps/{APP}/appPriceSchedule", quiet=True).get("data") or not call("GET", f"/v1/appPriceSchedules/{APP}/manualPrices", quiet=True).get("data"):
    free = [p for p in call("GET", f"/v1/apps/{APP}/appPricePoints?filter[territory]=USA&limit=200")["data"] if float(p["attributes"]["customerPrice"]) == 0]
    b = res("appPriceSchedules", None, None, {"app": ref("apps", APP), "baseTerritory": ref("territories", "USA"), "manualPrices": [ref("appPrices", "${p0}")]})
    b["included"] = [res("appPrices", "${p0}", {"startDate": None}, {"appPricePoint": ref("appPricePoints", free[0]["id"])})["data"]]
    call("POST", "/v1/appPriceSchedules", b); print("price: free")
terr = [t["id"] for t in pages("/v1/territories?limit=200")]
if not call("GET", f"/v1/apps/{APP}/appAvailabilityV2", quiet=True).get("data"):
    # like the other apps of the owner: everywhere but mainland China, where games need a licence number
    b = res("appAvailabilities", None, {"availableInNewTerritories": True}, {"app": ref("apps", APP), "territoryAvailabilities": [ref("territoryAvailabilities", "${%s}" % t) for t in terr]})
    b["included"] = [res("territoryAvailabilities", "${%s}" % t, {"available": t != "CHN"}, {"territory": ref("territories", t)})["data"] for t in terr]
    call("POST", "/v2/appAvailabilities", b); print("availability", len(terr) - 1)
# ---- Premium ----
iap = next((i for i in call("GET", f"/v1/apps/{APP}/inAppPurchasesV2?limit=50").get("data", []) if i["attributes"]["productId"] == IAP_ID), None)
if not iap: iap = call("POST", "/v2/inAppPurchases", res("inAppPurchases", None, {"name": "Premium", "productId": IAP_ID, "inAppPurchaseType": "NON_CONSUMABLE", "familySharable": False, "reviewNote": T["iapNote"]}, {"app": ref("apps", APP)})).get("data")
IID = iap["id"]; print("IAP", IID, iap["attributes"].get("state"))
il = {l["attributes"]["locale"]: l["id"] for l in call("GET", f"/v2/inAppPurchases/{IID}/inAppPurchaseLocalizations").get("data", [])}
for loc, t in T["loc"].items():
    at = {"name": t["iap"][0], "description": t["iap"][1]}; assert len(at["description"]) <= 55
    if loc in il: call("PATCH", f"/v1/inAppPurchaseLocalizations/{il[loc]}", res("inAppPurchaseLocalizations", il[loc], at))
    else: call("POST", "/v1/inAppPurchaseLocalizations", res("inAppPurchaseLocalizations", None, dict(at, locale=loc), {"inAppPurchaseV2": ref("inAppPurchases", IID)}))
if not call("GET", f"/v2/inAppPurchases/{IID}/iapPriceSchedule", quiet=True).get("data"):
    pt = [p for p in pages(f"/v2/inAppPurchases/{IID}/pricePoints?filter[territory]=USA&limit=200") if p["attributes"]["customerPrice"] == IAP_PRICE]
    b = res("inAppPurchasePriceSchedules", None, None, {"inAppPurchase": ref("inAppPurchases", IID), "baseTerritory": ref("territories", "USA"), "manualPrices": [ref("inAppPurchasePrices", "${p0}")]})
    b["included"] = [res("inAppPurchasePrices", "${p0}", {"startDate": None}, {"inAppPurchasePricePoint": ref("inAppPurchasePricePoints", pt[0]["id"])})["data"]]
    call("POST", "/v1/inAppPurchasePriceSchedules", b); print("Premium price", IAP_PRICE)
if not call("GET", f"/v2/inAppPurchases/{IID}/inAppPurchaseAvailability", quiet=True).get("data"):
    call("POST", "/v1/inAppPurchaseAvailabilities", res("inAppPurchaseAvailabilities", None, {"availableInNewTerritories": True}, {"inAppPurchase": ref("inAppPurchases", IID), "availableTerritories": [ref("territories", t) for t in terr if t != "CHN"]}))
# ---- pictures ----
def upload(path, typ, rel, f):
    data = open(f, "rb").read(); r = call("POST", path, res(typ, None, {"fileName": os.path.basename(f), "fileSize": len(data)}, rel)).get("data")
    if not r: return
    for op in r["attributes"]["uploadOperations"]: requests.put(op["url"], headers={h["name"]: h["value"] for h in op["requestHeaders"]}, data=data[op["offset"]:op["offset"] + op["length"]], timeout=120).raise_for_status()
    call("PATCH", f"{path}/{r['id']}", res(typ, r["id"], {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()})); print("uploaded", f)
if os.path.exists("store/iap_review.png") and not call("GET", f"/v2/inAppPurchases/{IID}/appStoreReviewScreenshot", quiet=True).get("data"):
    upload("/v1/inAppPurchaseAppStoreReviewScreenshots", "inAppPurchaseAppStoreReviewScreenshots", {"inAppPurchaseV2": ref("inAppPurchases", IID)}, "store/iap_review.png")
for loc in T["loc"]:
    fs = sorted(glob.glob(f"store/{loc}/*.jpg"))
    if not fs or not vl.get(loc): continue
    sets = call("GET", f"/v1/appStoreVersionLocalizations/{vl[loc]}/appScreenshotSets")["data"]
    st = next((s["id"] for s in sets if s["attributes"]["screenshotDisplayType"] == "APP_IPHONE_67"), None) or call("POST", "/v1/appScreenshotSets", res("appScreenshotSets", None, {"screenshotDisplayType": "APP_IPHONE_67"}, {"appStoreVersionLocalization": ref("appStoreVersionLocalizations", vl[loc])}))["data"]["id"]
    for s in call("GET", f"/v1/appScreenshotSets/{st}/appScreenshots")["data"]: call("DELETE", f"/v1/appScreenshots/{s['id']}")
    for f in fs: upload("/v1/appScreenshots", "appScreenshots", {"appScreenshotSet": ref("appScreenshotSets", st)}, f)
# ---- TestFlight: the internal group with the owner's testers, no outside testers (they need a review) ----
g = next((x for x in call("GET", f"/v1/apps/{APP}/betaGroups").get("data", []) if x["attributes"]["isInternalGroup"]), None)
if not g: g = call("POST", "/v1/betaGroups", res("betaGroups", None, {"name": "Test-iOS", "isInternalGroup": True, "hasAccessToAllBuilds": True}, {"app": ref("apps", APP)})).get("data")
# the same people as in the other apps; e-mails are never printed, the log is public
people = {}
for a in call("GET", "/v1/apps?limit=50").get("data", []):
    if a["id"] == APP: continue
    for x in call("GET", f"/v1/apps/{a['id']}/betaGroups", quiet=True).get("data", []):
        if x["attributes"]["isInternalGroup"]:
            for t in call("GET", f"/v1/betaGroups/{x['id']}/betaTesters?limit=200", quiet=True).get("data", []):
                m = t["attributes"].get("email")
                if m: people[m.lower()] = t
have = {(t["attributes"].get("email") or "").lower() for t in call("GET", f"/v1/betaGroups/{g['id']}/betaTesters?limit=200").get("data", [])} if g else set()
print("testers", len(people), "already in the group", len(have))
for m, t in people.items():
    if not g or m in have: continue
    at = {k: v for k, v in {"email": m, "firstName": t["attributes"].get("firstName"), "lastName": t["attributes"].get("lastName")}.items() if v}
    r = requests.post(B + "/v1/betaTesters", headers=H(), json=res("betaTesters", None, at, {"betaGroups": [ref("betaGroups", g["id"])]}), timeout=60)
    if r.status_code >= 300:
        err = [(e.get("code"), re.sub(r"\S+@\S+", "<mail>", e.get("detail", ""))) for e in r.json().get("errors", [])]
        r = requests.post(B + f"/v1/betaGroups/{g['id']}/relationships/betaTesters", headers=H(), json={"data": [ref("betaTesters", t["id"])]}, timeout=60)
        print("tester", r.status_code, err if r.status_code >= 300 else "added")
    else: print("tester added")
if g: print("in the group", len(call("GET", f"/v1/betaGroups/{g['id']}/betaTesters?limit=200").get("data", [])))
if g:
    inside = {(t["attributes"].get("email") or "").lower() for t in call("GET", f"/v1/betaGroups/{g['id']}/betaTesters?limit=200").get("data", [])}
    for u in call("GET", "/v1/users?limit=100").get("data", []):
        q = u["attributes"]; print("user", q.get("roles"), "all apps:", q.get("allAppsVisible"), "tester:", (q.get("username") or "").lower() in people, "in the group:", (q.get("username") or "").lower() in inside)
    print("invited, not accepted yet:", len(call("GET", "/v1/userInvitations?limit=50", quiet=True).get("data", [])))
bs = call("GET", f"/v1/builds?filter[app]={APP}&sort=-uploadedDate&limit=5").get("data", [])
print("builds", [(b["attributes"]["version"], b["attributes"]["processingState"]) for b in bs])
ok = next((b["id"] for b in bs if b["attributes"]["processingState"] == "VALID"), None)
if ok: call("PATCH", f"/v1/appStoreVersions/{v}/relationships/build", {"data": ref("builds", ok)}); print("the newest build is put into the version")
print("DONE, not submitted" if not bad else "DONE WITH ERRORS: " + ", ".join(bad)); sys.exit(1 if bad else 0)
