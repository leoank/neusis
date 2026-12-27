"""Each song looked up by its ISRC (Deezer, MusicBrainz) and by title and album (iTunes, India).

Usage: isrc.py deezer|musicbrainz|itunes songs.json answers.json   (songs.json is dump.py's output)
Prints counts only; the answers go to answers.json, in the songs' order. A source a process, as each has its own
limit of requests. MusicBrainz is slow to answer, so it is asked for every fourth song."""
import json, re, sys, time, unicodedata, urllib.parse, urllib.request

songs = json.load(open(sys.argv[2]))

def get(url, pause):
    for i in range(4):
        try:
            r = urllib.request.Request(url, headers={"User-Agent": "music-tag-test/0.1"})
            out = json.load(urllib.request.urlopen(r, timeout=20)); time.sleep(pause); return out
        except urllib.error.HTTPError as e:
            if e.code == 404: time.sleep(pause); return {}
            print("retry", e.code, url.split("/")[2], file=sys.stderr); time.sleep(8 * (i + 1))
        except Exception as e:
            print("retry", type(e).__name__, file=sys.stderr); time.sleep(3)
    return {"failed": True}

def norm(s):
    s = unicodedata.normalize("NFKD", s or "").lower()
    s = re.sub(r"[(\[].*?[)\]]", " ", s)
    return re.sub(r"[^\w]+", "", s)

def deezer():
    out = []
    for s in songs:
        j = get("https://api.deezer.com/track/isrc:" + s["tags"]["ISRC"], .12)
        if j.get("id"):
            a = get(f"https://api.deezer.com/album/{j['album']['id']}", .12)
            out.append(dict(title=j["title"], album=j["album"]["title"], dur=j["duration"], artists=[c["name"] for c in j.get("contributors", [])],
                genre=[g["name"] for g in a.get("genres", {}).get("data", [])], date=j.get("release_date"), track=j.get("track_position"),
                of=a.get("nb_tracks"), kind=a.get("record_type"), albumartist=a.get("artist", {}).get("name"), cover=bool(j["album"].get("cover_xl"))))
        else: out.append(j if j.get("failed") else None)
    return out

def musicbrainz():
    out = []
    for s in songs[::4]:
        j = get(f"https://musicbrainz.org/ws/2/isrc/{s['tags']['ISRC']}?fmt=json", 1.5)
        out.append(j if j.get("failed") else (j.get("recordings") or [None])[0])
    return out

def itunes():
    out = []
    for s in songs:
        t = s["tags"]; q = re.sub(r"[(\[].*?[)\]]", "", t["TITLE"]) + " " + re.sub(r"[(\[].*?[)\]]", "", t["ALBUM"])
        j = get("https://itunes.apple.com/search?" + urllib.parse.urlencode(dict(term=q, country="IN", entity="song", limit=25)), 2.0)
        if j.get("failed"): out.append(j); continue
        near = [r for r in j.get("results", []) if abs(r.get("trackTimeMillis", 0) / 1000 - s["dur"]) < 3 and norm(r["trackName"]) == norm(t["TITLE"])]
        same = [r for r in near if norm(r["collectionName"]) == norm(t["ALBUM"])]
        out.append(dict(results=len(j.get("results", [])), near=len(near), same=len(same), first=(same or near or [None])[0]))
    return out

source = sys.argv[1]
out = {"deezer": deezer, "musicbrainz": musicbrainz, "itunes": itunes}[source]()
json.dump(out, open(sys.argv[3], "w"), ensure_ascii=False, indent=1)
ok = [(s, a) for s, a in zip(songs, out) if a and not a.get("failed")]
print(f"{source}: asked for {len(out)} songs, {sum(bool(a and a.get('failed')) for a in out)} requests failed")
if source == "deezer":
    print(f"  {len(ok)} found by ISRC; length within 3 s {sum(abs(s['dur']-a['dur'])<3 for s,a in ok)}; same title {sum(norm(a['title'])==norm(s['tags']['TITLE']) for s,a in ok)}; same album {sum(norm(a['album'])==norm(s['tags']['ALBUM']) for s,a in ok)}; genre {sum(bool(a['genre']) for _,a in ok)}; cover {sum(a['cover'] for _,a in ok)}")
elif source == "musicbrainz":
    print(f"  {sum(bool(a.get('id')) for _,a in ok)} found by ISRC")
else:
    print(f"  same title and length {sum(a['near']>0 for _,a in ok)}; and same album {sum(a['same']>0 for _,a in ok)}")
