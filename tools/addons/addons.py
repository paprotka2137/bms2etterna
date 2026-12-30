#!/usr/bin/env python3
"""Themes and noteskins for the site's Addons page (res-extensa.party/#/addons).

  python tools/addons/addons.py zip       # zip each addon into tools/addons/out/, previews into the site
  python tools/addons/addons.py manifest  # write leaderboard/site/public/addons.json from the zips
  python tools/addons/addons.py upload    # upload new/changed zips to R2 (addons/<file>)
  python tools/addons/addons.py all       # all three
  python tools/addons/addons.py stamp     # only write each addon's addon.json (the release CI does this)
  python tools/addons/addons.py all wired-theme   # any of these for the named addons only: the others'
                                          # zips and their entries in addons.json stay as they are

Each zip unpacks into the game folder: Themes/ECFN etterna/..., NoteSkins/kb7/<skin>/...
Only files git tracks go in, so the *.przed-* backups and other leftovers stay out (an addon git
doesn't track at all goes in whole, without those). "extra" folders are packed along with an addon.
An addon can be shipped under another name ("rename"): its folder in the zip gets that name.

The game's Updates & Addons screen (Themes/Res Extensa/BGAnimations/ScreenBMSAddons overlay.lua)
reads addons.json too. Every addon gets a "version": a hash of its files, so it changes exactly
when a file does. "zip" also writes that version into the addon's folder as addon.json (commit
it), and every zip carries it, so the game knows which version a player has. "builtin" addons
(the Res Extensa theme and noteskin) come with the game: the site's Addons page leaves them out,
and the game only offers them to programs at least as new as "build" (APP_DISPLAY_VERSION when
the manifest was written), since a newer theme can need the newer program.

The game downloads addons.json and the zips from the site (BMSUpdateURLAllowed in
src/Etterna/Singletons/DownloadManager.cpp lets the updater reach /addons* there).

The site serves the zips at /addons/<file> from the same R2 bucket as the convert packs
(bms7k-packs). addons.json is a static file of the site, so after "upload" deploy the site
(npx wrangler deploy in leaderboard/site) for a new or changed addon to show up.
Upload uses wrangler's login (the account that deploys the site). With the R2 keys of
tools/convertpacks/packs.py set (R2_ACCOUNT_ID, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY, needs
`pip install boto3`) it goes through R2's S3 API instead and skips zips already uploaded.
"""
import hashlib
import json
import os
import subprocess
import sys
import time
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = Path(__file__).resolve().parent / "out"
SITE = ROOT / "leaderboard" / "site" / "public"
PREVIEWS = SITE / "addons"  # served as /addons/<id>.png by the site's static files
STORED = {".ogg", ".mp3", ".wav", ".png", ".jpg", ".jpeg", ".mp4", ".avi", ".webm", ".ttf", ".otf"}
SKIP_NAMES = {"Thumbs.db", ".DS_Store", "desktop.ini"}
SKIP_EXT = {".old", ".bak", ".tmp", ".orig", ".unused"}
STAMP = "addon.json"  # the version, in the addon's folder (see above)
# one date for every file: the same files make the same zip (and checksum) on every machine
ZIP_DATE = (2020, 1, 1, 0, 0, 0)

