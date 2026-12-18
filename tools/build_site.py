"""Build a static publication from the classroom game's canonical source.

Run from any directory with Python 3: python tools/build_site.py
Only the explicit publication files below are copied; no recursive repo copy.
"""
from pathlib import Path
import hashlib
import json
import re
import shutil

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "dist"
GAME = "부루마블 세계여행.html"
PUBLIC_FILES = [GAME, "guide.html", "favicon.svg", "share-preview.png",
                "부루마블 사진 목록.html", "사진 출처.md", "사진 정보.json"]
# CODE-<page>, optionally with a b/c/d suffix for extra photos on the same page.
SLOT_RE = re.compile(r"^([A-Z]{3})-([1-7])([b-d]?)$")


def json_constant(source, name):
    match = re.search(r"const " + re.escape(name) + r" = (\{.*?\});", source, re.S)
    if not match:
        raise ValueError("Missing game data: " + name)
    return json.loads(match[1])


def main():
    source = (ROOT / GAME).read_text(encoding="utf-8-sig")
    photos = json_constant(source, "PHOTO")
    metadata = json_constant(source, "PHOTO_META")
    recorded = json.loads((ROOT / "사진 정보.json").read_text(encoding="utf-8-sig"))["photos"]
    # Every destination keeps its 7 base slots (CODE-1 .. CODE-7). A page may carry
    # extra photos named CODE-<page><b|c|d>, shown behind the in-page arrows, so that a
    # page whose text says two or three things can show each of them.
    codes = {SLOT_RE.match(slot).group(1) for slot in photos if SLOT_RE.match(slot)}
    base_slots = {f"{code}-{page}" for code in codes for page in range(1, 8)}
    unknown = {slot for slot in photos if not SLOT_RE.match(slot)}
    if len(codes) != 28 or unknown or not base_slots <= set(photos):
        raise ValueError("Every destination needs its 7 base photos, and extras must be named CODE-<page><b|c|d>")
    if set(photos) != set(metadata) or metadata != recorded:
        raise ValueError("Game and photo attribution records must agree for all photos")
    topics = json_constant(source, "TOPICS")
    if topics != json.loads((ROOT / "사진 정보.json").read_text(encoding="utf-8-sig"))["topics"]:
        raise ValueError("The teaching notes and photo records differ")
    if set(topics) != {slot for slot in photos if slot[4] in "2347"}:
        raise ValueError("Every weather, food, clothing and housing photo needs a matching example")
    for code in codes:
        for topic in "2347":
            key = f"{code}-{topic}"
            slots = [key + suffix for suffix in ("", "b", "c", "d") if key + suffix in topics]
            names = {topics[k]["name"] for k in slots}
            if not 2 <= len(slots) <= 3 or len(names) != len(slots) or slots[1] != key + "b":
                raise ValueError("Check examples for " + key)
            if any(not topics[k].get("t") and not k.endswith("-7") for k in slots):
                raise ValueError("Missing description in " + key)
    extra = json_constant(source, "EXTRA_PEOPLE")
    expected = {slot for slot in photos if re.fullmatch(r"[A-Z]{3}-6[bc]", slot)}
    if set(extra) != expected or any(f"{code}-6b" not in extra or f"{code}-6d" in photos for code in codes):
        raise ValueError("Every destination needs 2 or 3 matched person profiles")
    if any(not all(item.get(k) for k in ("name", "t", "url")) for item in extra.values()):
        raise ValueError("Incomplete person profile")
    atlas = json_constant(source, "ATLAS")
    shapes = json_constant(source, "OUTLINES")
    if len(atlas["rows"]) != 26 or set(atlas["rows"]) != set(shapes):
        raise ValueError("Check the countries in the statistical comparison")
    for row in atlas["rows"].values():
        for metric in ("area", "pop", "density", "gdp", "gni"):
            value, rank = row[metric]
            if value <= 0 or not 1 <= rank <= atlas["total"][metric]:
                raise ValueError("Invalid country value or rank")
    for slot, filename in photos.items():
        path = ROOT / filename
        if path.resolve().parent != ROOT or path.suffix.lower() != ".jpg":
            raise ValueError("Invalid photo path: " + slot)
        info = metadata[slot]
        if info["filename"] != filename or any(not info.get(k) for k in ("caption", "author", "source", "license", "licenseUrl")):
            raise ValueError("Incomplete attribution: " + slot)
        if hashlib.sha256(path.read_bytes()).hexdigest() != info["sha256"]:
            raise ValueError("Photo changed without its metadata: " + slot)
    files = PUBLIC_FILES + list(photos.values())
    for filename in files:
        if not (ROOT / filename).is_file():
            raise ValueError("Publication file missing: " + filename)

    # Delete only a known generated directory, after checking the absolute target.
    if OUT.resolve() != ROOT / "dist" or OUT.is_symlink():
        raise ValueError("Refusing an unexpected output directory")
    marker = OUT / ".kids-world-tour-build"
    if OUT.exists():
        if not marker.is_file() or marker.read_text(encoding="utf-8") != "generated-publication\n":
            raise ValueError("Existing dist is not a generated publication")
        shutil.rmtree(OUT)
    OUT.mkdir()
    marker.write_text("generated-publication\n", encoding="utf-8")
    for filename in files:
        shutil.copyfile(ROOT / filename, OUT / filename)
    # The existing Korean filename remains usable; the public root opens the game directly.
    shutil.copyfile(ROOT / GAME, OUT / "index.html")
    shutil.copyfile(ROOT / "부루마블 사진 목록.html", OUT / "photos.html")
    (OUT / ".nojekyll").write_text("", encoding="utf-8")
    (OUT / "404.html").write_text('''<!doctype html><html lang="ko"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>페이지를 찾지 못했어요</title>
<style>body{font:18px/1.7 system-ui,sans-serif;max-width:650px;margin:10vh auto;padding:24px;color:#102d40}a{color:#16756f}</style>
<h1>페이지를 찾지 못했어요.</h1><p>주소를 확인하거나 게임 시작 화면으로 이동해 주세요.</p>
<a href="/kids-world-tour/">부루마블 세계여행 열기</a></html>''', encoding="utf-8")
    manifest = {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(OUT.iterdir()) if p.is_file()}
    (OUT / "release.json").write_text(json.dumps({"photoCount": len(photos), "files": manifest}, ensure_ascii=False, indent=2), encoding="utf-8")
    size = sum(p.stat().st_size for p in OUT.iterdir())
    print(f"Built {len(manifest) + 1} public files; {len(photos)} verified photos; {size / 1024 / 1024:.1f} MiB")


if __name__ == "__main__":
    main()
