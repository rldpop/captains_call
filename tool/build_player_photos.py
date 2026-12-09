#!/usr/bin/env python3
"""Builds the bundled player head-shots: assets/players/*.webp and assets/players/photos.json.

Chain, for every player name in assets/player_stats*.json:
  Cricsheet register (people.csv: name -> ESPNcricinfo id)
  -> Wikidata (P2697 ESPNcricinfo player ID -> P18 image)
  -> Wikimedia Commons (author, licence, thumbnail)
  -> square crop, SIZE px WebP.

Only freely licensed Commons photos are used; each keeps its author and licence in photos.json,
and the app credits them in the player info. Players with no photo keep their initials avatar.

Downloads are untrusted data: give --work a new, empty folder outside the project, and run with
python -I, e.g.
  python -I tool/build_player_photos.py --work C:/tmp/photo_dl

Re-running reuses what is already in --work (no new downloads). Fix a bad crop with CROP_TOP below
(0 = keep the top of the photo, 0.5 = centre), or leave a player out with SKIP, then run again.
"""
import argparse
import csv
import html
import io
import json
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

from PIL import Image, ImageDraw

UA = 'PlayerThumbBuilder/1.0 (one-off head-shot build; python-urllib)'
ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / 'assets'
OUT = ASSETS / 'players'
THUMB_WIDTH = 330  # a standard Wikimedia thumbnail width
SIZE = 160  # bundled size: covers a 56 dp avatar at ~2.9x
TOP_BIAS = 0.12  # portrait photos: how far down the square starts, as a share of the spare height

# Per-player fixes after reviewing the contact sheet.
CROP_TOP = {}  # name -> 0..1, overrides TOP_BIAS for that photo
SKIP = set()  # names whose Commons photo is unusable (not a portrait of the player, etc.)


def fetch(url, data=None, headers=None, tries=5):
    for k in range(tries):
        try:
            req = urllib.request.Request(url, data=data, headers={'User-Agent': UA, **(headers or {})})
            with urllib.request.urlopen(req, timeout=60) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            if e.code in (429, 500, 502, 503, 504) and k < tries - 1:
                time.sleep(3 * 2 ** k)
                continue
            raise
        except urllib.error.URLError:
            if k < tries - 1:
                time.sleep(2 * 2 ** k)
                continue
            raise
    raise RuntimeError('unreachable')


def cached(path, url, **kw):
    if not path.exists():
        path.write_bytes(fetch(url, **kw))
    return path.read_bytes()


def slug(name):
    return re.sub(r'[^a-z0-9]+', '-', name.lower()).strip('-') or 'player'


def plain(text, limit=90):
    text = html.unescape(re.sub(r'<[^>]+>', ' ', text or ''))
    text = re.sub(r'\s+', ' ', text).strip()
    return text if len(text) <= limit else text[: limit - 1].rstrip() + '…'


def load_players():
    players = {}  # name -> set of countries
    for f in sorted(ASSETS.glob('player_stats*.json')):
        for p in json.loads(f.read_text(encoding='utf-8'))['players']:
            players.setdefault(p['name'], set()).add(p.get('country') or '')
    return players


def load_register(work):
    raw = cached(work / 'people.csv', 'https://cricsheet.org/register/people.csv')
    rows = csv.DictReader(io.StringIO(raw.decode('utf-8-sig')))
    by_name = {}
    for row in rows:
        ids = [v for k, v in row.items() if k and k.startswith('key_cricinfo') and v]
        if not ids:
            continue
        for key in {row.get('name') or '', row.get('unique_name') or ''}:
            if key:
                by_name.setdefault(key, set()).update(ids)
    return by_name


def query_wikidata(work, ids):
    found = {}  # cricinfo id -> {'item', 'image', 'countries'}
    ids = sorted(ids)
    for b in range(0, len(ids), 150):
        part = ids[b: b + 150]
        cache = work / f'wikidata_{b // 150:03d}.json'
        q = """SELECT ?cid ?item ?image ?countryLabel WHERE {
  VALUES ?cid { %s }
  ?item wdt:P2697 ?cid .
  OPTIONAL { ?item wdt:P18 ?image . }
  OPTIONAL { ?item wdt:P1532 ?country . }
  SERVICE wikibase:label { bd:serviceParam wikibase:language "en". }
}""" % ' '.join(json.dumps(i) for i in part)
        raw = cached(cache, 'https://query.wikidata.org/sparql',
                     data=urllib.parse.urlencode({'query': q}).encode(),
                     headers={'Accept': 'application/sparql-results+json',
                              'Content-Type': 'application/x-www-form-urlencoded'})
        for r in json.loads(raw)['results']['bindings']:
            cid = r['cid']['value']
            e = found.setdefault(cid, {'item': r['item']['value'], 'image': '', 'countries': set()})
            if 'image' in r and not e['image']:
                e['image'] = urllib.parse.unquote(r['image']['value'].rsplit('/', 1)[-1])
            if 'countryLabel' in r:
                e['countries'].add(r['countryLabel']['value'])
        time.sleep(1)
    return found