ADDONS = [
    {
        "id": "res-extensa", "kind": "theme", "name": "Res Extensa", "src": "Themes/Res Extensa",
        "builtin": True,
        "desc": "The game's own theme: song select, gameplay, results, profile and the ranking.",
    },
    {
        "id": "res-extensa-noteskin", "kind": "noteskin", "name": "Res Extensa noteskin",
        "src": "NoteSkins/kb7/res-extensa", "builtin": True,
        "colors": ["White", "Blue", "White", "Blue", "White", "Blue", "White"],
        "desc": "The game's own 7K noteskin: plain notes and bars in the column colour, with a bursting hold bomb.",
    },
    {
        "id": "ecfn", "kind": "theme", "name": "ECFN", "src": "Themes/ECFN etterna",
        "desc": "The EC:FN beatoraja skin brought to Etterna: song select, gameplay and results in the "
                "ECFN look, with the BMS progress bar and ECFN judgments.",
        "how": "Unzip into the game folder, then pick \"ECFN etterna\" in Options > Appearance > Theme.",
    },
    {
        "id": "wired-theme", "kind": "theme", "name": "wired-theme", "src": "Themes/wired-theme",
        "extra": ["NoteSkins/kb7/wired"],
        "desc": "A cold, late-90s computer look in the spirit of Serial Experiments Lain: a console song "
                "select, its own song start and finish animations, three result screens to choose from in "
                "Theme Options, and its own noteskin (wired).",
        "how": "Needs game 0.2.9 and the Res Extensa theme that comes with it. Unzip into the game folder, "
               "then pick \"wired-theme\" in Options > Appearance > Theme.",
    },
    {
        "id": "bms_epic_skin", "kind": "noteskin", "name": "bms_epic_skin", "src": "NoteSkins/kb7/bms_epic_skin",
        "colors": ["mania-note1", "mania-note2", "mania-note1", "mania-noteS", "mania-note1", "mania-note2", "mania-note1"],
        "desc": "Thin bars with osu!mania column widths and its own screen filter (turn off the theme's "
                "filter in Player Options). LN tails end where the head starts.",
    },
    {
        "id": "lr2skin", "kind": "noteskin", "name": "lr2skin", "src": "NoteSkins/kb7/lr2skin",
        "colors": ["White", "Blue", "White", "Blue", "White", "Blue", "White"],
        "desc": "The Lunatic Rave 2 default play skin: white and blue notes, LR2 judge line, key beams, "
                "bombs and LN flame.",
    },
    {
        "id": "mongolskin", "kind": "noteskin", "name": "mongolskin", "src": "NoteSkins/kb7/mongolskin",
        "colors": ["White", "Blue", "White", "Gold", "White", "Blue", "White"],
        "desc": "Rounded white, blue and gold notes from the osu!mania Stellium skin, with an outlined "
                "key frame on the hit position.",
    },
    {
        "id": "paprotkaskin", "kind": "noteskin", "name": "paprotkaskin", "src": "NoteSkins/kb7/rskin-smieszne-ln",
        "rename": "paprotkaskin",
        "colors": ["White", "Blue", "White", "Pink", "White", "Blue", "White"],
        "desc": "Flat osu!mania notes (R Skin v3.0, paprotka edit) with a red hint line, and long notes "
                "like the Res Extensa skin: plain bars in the column colour, with a bursting hold bomb.",
    },
    {
        "id": "gero", "kind": "noteskin", "name": "gero", "src": "NoteSkins/kb7/gero",
        "colors": ["White", "Blue", "White", "Gold", "White", "Blue", "White"],
        "desc": "Flat white, cyan and gold notes from the osu!mania skin \"Saw9 gero\" by gero, with a red hint "
                "line, blue key lights and darker long note bars.",
    },
]


def dest_dir(a):
    src = Path(a["src"])
    return (src.parent / a["rename"]).as_posix() if a.get("rename") else src.as_posix()


def files(a):
    srcs = [a["src"], *a.get("extra", [])]
    out = []
    for src in srcs:
        tracked = subprocess.run(["git", "-C", str(ROOT), "ls-files", "-z", "--", src],
                                 capture_output=True, check=True).stdout.decode().split("\0")
        out += [f for f in tracked if f] or [p.relative_to(ROOT).as_posix() for p in (ROOT / src).rglob("*")]
    for rel in sorted(out):
        p = ROOT / rel
        if not p.is_file() or p.name in SKIP_NAMES or p.suffix.lower() in SKIP_EXT or ".przed" in p.name \
                or ".bak-" in p.name or (p.name == STAMP and p.parent == ROOT / a["src"]):
            continue
        yield p


def file_data(a, p):
    data = p.read_bytes()
    if a.get("rename") and p.name == "_about.txt":
        # first line is the skin's title
        lines = data.decode("utf-8").split("\n")
        lines[0] = f"{a['rename']} (kb7), formerly {lines[0].strip()}"
        data = "\n".join(lines).encode("utf-8")
    return data


def zip_name(a):
    return a["id"] + ".zip"


def last_change(a):
    # the day of the last commit that touched the addon (today while it has uncommitted changes)
    dirty = subprocess.run(["git", "-C", str(ROOT), "status", "--porcelain", "--", a["src"]],
                           capture_output=True, check=True).stdout.decode()
    dirty = [l for l in dirty.splitlines() if not l[3:].strip('"').endswith("/" + STAMP)]
    day = subprocess.run(["git", "-C", str(ROOT), "log", "-1", "--format=%cs", "--", a["src"]],
                         capture_output=True, check=True).stdout.decode().strip()
    return time.strftime("%Y-%m-%d") if dirty or not day else day


def stamp(a, version):
    return json.dumps({"id": a["id"], "version": version, "updated": last_change(a)}, indent=1) + "\n"


