#!/usr/bin/env python3
"""Gives an uploaded build to the TestFlight group "Distribution".

  scripts/testflight-group.py check              the key works and the group is right
  scripts/testflight-group.py add 1.2.3 456      waits for Apple, then adds the build

ASC_KEY_PATH, ASC_KEY_ID and ASC_ISSUER_ID name an App Store Connect API key.
Only Python's own library and openssl are used.
"""
import base64
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

HOST = os.environ.get("ASC_HOST", "https://api.appstoreconnect.apple.com")
BUNDLE = "de.specht-labs.needle"
GROUP = os.environ.get("TESTFLIGHT_GROUP", "Distribution")
PLATFORMS = {"IOS", "TV_OS"}
PATIENCE = float(os.environ.get("TESTFLIGHT_WAIT", "2700"))
PAUSE = float(os.environ.get("TESTFLIGHT_PAUSE", "30"))


def packed(b):
    return base64.urlsafe_b64encode(b).rstrip(b"=")


def raw(der):
    """openssl wraps the two numbers of a signature, Apple wants them bare."""
    def number(at):
        size = der[at + 1]
        return der[at + 2:at + 2 + size].lstrip(b"\0").rjust(32, b"\0"), at + 2 + size
    r, at = number(2)
    return r + number(at)[0]


def token():
    now = int(time.time())
    head = {"alg": "ES256", "kid": os.environ["ASC_KEY_ID"], "typ": "JWT"}
    body = {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"}
    text = b".".join(packed(json.dumps(x).encode()) for x in (head, body))
    der = subprocess.run(["openssl", "dgst", "-sha256", "-sign", os.environ["ASC_KEY_PATH"]],
                         input=text, capture_output=True, check=True).stdout
    return (text + b"." + packed(raw(der))).decode()


def call(path, query=None, body=None):
    url = HOST + path + ("?" + urllib.parse.urlencode(query) if query else "")
    request = urllib.request.Request(url, data=json.dumps(body).encode() if body else None, headers={
        "Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=60) as answer:
            text = answer.read()
            return json.loads(text) if text else {}
    except urllib.error.HTTPError as e:
        if e.code >= 500 or e.code == 429:
            raise
        if e.code == 401:
            sys.exit("Apple doesn't know this key. Either the Key ID or the Issuer ID isn't the one that belongs to the file, "
                     "or the key was revoked, or it's another kind of key: it has to come from App Store Connect, "
                     "Users and Access, Integrations, Team Keys, and not from the developer website")
        if e.code == 403:
            sys.exit(f'The key may not do this ({path}). It needs the access "Admin"')
        sys.exit(f"Apple refused {path}: {e.code} {e.read().decode(errors='replace')[:600]}")


def find():
    apps = call("/v1/apps", {"filter[bundleId]": BUNDLE})["data"]
    if not apps:
        sys.exit(f"The key can't see {BUNDLE}")
    groups = call("/v1/betaGroups", {"filter[app]": apps[0]["id"], "limit": 200})["data"]
    found = [g for g in groups if g["attributes"]["name"] == GROUP]
    if len(found) != 1:
        sys.exit(f'There has to be one TestFlight group named "{GROUP}", and there are {len(found)}')
    if found[0]["attributes"].get("hasAccessToAllBuilds"):
        sys.exit(f'"{GROUP}" gets every build by itself. Make it again without automatic distribution')
    return apps[0]["id"], found[0]["id"]


def add(version, build):
    app, group = find()
    end, given = time.monotonic() + PATIENCE, set()
    while given != PLATFORMS:
        for platform in sorted(PLATFORMS - given):
            try:
                builds = call("/v1/builds", {
                    "filter[app]": app, "filter[version]": build,
                    "filter[preReleaseVersion.version]": version,
                    "filter[preReleaseVersion.platform]": platform})["data"]
                state = builds[0]["attributes"]["processingState"] if builds else "not there yet"
                if state in ("FAILED", "INVALID"):
                    sys.exit(f"Apple couldn't process {platform} {version} ({build}): {state}")
                if state == "VALID":
                    call(f"/v1/betaGroups/{group}/relationships/builds",
                         body={"data": [{"type": "builds", "id": builds[0]["id"]}]})
                    given.add(platform)
                    print(f'"{GROUP}" has {platform} {version} ({build})', flush=True)
            except (urllib.error.URLError, TimeoutError) as e:
                print(f"Asking again: {e}", flush=True)
        if given != PLATFORMS:
            if time.monotonic() > end:
                sys.exit(f"Apple still hasn't processed {', '.join(sorted(PLATFORMS - given))}. Run the job again later")
            time.sleep(PAUSE)


if sys.argv[1:] == ["check"]:
    find()
    print(f'The key works, and "{GROUP}" only gets what it\'s given')
elif len(sys.argv) == 4 and sys.argv[1] == "add":
    add(*sys.argv[2:])
else:
    sys.exit(__doc__)
