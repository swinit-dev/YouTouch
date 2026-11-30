import json
import socket
import urllib.parse
import urllib.request

API_ENDPOINT = (
    "https://www.youtube.com/youtubei/v1/search"
    "?prettyPrint=false&key=AIzaSyAO_FJ2SlqU8Q4STEHLGCilw_Y9_11qcW8"
)
PAGE_ENDPOINT = "https://www.youtube.com/results?hl=en&gl=US&search_query=%s"
CLIENT_VERSION = "2.20250101.00.00"
USER_AGENT = (
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/120.0 Safari/537.36"
)

_getaddrinfo = socket.getaddrinfo


def _ipv4_first(*args, **kwargs):
    results = _getaddrinfo(*args, **kwargs)
    return sorted(results, key=lambda entry: entry[0] != socket.AF_INET)


socket.getaddrinfo = _ipv4_first


def _text(node):
    if not node:
        return ""
    if "simpleText" in node:
        return node["simpleText"]
    return "".join(run.get("text", "") for run in node.get("runs", []))


def _sections(data):
    try:
        return data["contents"]["twoColumnSearchResultsRenderer"][
            "primaryContents"
        ]["sectionListRenderer"]["contents"]
    except (KeyError, TypeError):
        return []


def _parse(data, limit):
    items = []
    for section in _sections(data):
        for entry in section.get("itemSectionRenderer", {}).get("contents", []):
            video = entry.get("videoRenderer")
            if not video or not video.get("videoId"):
                continue
            video_id = video["videoId"]
            items.append({
                "videoId": video_id,
                "title": _text(video.get("title")),
                "channel": _text(video.get("ownerText")),
                "duration": _text(video.get("lengthText")) or "LIVE",
                "thumbnail": "https://i.ytimg.com/vi/%s/mqdefault.jpg" % video_id,
            })
            if len(items) >= limit:
                return items
    return items


def _search_api(query, limit):
    payload = json.dumps({
        "context": {
            "client": {
                "clientName": "WEB",
                "clientVersion": CLIENT_VERSION,
                "hl": "en",
                "gl": "US",
            }
        },
        "query": query,
    }).encode("utf-8")
    request = urllib.request.Request(
        API_ENDPOINT,
        data=payload,
        headers={
            "Content-Type": "application/json",
            "User-Agent": USER_AGENT,
            "Origin": "https://www.youtube.com",
            "Accept-Language": "en-US,en;q=0.9",
            "X-YouTube-Client-Name": "1",
            "X-YouTube-Client-Version": CLIENT_VERSION,
        },
    )
    with urllib.request.urlopen(request, timeout=15) as response:
        data = json.load(response)
    return _parse(data, limit)


def _search_page(query, limit):
    request = urllib.request.Request(
        PAGE_ENDPOINT % urllib.parse.quote_plus(query),
        headers={
            "User-Agent": USER_AGENT,
            "Accept-Language": "en-US,en;q=0.9",
            "Cookie": "SOCS=CAI",
        },
    )
    with urllib.request.urlopen(request, timeout=20) as response:
        html = response.read().decode("utf-8", "replace")
    marker = "ytInitialData = "
    start = html.find(marker)
    if start < 0:
        raise ValueError("the results page has no data")
    data, _ = json.JSONDecoder().raw_decode(html, start + len(marker))
    return _parse(data, limit)


def search(query, limit=20):
    errors = []
    for method in (_search_api, _search_page):
        try:
            items = method(query, limit)
            if items:
                return items
            errors.append("%s returned no results" % method.__name__)
        except Exception as exc:
            errors.append("%s: %s" % (method.__name__, exc))
    raise RuntimeError("; ".join(errors))
