import json
import random
import re
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed
from concurrent.futures import TimeoutError as FuturesTimeout

PIPED_LIST_URL = "https://piped-instances.kavin.rocks/"
INVIDIOUS_LIST_URL = "https://api.invidious.io/instances.json?sort_by=health"
USER_AGENT = (
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/120.0 Safari/537.36"
)
MAX_HEIGHT = 720

_cache = {"candidates": None}


def _get_json(url, timeout):
    request = urllib.request.Request(
        url, headers={"User-Agent": USER_AGENT, "Accept": "application/json"}
    )
    with urllib.request.urlopen(request, timeout=timeout) as response:
        return json.load(response)


def _playable(url):
    request = urllib.request.Request(
        url, headers={"User-Agent": USER_AGENT, "Range": "bytes=0-1"}
    )
    try:
        with urllib.request.urlopen(request, timeout=8) as response:
            return response.status in (200, 206)
    except Exception:
        return False


def _piped_instances():
    data = _get_json(PIPED_LIST_URL, 8)
    bases = [entry["api_url"].rstrip("/") for entry in data if entry.get("api_url")]
    random.shuffle(bases)
    return bases[:8]


def _invidious_instances():
    data = _get_json(INVIDIOUS_LIST_URL, 8)
    bases = []
    for entry in data:
        info = entry[1]
        if info.get("type") == "https" and info.get("api") and info.get("uri"):
            bases.append(info["uri"].rstrip("/"))
    random.shuffle(bases)
    return bases[:4]


def _candidates():
    if _cache["candidates"]:
        return _cache["candidates"]
    found = []
    try:
        found += [("piped", base) for base in _piped_instances()]
    except Exception:
        pass
    try:
        found += [("invidious", base) for base in _invidious_instances()]
    except Exception:
        pass
    if found:
        _cache["candidates"] = found
    return found


def _pick(streams, height_of):
    limited = [s for s in streams if height_of(s) <= MAX_HEIGHT] or streams
    return max(limited, key=height_of) if limited else None


def _piped(base, video_id):
    data = _get_json("%s/streams/%s" % (base, video_id), 10)
    streams = [
        s for s in data.get("videoStreams", [])
        if s.get("url") and not s.get("videoOnly")
    ]
    mp4 = [s for s in streams if "mp4" in (s.get("mimeType") or s.get("format") or "").lower()]
    best = _pick(mp4 or streams, lambda s: s.get("height") or 0)
    url = best["url"] if best else data.get("hls")
    if not url:
        return None
    return {"url": url, "title": data.get("title") or "", "channel": data.get("uploader") or ""}


def _invidious(base, video_id):
    data = _get_json(
        "%s/api/v1/videos/%s?local=true&fields=title,author,formatStreams" % (base, video_id), 10
    )
    streams = [
        s for s in data.get("formatStreams", [])
        if s.get("url") and s.get("container") == "mp4"
    ]

    def height_of(stream):
        match = re.search(r"\d+", stream.get("resolution") or stream.get("qualityLabel") or "")
        return int(match.group()) if match else 0

    best = _pick(streams, height_of)
    if not best:
        return None
    return {"url": best["url"], "title": data.get("title") or "", "channel": data.get("author") or ""}


def _attempt(kind, base, video_id):
    result = _piped(base, video_id) if kind == "piped" else _invidious(base, video_id)
    if not result or not _playable(result["url"]):
        return None
    return result


def resolve(video_id, budget=12):
    candidates = _candidates()
    if not candidates:
        return {"error": "No public frontend instances could be reached"}
    pool = ThreadPoolExecutor(max_workers=8)
    futures = [pool.submit(_attempt, kind, base, video_id) for kind, base in candidates]
    try:
        for future in as_completed(futures, timeout=budget):
            try:
                result = future.result()
            except Exception:
                continue
            if result:
                return result
    except FuturesTimeout:
        pass
    finally:
        for future in futures:
            future.cancel()
        pool.shutdown(wait=False)
    return {"error": "No public frontend instance returned a playable stream (%d tried)" % len(candidates)}