def entries_version(a):
    src, dest = ROOT / a["src"], dest_dir(a)
    # (an "extra" folder keeps its own path)
    entries = [(dest + "/" + p.relative_to(src).as_posix() if src in p.parents else p.relative_to(ROOT).as_posix(),
                p, file_data(a, p)) for p in files(a)]
    h = hashlib.sha256()
    for arc, _, data in entries:
        h.update(arc.encode() + b"\0" + hashlib.sha256(data).digest())
    return entries, h.hexdigest()[:12]


def cmd_stamp(addons):
    for a in addons:
        if not (ROOT / a["src"]).is_dir():
            print(f"{a['id']}: not in this copy, skipping")
            continue
        _, version = entries_version(a)
        (ROOT / a["src"] / STAMP).write_text(stamp(a, version), encoding="utf-8")
        print(f"{a['id']}: version {version}")


def cmd_zip(addons):
    OUT.mkdir(exist_ok=True)
    for a in addons:
        z, tmp = OUT / zip_name(a), OUT / (zip_name(a) + ".part")
        src, dest = ROOT / a["src"], dest_dir(a)
        entries, version = entries_version(a)
        st = stamp(a, version)
        (src / STAMP).write_text(st, encoding="utf-8")
        with zipfile.ZipFile(tmp, "w", allowZip64=True) as zf:
            for arc, p, data in entries:
                info = zipfile.ZipInfo(arc, ZIP_DATE)
                info.compress_type = zipfile.ZIP_STORED if p.suffix.lower() in STORED else zipfile.ZIP_DEFLATED
                info.external_attr = 0o644 << 16
                zf.writestr(info, data)
            info = zipfile.ZipInfo(dest + "/" + STAMP, ZIP_DATE)
            info.external_attr = 0o644 << 16
            zf.writestr(info, st)
        tmp.replace(z)
        print(f"zipped {z.name}: {len(entries)} files, {z.stat().st_size / 2**20:.1f} MB, version {version}")
        if a["kind"] == "noteskin":
            preview(a)


def note_image(src, color):
    from PIL import Image
    for name in (f"{color} Tap Note.png", f"{color} (res 40x16).png"):
        if (src / name).exists():
            return Image.open(src / name).convert("RGBA")
    for p in sorted(src.glob(f"{color} Tap Note (res *).png")):
        return Image.open(p).convert("RGBA")
    raise FileNotFoundError(f"{src}: no note image for {color}")


