#!/usr/bin/env python3
"""Static checks for HF Companion that need no Connect IQ SDK.

Catches the mistakes a compiler would only report much later (or never):
settings that point at missing properties, code that reads a property that
does not exist, a launcher icon of the wrong size, a fallback feed URL that
does not match the mirror workflow, and unit-test files whose helpers would be
run as tests or shipped in release builds.

Run from anywhere:  python3 tools/check_project.py
Exit code 0 = all checks passed, 1 = at least one failed.
"""
import os
import re
import struct
import sys
import xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
IQ = "{http://www.garmin.com/xml/connectiq}"
errors = []


def fail(msg):
    errors.append(msg)


def read(rel):
    with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
        return f.read()


def mc_files(folder):
    out = []
    for dirpath, _, names in os.walk(os.path.join(ROOT, folder)):
        out += [os.path.join(dirpath, n) for n in names if n.endswith(".mc")]
    return sorted(out)


def strip_comments(src):
    src = re.sub(r"/\*.*?\*/", "", src, flags=re.S)
    return re.sub(r"//[^\n]*", "", src)


def check_manifest():
    root = ET.parse(os.path.join(ROOT, "manifest.xml")).getroot()
    app = root.find(IQ + "application")
    if app is None:
        fail("manifest.xml: no <iq:application>")
        return []
    products = [p.get("id") for p in app.iter(IQ + "product")]
    if not products:
        fail("manifest.xml: no products")
    if len(products) != len(set(products)):
        fail("manifest.xml: duplicate product ids")
    if not any(p.startswith("instinct") for p in products):
        fail("manifest.xml: no Instinct product")
    if not any(p.startswith("fenix") for p in products):
        fail("manifest.xml: no Fenix product")
    perms = [p.get("id") for p in app.iter(IQ + "uses-permission")]
    if "Communications" not in perms:
        fail("manifest.xml: the Communications permission is required for web requests")
    if app.get("type") != "watch-app":
        fail("manifest.xml: type must stay watch-app")
    if not re.fullmatch(r"\d+\.\d+\.\d+", app.get("version", "")):
        fail("manifest.xml: version must look like 1.2.3")
    entry = app.get("entry")
    sources = "".join(read(os.path.relpath(p, ROOT)) for p in mc_files("source"))
    if not re.search(r"class\s+%s\s+extends\s+Application\.AppBase" % re.escape(entry or "?"), sources):
        fail("manifest.xml: entry class %r not found in source/" % entry)
    return products


def check_resources():
    props = ET.parse(os.path.join(ROOT, "resources/settings/properties.xml")).getroot()
    prop_types = {p.get("id"): p.get("type") for p in props.iter("property")}

    settings = ET.parse(os.path.join(ROOT, "resources/settings/settings.xml")).getroot()
    for s in settings.iter("setting"):
        key = (s.get("propertyKey") or "").replace("@Properties.", "")
        if key not in prop_types:
            fail("settings.xml: setting points at missing property %r" % key)
        cfg = s.find("settingConfig")
        if cfg is not None and cfg.get("type") == "list":
            values = [e.get("value") for e in cfg.iter("listEntry")]
            default = props.find("property[@id='%s']" % key)
            if default is not None and (default.text or "").strip() not in values:
                fail("settings.xml: default of %r is not one of its list values" % key)

    code = "".join(strip_comments(read(os.path.relpath(p, ROOT))) for p in mc_files("source"))
    for key in set(re.findall(r'setting\("([^"]+)"\)', code)) | set(
            re.findall(r'Properties\.getValue\("([^"]+)"\)', code)):
        if key not in prop_types:
            fail("source/: reads property %r that properties.xml does not define" % key)

    strings = ET.parse(os.path.join(ROOT, "resources/strings/strings.xml")).getroot()
    string_ids = {s.get("id") for s in strings.iter("string")}
    if "AppName" not in string_ids:
        fail("strings.xml: AppName missing (manifest name)")

    drawables = ET.parse(os.path.join(ROOT, "resources/drawables/drawables.xml")).getroot()
    for b in drawables.iter("bitmap"):
        path = os.path.join(ROOT, "resources/drawables", b.get("filename"))
        if not os.path.isfile(path):
            fail("drawables.xml: missing file %s" % b.get("filename"))
            continue
        with open(path, "rb") as f:
            head = f.read(24)
        if head[:8] != b"\x89PNG\r\n\x1a\n":
            fail("%s is not a PNG" % b.get("filename"))
        elif b.get("id") == "LauncherIcon":
            w, h = struct.unpack(">II", head[16:24])
            if (w, h) != (65, 65):
                fail("launcher icon is %dx%d; the Fenix 8 Pro definition expects 65x65" % (w, h))


