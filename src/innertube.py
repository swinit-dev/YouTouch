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
DURATION_PATTERN = re.compile(r"^\d{1,2}(:\d{2}){1,2}$")
CHANNEL_PAGE_PATTERN = re.compile(r"channel/(UC[0-9A-Za-z_-]{22})")
OEMBED_URL = "https://www.youtube.com/oembed?format=json&url=%s"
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


def _first_token(node):
    if isinstance(node, dict):
        command = node.get("continuationCommand")
        if isinstance(command, dict) and command.get("token"):
            return command["token"]
        children = node.values()
    elif isinstance(node, list):
        children = node
    else:
        return ""
    for child in children:
        token = _first_token(child)
        if token:
            return token
    return ""


def _collect(node, found=None):
    if found is None:
        found = {"videos": [], "channels": [], "shorts": [], "token": "", "fallback": ""}
    if isinstance(node, dict):
        for key, value in node.items():
            if key in ("videoRenderer", "gridVideoRenderer") and isinstance(value, dict) and value.get("videoId"):
                found["videos"].append(value)
            elif (
                key == "lockupViewModel"
                and isinstance(value, dict)
                and value.get("contentType") == "LOCKUP_CONTENT_TYPE_VIDEO"
                and value.get("contentId")
            ):
                found["videos"].append(value)
            elif key in ("shortsLockupViewModel", "reelItemRenderer") and isinstance(value, dict):
                found["shorts"].append((key, value))
            elif key == "channelRenderer" and isinstance(value, dict) and value.get("channelId"):
                found["channels"].append(value)
            elif key == "continuationItemRenderer" and isinstance(value, dict):
                token = _first_token(value)
                if token:
                    found["token"] = token
            elif key == "continuationCommand" and isinstance(value, dict) and value.get("token"):
                found["fallback"] = value["token"]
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


def _view_text(node):
    return node.get("content", "") if isinstance(node, dict) else ""


META_PATTERN = re.compile(
    r"\b(views?|watching|subscribers?|ago)\b|^(streamed|premiered|live|new)\b|^no views",
    re.IGNORECASE,
)


def _lockup_item(lockup, fallback):
    metadata = (lockup.get("metadata") or {}).get("lockupMetadataViewModel") or {}
    rows = ((metadata.get("metadata") or {}).get("contentMetadataViewModel") or {}).get("metadataRows") or []
    channel = ""
    details = []
    for row in rows:
        for part in row.get("metadataParts") or []:
            text = _view_text(part.get("text"))
            if not text:
                continue
            if META_PATTERN.search(text):
                details.append(text)
            elif not channel and not fallback.get("name"):
                channel = text
    decorated = (metadata.get("image") or {}).get("decoratedAvatarViewModel") or {}
    sources = (
        ((decorated.get("avatar") or {}).get("avatarViewModel") or {}).get("image") or {}
    ).get("sources") or []
    browse = _find(decorated, "browseEndpoint") or {}
    return models.video_item(
        lockup["contentId"],
        title=_view_text(metadata.get("title")),
        channel=channel or fallback.get("name", ""),
        channel_id=browse.get("browseId") or fallback.get("channelId", ""),
        avatar=_absolute(sources[-1]["url"]) if sources and sources[-1].get("url") else fallback.get("avatar", ""),
        duration=_find_text(lockup.get("contentImage"), DURATION_PATTERN) or "LIVE",
        meta=" • ".join(details),
    )


def _video_item(renderer, fallback=None):
    fallback = fallback or {}
    if "contentId" in renderer and "videoId" not in renderer:
        return _lockup_item(renderer, fallback)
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
    return {"items": items, "next": found["token"] or found["fallback"]}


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
        token = found["token"] or found["fallback"]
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
    return {"items": _unique(items, "videoId"), "next": found["token"] or found["fallback"]}


def _oembed(video_id):
    watch = "https://www.youtube.com/watch?v=" + video_id
    raw = _request(OEMBED_URL % urllib.parse.quote(watch, safe=""), timeout=10)
    return json.loads(raw.decode("utf-8"))


def video_details(video_id):
    title = ""
    channel = ""
    channel_id = ""
    avatar = ""
    try:
        _ensure_session()
        data = _api("next", {"videoId": video_id})
        primary = _find(data, "videoPrimaryInfoRenderer") or {}
        owner = _find(data, "videoOwnerRenderer") or {}
        title = _text(primary.get("title"))
        channel = _text(owner.get("title"))
        channel_id = (owner.get("navigationEndpoint") or {}).get("browseEndpoint", {}).get("browseId", "")
        avatars = (owner.get("thumbnail") or {}).get("thumbnails") or []
        avatar = _absolute(avatars[-1]["url"]) if avatars else ""
    except Exception:
        pass
    if not title:
        try:
            data = _oembed(video_id)
            title = data.get("title", "")
            channel = channel or data.get("author_name", "")
        except Exception:
            pass
    if not title:
        raise ValueError("The video details are not available")
    return models.video_item(
        video_id, title=title, channel=channel, channel_id=channel_id, avatar=avatar
    )


def resolve_channel(url):
    try:
        _ensure_session()
        data = _api("navigation/resolve_url", {"url": url})
        browse = (data.get("endpoint") or {}).get("browseEndpoint") or _find(data, "browseEndpoint") or {}
        channel_id = browse.get("browseId", "")
        if channel_id.startswith("UC"):
            return channel_id
    except Exception:
        pass
    html = _request(url).decode("utf-8", "replace")
    match = CHANNEL_PAGE_PATTERN.search(html)
    if not match:
        raise ValueError("the channel was not found")
    return match.group(1)