def preview(a):
    # 7 lanes with a staircase and a chord, the notes drawn from the skin's own images
    from PIL import Image, ImageDraw
    src = ROOT / a["src"]
    lane, W, H = 48, 48 * 7 + 16, 200
    img = Image.new("RGBA", (W, H), (12, 12, 12, 255))
    d = ImageDraw.Draw(img)
    for i in range(8):
        d.line([(8 + i * lane, 0), (8 + i * lane, H)], fill=(40, 40, 40, 255))
    d.line([(8, H - 22), (W - 8, H - 22)], fill=(200, 60, 60, 255), width=2)
    rows = [[0], [1], [2], [3], [4], [5], [6], [0, 3, 6], [1, 5]]
    for r, cols in enumerate(rows):
        y = H - 34 - r * 18
        for c in cols:
            n = note_image(src, a["colors"][c])
            h = max(6, round(n.height * (lane - 2) / n.width)) if n.width > 24 else 12
            n = n.resize((lane - 2, min(h, 16)), Image.NEAREST if n.width < 32 else Image.LANCZOS)
            img.alpha_composite(n, (9 + c * lane, y - n.height // 2))
    PREVIEWS.mkdir(exist_ok=True)
    img.convert("RGB").save(PREVIEWS / (a["id"] + ".png"), optimize=True)


def app_version():
    import re
    m = re.search(r'set\(APP_DISPLAY_VERSION "([^"]*)"\)', (ROOT / "CMakeLists.txt").read_text(encoding="utf-8"))
    return m.group(1)


def zip_stamp(z, a):
    with zipfile.ZipFile(z) as zf:
        try:
            return json.loads(zf.read(dest_dir(a) + "/" + STAMP))
        except KeyError:
            return None


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def cmd_manifest(addons):
    items = []
    old = {}
    if len(addons) < len(ADDONS):
        old = {i["id"]: i for i in json.loads((SITE / "addons.json").read_text(encoding="utf-8"))["addons"]}
    for a in ADDONS:
        if a not in addons:
            if a["id"] in old:
                items.append(old[a["id"]])
            continue
        z = OUT / zip_name(a)
        if not z.exists():
            print("no zip yet, skipping", a["id"])
            continue
        st = zip_stamp(z, a)
        if not st:
            sys.exit(f"{z.name} has no version in it: run zip first")
        item = {
            "id": a["id"], "kind": a["kind"], "name": a["name"], "file": z.name, "size": z.stat().st_size,
            "folder": dest_dir(a), "desc": a["desc"], "how": a.get("how", ""),
            "preview": f"addons/{a['id']}.png" if (PREVIEWS / (a["id"] + ".png")).exists() else "",
            "updated": st["updated"], "version": st["version"], "sha256": sha256(z),
        }
        if a.get("builtin"):
            item["builtin"] = True
            item["build"] = app_version()
        items.append(item)
    m = {"updated": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "addons": items}
    (SITE / "addons.json").write_text(json.dumps(m, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"addons.json: {len(items)} addons")


def md5(path):
    h = hashlib.md5()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def upload_wrangler(bucket, ids):
    # every addon is far below wrangler's 300 MB limit, so the account wrangler is logged in
    # with (the one that deploys the site) can upload them without R2 API keys
    site = ROOT / "leaderboard" / "site"
    npx = "npx.cmd" if os.name == "nt" else "npx"
    for a in json.loads((SITE / "addons.json").read_text(encoding="utf-8"))["addons"]:
        if a["id"] not in ids:
            continue
        z = OUT / a["file"]
        if z.stat().st_size >= 300 * 2**20:
            sys.exit(f"{a['file']} is over 300 MB: set the R2_* keys (top of tools/convertpacks/packs.py)")
        print("uploading", a["file"], f"({a['size'] / 2**20:.1f} MB)")
        subprocess.run([npx, "wrangler", "r2", "object", "put", f"{bucket}/addons/{a['file']}", "--remote",
                        "--file", str(z), "--content-type", "application/zip"], cwd=site, check=True)
    print("done: deploy the site so addons.json and the previews go live")


def cmd_upload(addons):
    ids = {a["id"] for a in addons}
    bucket = os.environ.get("R2_BUCKET", "bms7k-packs")
    if not all(os.environ.get(v, "").strip(". ") for v in ("R2_ACCOUNT_ID", "R2_ACCESS_KEY_ID", "R2_SECRET_ACCESS_KEY")):
        print("no R2_* keys set: uploading with wrangler (run `npx wrangler login` once if it asks)")
        return upload_wrangler(bucket, ids)
    try:
        import boto3
    except ImportError:
        sys.exit("upload needs boto3: pip install boto3")
    bucket = os.environ.get("R2_BUCKET", "bms7k-packs")
    s3 = boto3.client("s3", endpoint_url=f"https://{os.environ['R2_ACCOUNT_ID']}.r2.cloudflarestorage.com",
                      aws_access_key_id=os.environ["R2_ACCESS_KEY_ID"],
                      aws_secret_access_key=os.environ["R2_SECRET_ACCESS_KEY"], region_name="auto")
    for a in json.loads((SITE / "addons.json").read_text(encoding="utf-8"))["addons"]:
        if a["id"] not in ids:
            continue
        z, key = OUT / a["file"], "addons/" + a["file"]
        local = md5(z)
        try:
            remote = s3.head_object(Bucket=bucket, Key=key).get("Metadata", {}).get("md5")
        except s3.exceptions.ClientError:
            remote = None
        if remote == local:
            print("already uploaded", a["file"])
            continue
        print("uploading", a["file"], f"({a['size'] / 2**20:.1f} MB)")
        s3.upload_file(str(z), bucket, key, ExtraArgs={"ContentType": "application/zip", "Metadata": {"md5": local}})
    print("done: deploy the site so addons.json and the previews go live")


if __name__ == "__main__":
    cmds = {"zip": [cmd_zip], "manifest": [cmd_manifest], "upload": [cmd_upload], "stamp": [cmd_stamp],
            "all": [cmd_zip, cmd_manifest, cmd_upload]}
    if len(sys.argv) < 2 or sys.argv[1] not in cmds:
        sys.exit(__doc__)
    names = sys.argv[2:]
    unknown = set(names) - {a["id"] for a in ADDONS}
    if unknown:
        sys.exit("no such addon: " + ", ".join(sorted(unknown)))
    chosen = [a for a in ADDONS if not names or a["id"] in names]
    for c in cmds[sys.argv[1]]:
        c(chosen)