def check_feed_mirror():
    feed = read("source/Feed.mc")
    urls = re.findall(r'"(https://[^"]+)"', feed)
    raw = [u for u in urls if u.startswith("https://raw.githubusercontent.com/")]
    if not raw:
        fail("Feed.mc: no raw.githubusercontent.com fallback source")
        return
    m = re.fullmatch(r"https://raw\.githubusercontent\.com/([^/]+/[^/]+)/([^/]+)/(.+)", raw[0])
    if not m:
        fail("Feed.mc: cannot read the mirror URL %s" % raw[0])
        return
    repo, branch, path = m.groups()
    wf = read(".github/workflows/feed-mirror.yml")
    if not re.search(r"MIRROR_BRANCH:\s*%s\s*$" % re.escape(branch), wf, re.M):
        fail("feed-mirror.yml publishes to a different branch than Feed.mc reads (%s)" % branch)
    if not re.search(r"MIRROR_FILE:\s*%s\s*$" % re.escape(path), wf, re.M):
        fail("feed-mirror.yml writes a different file than Feed.mc reads (%s)" % path)
    gh_repo = os.environ.get("GITHUB_REPOSITORY")
    if gh_repo and gh_repo.lower() != repo.lower():
        print("note: Feed.mc reads the mirror of %s; this is %s" % (repo, gh_repo))
    ci = read(".github/workflows/ciq.yml")
    if branch not in ci:
        fail("ciq.yml should ignore pushes to the %s branch" % branch)


def check_tests():
    files = mc_files("test")
    if not files:
        fail("test/: no unit tests")
        return
    names = []
    for path in files:
        rel = os.path.relpath(path, ROOT)
        src = strip_comments(read(rel))
        # Top-level declarations must all be (:test): anything else would be
        # compiled into release builds.
        depth = 0
        pending_test = False
        for line in src.splitlines():
            stripped = line.strip()
            if depth == 0 and stripped:
                if stripped.startswith("(:test)"):
                    pending_test = True
                elif re.match(r"(import|using)\s", stripped):
                    pass
                elif re.match(r"(function|class|module)\s", stripped):
                    if not pending_test:
                        fail("%s: top-level %r is not annotated (:test)" % (rel, stripped[:60]))
                    m = re.match(r"function\s+(\w+)\s*\(([^)]*)\)", stripped)
                    if m:
                        name, params = m.groups()
                        names.append(name)
                        # The runner calls every global (:test) function with a
                        # logger: helpers must live in a (:test) class instead.
                        if not name.startswith("test"):
                            fail("%s: global (:test) function %s is not named test*" % (rel, name))
                        if "Logger" not in params:
                            fail("%s: test %s must take a Test.Logger" % (rel, name))
                    pending_test = False
            depth += line.count("{") - line.count("}")
    dupes = sorted({n for n in names if names.count(n) > 1})
    if dupes:
        fail("test/: duplicate test names %s" % ", ".join(dupes))
    if len(names) < 10:
        fail("test/: only %d tests found" % len(names))
    print("found %d unit tests" % len(names))


def main():
    products = check_manifest()
    check_resources()
    check_feed_mirror()
    check_tests()
    print("products: %s" % " ".join(products))
    if errors:
        for e in errors:
            print("FAIL: " + e)
        return 1
    print("all static checks passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
