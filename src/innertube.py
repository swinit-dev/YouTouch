import json
import re
import socket
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ElementTree

import models

DEFAULT_KEY = "AIzaSyAO_FJ2SlqU8Q4STEHLGCilw_Y9_11qcW8"
DEFAULT_VERSION = "2.20250101.00.00"
USER_AGENT = (
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/120.0 Safari/537.36"
)
HOME_URL = "https://www.youtube.com/"
SEARCH_URL = "https://www.youtube.com/results?hl=en&gl=US&search_query=%s&sp=%s"
FEED_URL = "https://www.youtube.com/feeds/videos.xml?channel_id=%s"
FILTERS = {"video": "EgIQAQ==", "channel": "EgIQAg=="}
CHANNEL_VIDEOS_PARAMS = "EgZ2aWRlb3PyBgQKAjoA"
KEY_PATTERN = re.compile(r'"INNERTUBE_API_KEY":"([^"]+)"')
VERSION_PATTERN = re.compile(r'"INNERTUBE_CLIENT_VERSION":"([^"]+)"')
SUBSCRIBERS_PATTERN = re.compile(r"[\d.,]+\s?[KMB]?\s+subscribers?", re.IGNORECASE)
ATOM = "{http://www.w3.org/2005/Atom}"
YOUTUBE = "{http://www.youtube.com/xml/schemas/2015}"
MEDIA = "{http://search.yahoo.com/mrss/}"

_getaddrinfo = socket.getaddrinfo


def _ipv4_first(*args, **kwargs):
    results = _getaddrinfo(*args, **kwargs)
    return sorted(results, key=lambda entry: entry[0] != socket.AF_INET)


socket.getaddrinfo = _ipv4_first

_session = {"key": DEFAULT_KEY, "version": DEFAULT_VERSION, "learned": False}


def _request(url, data=None, headers=None, timeout=20):
    merged = {
        "User-Agent": USER_AGENT,
        "Accept-Language": "en-US,en;q=0.9",
        "Cookie": "SOCS=CAI",
    }
    if headers:
        merged.update(headers)
    request = urllib.request.Request(url, data=data, headers=merged)
    with urllib.request.urlopen(request, timeout=timeout) as response:
        return response.read()


def _learn_session(html):
    key = KEY_PATTERN.search(html)
    version = VERSION_PATTERN.search(html)
    if key and version:
        _session["key"] = key.group(1)
        _session["version"] = version.group(1)
        _session["learned"] = True


def _ensure_session():
    if _session["learned"]:
        return
    try:
        _learn_session(_request(HOME_URL).decode("utf-8", "replace"))
    except Exception:
        pass


def _api(endpoint, body):
    payload = {
        "context": {
            "client": {
                "clientName": "WEB",
                "clientVersion": _session["version"],
                "hl": "en",
                "gl": "US",
            }
        }
    }
    payload.update(body)
    url = "https://www.youtube.com/youtubei/v1/%s?prettyPrint=false&key=%s" % (
        endpoint, _session["key"]
    )
    raw = _request(
        url,
        json.dumps(payload).encode("utf-8"),
        {
            "Content-Type": "application/json",
            "Origin": HOME_URL.rstrip("/"),
            "X-YouTube-Client-Name": "1",
            "X-YouTube-Client-Version": _session["version"],
        },
    )
    return json.loads(raw.decode("utf-8"))


def _initial_data(html):
    marker = "ytInitialData = "
    start = html.find(marker)
    if start < 0:
        raise ValueError("the page has no data")
    data, _ = json.JSONDecoder().raw_decode(html, start + len(marker))
    return data


def _text(node):
    if not node:
        return ""
    if "simpleText" in node:
        return node["simpleText"]
    return "".join(run.get("text", "") for run in node.get("runs", []))


def _absolute(url):
    return "https:" + url if url.startswith("//") else url


def _collect(node, found=None):
    if found is None:
        found = {"videos": [], "channels": [], "token": ""}
    if isinstance(node, dict):
        for key, value in node.items():
            if key in ("videoRenderer", "gridVideoRenderer") and isinstance(value, dict) and value.get("videoId"):
                found["videos"].append(value)
            elif key == "channelRenderer" and isinstance(value, dict) and value.get("channelId"):
                found["channels"].append(value)
            elif key == "continuationCommand" and isinstance(value, dict) and value.get("token"):
                found["token"] = value["token"]
            else:
                _collect(value, found)
    elif isinstance(node, list):
        for child in node:
            _collect(child, found)
    return found


def _find(node, wanted):
    if isinstance(node, dict):
        if wanted in node and isinstance(node[wanted], dict):
            return node[wanted]
        children = node.values()
    elif isinstance(node, list):
        children = node
    else:
        return None
    for child in children:
        result = _find(child, wanted)
        if result is not None:
            return result
    return None


def _find_text(node, pattern):
    if isinstance(node, str):
        match = pattern.search(node)
        return match.group(0) if match else ""
    if isinstance(node, dict):
        children = node.values()
    elif isinstance(node, list):
        children = node
    else:
        return ""
    for child in children:
        found = _find_text(child, pattern)
        if found:
            return found
    return ""