SHORT_MAX_SECONDS = 181
PLAYER_CLIENTS = (
    {
        "name": "ANDROID_VR",
        "id": "28",
        "version": "1.60.19",
        "agent": "com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
        "extra": {
            "deviceMake": "Oculus",
            "deviceModel": "Quest 3",
            "osName": "Android",
            "osVersion": "12L",
            "androidSdkVersion": 32,
        },
    },
    {
        "name": "IOS",
        "id": "5",
        "version": "20.10.4",
        "agent": "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)",
        "extra": {
            "deviceMake": "Apple",
            "deviceModel": "iPhone16,2",
            "osName": "iPhone",
            "osVersion": "18.3.2.22D82",
        },
    },
)


def _seconds(text):
    if not text or not DURATION_PATTERN.match(text):
        return 0
    total = 0
    for part in text.split(":"):
        total = total * 60 + int(part)
    return total


def _short_item(kind, node):
    if kind == "reelItemRenderer":
        video_id = node.get("videoId", "")
        thumbs = (node.get("thumbnail") or {}).get("thumbnails") or []
        return models.video_item(
            video_id,
            title=_text(node.get("headline")),
            meta=_text(node.get("viewCountText")),
            thumbnail=_absolute(thumbs[-1]["url"]) if thumbs and thumbs[-1].get("url") else "",
        ) if video_id else None
    reel = _find(node.get("onTap") or {}, "reelWatchEndpoint") or {}
    video_id = reel.get("videoId", "")
    if not video_id:
        entity = node.get("entityId", "")
        video_id = entity.rsplit("-", 1)[-1] if entity.startswith("shorts-shelf-item-") else ""
    if not video_id:
        return None
    overlay = node.get("overlayMetadata") or {}
    sources = (node.get("thumbnail") or {}).get("sources") or []
    return models.video_item(
        video_id,
        title=_view_text(overlay.get("primaryText")),
        meta=_view_text(overlay.get("secondaryText")),
        thumbnail=_absolute(sources[-1]["url"]) if sources and sources[-1].get("url") else "",
    )


def _short_result(data):
    found = _collect(data)
    items = []
    for kind, node in found["shorts"]:
        item = _short_item(kind, node)
        if item:
            items.append(item)
    for renderer in found["videos"]:
        item = _video_item(renderer)
        if 0 < _seconds(item["duration"]) <= SHORT_MAX_SECONDS:
            items.append(item)
    return {"items": _unique(items, "videoId"), "next": found["token"] or found["fallback"]}


def shorts_page(query):
    _ensure_session()
    return _short_result(_api("search", {"query": query}))


def shorts_more(token):
    return _short_result(_api("search", {"continuation": token}))


def _player_request(video_id, client):
    context = {
        "clientName": client["name"],
        "clientVersion": client["version"],
        "hl": "en",
        "gl": "US",
    }
    context.update(client["extra"])
    payload = {
        "videoId": video_id,
        "context": {"client": context},
        "contentCheckOk": True,
        "racyCheckOk": True,
        "playbackContext": {"contentPlaybackContext": {"html5Preference": "HTML5_PREF_WANTS"}},
    }
    raw = _request(
        "https://www.youtube.com/youtubei/v1/player?prettyPrint=false&key=" + DEFAULT_KEY,
        json.dumps(payload).encode("utf-8"),
        {
            "Content-Type": "application/json",
            "User-Agent": client["agent"],
            "X-YouTube-Client-Name": client["id"],
            "X-YouTube-Client-Version": client["version"],
        },
        timeout=6,
    )
    return json.loads(raw.decode("utf-8"))


def _direct(url):
    return bool(url) and not re.search(r"[?&]n=", url)


def _streams_from(data):
    status = data.get("playabilityStatus") or {}
    if status.get("status") != "OK":
        raise ValueError("%s: %s" % (status.get("status"), (status.get("reason") or "")[:80]))
    streaming = data.get("streamingData") or {}
    muxed = {}
    for fmt in streaming.get("formats") or []:
        url = fmt.get("url")
        mime = fmt.get("mimeType", "")
        height = fmt.get("height") or 0
        if not _direct(url) or not height or not mime.startswith("video/mp4") or "mp4a" not in mime:
            continue
        muxed[height] = url
    formats = [{"height": height, "url": muxed[height]} for height in sorted(muxed, reverse=True)]
    manifest = streaming.get("hlsManifestUrl") or ""
    usable = [entry for entry in formats if entry["height"] <= 720]
    if usable:
        url = usable[0]["url"]
    elif manifest and _direct(manifest):
        url = manifest
    elif formats:
        url = formats[-1]["url"]
    else:
        raise ValueError(
            "no direct stream (muxed=%d, adaptive=%d, hls=%s)"
            % (
                len(streaming.get("formats") or []),
                len(streaming.get("adaptiveFormats") or []),
                "yes" if manifest else "no",
            )
        )
    details = data.get("videoDetails") or {}
    return {
        "url": url,
        "title": details.get("title", ""),
        "channel": details.get("author", ""),
        "channelId": details.get("channelId", ""),
        "height": usable[0]["height"] if usable else 0,
        "formats": formats,
    }


def player_streams(video_id):
    reasons = []
    for client in PLAYER_CLIENTS:
        try:
            return _streams_from(_player_request(video_id, client))
        except Exception as exc:
            reasons.append("%s: %s" % (client["name"], exc))
    raise ValueError("fast stream lookup failed | " + " | ".join(reasons))