def commons_info(work, files):
    info = {}  # file name (spaces) -> imageinfo
    files = sorted(files)
    for b in range(0, len(files), 50):
        part = files[b: b + 50]
        cache = work / f'commons_{b // 50:03d}.json'
        url = 'https://commons.wikimedia.org/w/api.php?' + urllib.parse.urlencode({
            'action': 'query', 'format': 'json', 'prop': 'imageinfo',
            'iiprop': 'url|extmetadata|mime', 'iiurlwidth': THUMB_WIDTH,
            'titles': '|'.join('File:' + f for f in part),
        })
        data = json.loads(cached(cache, url))
        for page in (data.get('query') or {}).get('pages', {}).values():
            ii = (page.get('imageinfo') or [None])[0]
            if ii:
                info[page['title'][5:]] = ii
        time.sleep(0.5)
    return info


def square(img, top_bias):
    w, h = img.size
    if h >= w:
        y = round((h - w) * top_bias)
        return img.crop((0, y, w, y + w))
    x = (w - h) // 2
    return img.crop((x, 0, x + h, h))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--work', required=True, type=Path, help='new, empty folder for the downloads (outside the project)')
    args = ap.parse_args()
    work = args.work.resolve()
    if ROOT in work.parents or work == ROOT:
        sys.exit('--work must be outside the project')
    (work / 'thumbs').mkdir(parents=True, exist_ok=True)

    players = load_players()
    register = load_register(work)
    cand = {n: sorted(register.get(n, ())) for n in players}
    wd = query_wikidata(work, {i for ids in cand.values() for i in ids})

    chosen, report = {}, []
    for name in sorted(players):
        if name in SKIP:
            report.append((name, 'skipped by hand'))
            continue
        options = [wd[i] for i in cand[name] if i in wd and wd[i]['image']]
        if len(options) > 1:  # same name, several people: keep the one from this player's country
            options = [o for o in options if o['countries'] & players[name]] or options
        files = {o['image'] for o in options}
        if not cand[name]:
            report.append((name, 'not in the Cricsheet register'))
        elif not any(i in wd for i in cand[name]):
            report.append((name, 'no Wikidata item'))
        elif not files:
            report.append((name, 'no photo on Wikidata'))
        elif len(files) > 1:
            report.append((name, 'ambiguous: ' + ' / '.join(sorted(files))))
        else:
            chosen[name] = files.pop()

    info = commons_info(work, set(chosen.values()))
    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.glob('*.webp'):
        old.unlink()
    manifest, used = {}, set()
    for name, file in sorted(chosen.items()):
        ii = info.get(file)
        if not ii or not ii.get('thumburl'):
            report.append((name, 'Commons file missing: ' + file))
            continue
        meta = ii.get('extmetadata') or {}
        s = slug(name)
        while s in used:
            s += '-x'
        used.add(s)
        src = work / 'thumbs' / (s + '.img')
        try:
            cached(src, ii['thumburl'])
            img = Image.open(src)
            img.load()
        except Exception as e:  # noqa: BLE001 - report and keep going
            report.append((name, f'download/decode failed: {e}'))
            continue
        if img.mode in ('RGBA', 'LA', 'P'):
            img = img.convert('RGBA')
            bg = Image.new('RGBA', img.size, (43, 61, 87, 255))
            img = Image.alpha_composite(bg, img)
        img = square(img.convert('RGB'), CROP_TOP.get(name, TOP_BIAS)).resize((SIZE, SIZE), Image.LANCZOS)
        img.save(OUT / (s + '.webp'), 'WEBP', quality=80, method=6)
        manifest[name] = {
            'file': s + '.webp',
            'author': plain((meta.get('Artist') or {}).get('value')) or 'Unknown author',
            'license': plain((meta.get('LicenseShortName') or {}).get('value'), 40) or 'See source',
            'source': ii.get('descriptionurl') or '',
        }
        time.sleep(0.1)

    (OUT / 'photos.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=1, sort_keys=True), encoding='utf-8')
    with (work / 'report.csv').open('w', encoding='utf-8', newline='') as fh:
        csv.writer(fh).writerows([('name', 'why no photo'), *sorted(report)])

    # Contact sheet for reviewing the crops.
    names = sorted(manifest)
    cols, cell = 10, 120
    sheet = Image.new('RGB', (cols * cell, max(1, (len(names) + cols - 1) // cols) * (cell + 16)), (11, 18, 32))
    draw = ImageDraw.Draw(sheet)
    for k, n in enumerate(names):
        x, y = (k % cols) * cell, (k // cols) * (cell + 16)
        sheet.paste(Image.open(OUT / manifest[n]['file']).resize((cell - 8, cell - 8)), (x + 4, y + 4))
        draw.text((x + 4, y + cell - 2), n[:18], fill=(237, 244, 255))
    sheet.save(work / 'contact_sheet.png')

    total = sum((OUT / m['file']).stat().st_size for m in manifest.values())
    print(f'players {len(players)}, in register {sum(1 for v in cand.values() if v)}, '
          f'with photo {len(manifest)} ({len(manifest) * 100 // max(1, len(players))}%), '
          f'bundle {total / 1024:.0f} KB (avg {total / max(1, len(manifest)) / 1024:.1f} KB)')
    print('report:', work / 'report.csv')
    print('contact sheet:', work / 'contact_sheet.png')


if __name__ == '__main__':
    main()
