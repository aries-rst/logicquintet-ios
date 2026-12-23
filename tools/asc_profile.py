"""Makes the App ID and the App Store profile with the App Store Connect key and saves the profile: asc_profile.py cert.p12 out.mobileprovision
Only signing is touched here: no versions, no submissions."""
import base64, os, subprocess, sys, time
import jwt, requests
KID, ISS, KEY = os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"], os.environ["ASC_KEY"]
if "BEGIN" not in KEY: KEY = base64.b64decode(KEY).decode()
BUNDLE, NAME = os.environ["BUNDLE_ID"], os.environ["PROFILE_NAME"]
B = "https://api.appstoreconnect.apple.com"
def call(m, p, body=None, ok=True):
    t = jwt.encode({"iss": ISS, "iat": int(time.time()), "exp": int(time.time()) + 900, "aud": "appstoreconnect-v1"}, KEY, algorithm="ES256", headers={"kid": KID})
    r = requests.request(m, B + p, headers={"Authorization": "Bearer " + t}, json=body, timeout=60)
    if r.status_code >= 300 and ok: sys.exit(f"App Store Connect: {m} {p} {r.status_code} {r.text[:600]}")
    return r.json() if r.text else {}
def serial(p12):
    for extra in ([], ["-legacy"]):
        x = subprocess.run(["openssl", "pkcs12", "-in", p12, "-nokeys", "-clcerts", "-passin", "env:P12_PASSWORD", *extra], capture_output=True, text=True)
        if x.returncode == 0 and "BEGIN" in x.stdout: return int(subprocess.run(["openssl", "x509", "-noout", "-serial"], input=x.stdout, capture_output=True, text=True).stdout.strip().split("=")[1], 16)
    sys.exit("The certificate does not open: check BUILD_CERTIFICATE_BASE64 and P12_PASSWORD")
sn = serial(sys.argv[1])
certs = call("GET", "/v1/certificates?limit=200")["data"]
cert = next((c["id"] for c in certs if int(c["attributes"]["serialNumber"], 16) == sn), None)
if not cert: sys.exit("This certificate is not in the developer account (revoked or expired)")
ids = [b for b in call("GET", f"/v1/bundleIds?filter[identifier]={BUNDLE}&limit=200")["data"] if b["attributes"]["identifier"] == BUNDLE]
bid = ids[0]["id"] if ids else call("POST", "/v1/bundleIds", {"data": {"type": "bundleIds", "attributes": {"identifier": BUNDLE, "name": "Logic Quintet", "platform": "IOS"}}})["data"]["id"]
print("App ID", "found" if ids else "created")
for p in call("GET", f"/v1/profiles?filter[name]={NAME}&limit=200")["data"]:
    if p["attributes"]["name"] != NAME: continue
    if p["attributes"]["profileState"] == "ACTIVE" and any(c["id"] == cert for c in call("GET", f"/v1/profiles/{p['id']}/certificates")["data"]): prof = p; print("profile found"); break
    call("DELETE", f"/v1/profiles/{p['id']}")
else:
    prof = call("POST", "/v1/profiles", {"data": {"type": "profiles", "attributes": {"name": NAME, "profileType": "IOS_APP_STORE"}, "relationships": {
        "bundleId": {"data": {"type": "bundleIds", "id": bid}}, "certificates": {"data": [{"type": "certificates", "id": cert}]}}}})["data"]; print("profile created")
open(sys.argv[2], "wb").write(base64.b64decode(prof["attributes"]["profileContent"]))