def _video_item(renderer, fallback=None):
    fallback = fallback or {}
    owner = (
        renderer.get("ownerText")
        or renderer.get("longBylineText")
        or renderer.get("shortBylineText")
        or {}
    )
    runs = owner.get("runs") or [{}]
    endpoint = runs[0].get("navigationEndpoint", {}).get("browseEndpoint", {})
    thumbs = (
        renderer.get("channelThumbnailSupportedRenderers", {})
        .get("channelThumbnailWithLinkRenderer", {})
        .get("thumbnail", {})
        .get("thumbnails")
        or []
    )
    views = _text(renderer.get("viewCountText")) or _text(renderer.get("shortViewCountText"))
    published = _text(renderer.get("publishedTimeText"))
    return models.video_item(
        renderer["videoId"],
        title=_text(renderer.get("title")),
        channel=_text(owner) or fallback.get("name", ""),
        channel_id=endpoint.get("browseId") or fallback.get("channelId", ""),
        avatar=_absolute(thumbs[-1]["url"]) if thumbs else fallback.get("avatar", ""),
        duration=_text(renderer.get("lengthText")) or "LIVE",
        meta=" • ".join(part for part in (views, published) if part),
    )


def _channel_item(renderer):
    thumbs = (renderer.get("thumbnail") or {}).get("thumbnails") or []
    parts = [_text(renderer.get("subscriberCountText")), _text(renderer.get("videoCountText"))]
    return models.channel_item(
        renderer["channelId"],
        name=_text(renderer.get("title")),
        avatar=_absolute(thumbs[-1]["url"]) if thumbs else "",
        meta=" • ".join(part for part in parts if part),
    )


def _unique(items, key):
    seen = set()
    unique = []
    for item in items:
        if item[key] in seen:
            continue
        seen.add(item[key])
        unique.append(item)
    return unique


def _result(data, kind):
    found = _collect(data)
    if kind == "channel":
        items = _unique([_channel_item(r) for r in found["channels"]], "channelId")
    else:
        items = _unique([_video_item(r) for r in found["videos"]], "videoId")
    return {"items": items, "next": found["token"]}


def search_page(query, kind="video"):
    errors = []
    try:
        url = SEARCH_URL % (
            urllib.parse.quote_plus(query),
            urllib.parse.quote(FILTERS[kind], safe=""),
        )
        html = _request(url).decode("utf-8", "replace")
        _learn_session(html)
        result = _result(_initial_data(html), kind)
        if result["items"]:
            return result
        errors.append("the results page returned no items")
    except Exception as exc:
        errors.append("results page: %s" % exc)
    try:
        _ensure_session()
        result = _result(_api("search", {"query": query, "params": FILTERS[kind]}), kind)
        if result["items"]:
            return result
        errors.append("the API returned no items")
    except Exception as exc:
        errors.append("API: %s" % exc)
    raise RuntimeError("; ".join(errors))


def search_more(token, kind="video"):
    _ensure_session()
    return _result(_api("search", {"continuation": token}), kind)


def rss_videos(channel_id, info=None):
    info = info or {}
    root = ElementTree.fromstring(_request(FEED_URL % channel_id, timeout=15))
    author = root.findtext(ATOM + "author/" + ATOM + "name") or info.get("name", "")
    items = []
    for entry in root.findall(ATOM + "entry"):
        video_id = entry.findtext(YOUTUBE + "videoId")
        if not video_id:
            continue
        published = (entry.findtext(ATOM + "published") or "")[:10]
        views = ""
        statistics = entry.find(MEDIA + "group/" + MEDIA + "community/" + MEDIA + "statistics")
        if statistics is not None:
            views = "%s views" % statistics.get("views", "0")
        items.append(models.video_item(
            video_id,
            title=entry.findtext(ATOM + "title") or "",
            channel=author,
            channel_id=channel_id,
            avatar=info.get("avatar", ""),
            meta=" • ".join(part for part in (views, published) if part),
            published=published,
        ))
    return items


def _channel_info(data, channel_id):
    metadata = _find(data, "channelMetadataRenderer") or {}
    avatars = (metadata.get("avatar") or {}).get("thumbnails") or []
    return {
        "channelId": channel_id,
        "name": metadata.get("title") or "",
        "avatar": _absolute(avatars[-1]["url"]) if avatars else "",
        "subscribers": _find_text(data, SUBSCRIBERS_PATTERN),
    }


def channel(channel_id):
    info = {"channelId": channel_id, "name": "", "avatar": "", "subscribers": ""}
    items = []
    token = ""
    try:
        _ensure_session()
        data = _api("browse", {"browseId": channel_id, "params": CHANNEL_VIDEOS_PARAMS})
        info = _channel_info(data, channel_id)
        found = _collect(data)
        items = [_video_item(r, info) for r in found["videos"]]
        token = found["token"]
    except Exception:
        items = []
    if not items:
        items = rss_videos(channel_id, info)
        token = ""
    if not info["name"] and items:
        info["name"] = items[0]["channel"]
    return {"info": info, "items": _unique(items, "videoId"), "next": token}


def channel_more(channel_id, token, info):
    _ensure_session()
    data = _api("browse", {"continuation": token})
    found = _collect(data)
    items = [_video_item(r, info) for r in found["videos"]]
    return {"items": _unique(items, "videoId"), "next": found["token"]}
