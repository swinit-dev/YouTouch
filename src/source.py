"""YouTube data source backed by the InnerPy library.

InnerPy is a separate component that the app downloads and updates (see
``backend.update_innerpy``). This module loads it from the install directory
and turns its models into the plain dictionaries the interface uses.
"""

import importlib
import os
import sys
import threading

import models

HELP = "InnerPy is not installed. Open Settings and tap Update InnerPy."
MIN_PYTHON = (3, 8)
STREAM_MAX_HEIGHT = 720
STREAM_TIMEOUT = 6.0
WIDE_CLIENTS = ("ANDROID_VR", "IOS", "ANDROID")

_lock = threading.Lock()
_directory = ""
_module = None
_client = None
_error = ""


class NotInstalled(RuntimeError):
    pass


class Unavailable(ValueError):
    """The video cannot be played through InnerPy (a per-video condition)."""


def init(directory):
    """Set the folder that holds the ``innerpy`` package (not loaded yet)."""
    global _directory
    _directory = directory


def installed():
    return bool(_directory) and os.path.isfile(os.path.join(_directory, "innerpy", "_version.py"))


def last_error():
    return _error


def unload():
    """Forget the loaded library so the next call imports the installed copy."""
    global _module, _client
    with _lock:
        _module = None
        _client = None
        for name in [m for m in sys.modules if m == "innerpy" or m.startswith("innerpy.")]:
            del sys.modules[name]
        while _directory in sys.path:
            sys.path.remove(_directory)
        importlib.invalidate_caches()


def _load():
    global _module, _client, _error
    if not installed():
        raise NotInstalled(HELP)
    if sys.version_info < MIN_PYTHON:
        raise NotInstalled("InnerPy needs Python %d.%d or newer" % MIN_PYTHON)
    try:
        sys.path.insert(0, _directory)
        _module = importlib.import_module("innerpy")
        _client = _module.InnerPy("en", "US")
        _error = ""
    except Exception as exc:
        _module = None
        _client = None
        _error = str(exc)
        for name in [m for m in sys.modules if m == "innerpy" or m.startswith("innerpy.")]:
            del sys.modules[name]
        while _directory in sys.path:
            sys.path.remove(_directory)
        raise NotInstalled("InnerPy could not be loaded: %s" % exc)


def check():
    """Load the installed copy now. Raises ``NotInstalled`` when it cannot."""
    client()


def client():
    with _lock:
        if _client is None:
            _load()
        return _client


def _library():
    client()
    return _module


def _clean(url):
    return "https:" + url if url.startswith("//") else url


def _video_item(video, thumbnail=False):
    duration = video.duration_text or ("LIVE" if video.is_live or not video.is_short else "")
    meta = " • ".join(part for part in (video.views_text, video.published_text) if part)
    return models.video_item(
        video.id,
        title=video.title,
        channel=video.channel.name,
        channel_id=video.channel.id,
        avatar=_clean(video.channel.avatar),
        duration=duration,
        thumbnail=_clean(video.thumbnail_url) if thumbnail else "",
        meta=meta,
        published=video.published_text if _is_date(video.published_text) else "",
    )


def _is_date(text):
    return len(text) == 10 and text[4:5] == "-" and text[7:8] == "-"


def _channel_item(channel):
    meta = " • ".join(part for part in (channel.subscribers_text, channel.video_count_text) if part)
    return models.channel_item(channel.id, name=channel.name, avatar=_clean(channel.avatar), meta=meta)


def _page(page, kind="video"):
    library = _library()
    items = []
    for entry in page:
        if kind == "channel" and isinstance(entry, library.Channel):
            items.append(_channel_item(entry))
        elif kind != "channel" and isinstance(entry, library.Video):
            items.append(_video_item(entry, thumbnail=kind == "short"))
    return {"items": items, "next": page.continuation or ""}


def search_page(query, kind="video"):
    return _page(client().search(query, kind=kind), kind)


def search_more(token, kind="video"):
    return _page(client().continue_search(token, kind=kind), kind)


def shorts_page(query):
    return _page(client().search(query, kind="short"), "short")


def shorts_more(token):
    return _page(client().continue_search(token, kind="short"), "short")


def _channel_ref(info):
    library = _library()
    return library.ChannelRef(
        id=info.get("channelId", ""), name=info.get("name", ""), avatar=info.get("avatar", "")
    )


def rss_videos(channel_id, info=None):
    info = info or {}
    page = client().rss(channel_id, fallback=_channel_ref(dict(info, channelId=channel_id)))
    return [_video_item(video) for video in page]


def channel(channel_id):
    result = client().channel_videos(channel_id)
    info = result.info
    summary = {
        "channelId": info.id or channel_id,
        "name": info.name,
        "avatar": _clean(info.avatar),
        "subscribers": info.subscribers_text,
    }
    page = _page(result.page, "video")
    if not summary["name"] and page["items"]:
        summary["name"] = page["items"][0]["channel"]
    return {"info": summary, "items": page["items"], "next": page["next"]}


def channel_more(channel_id, token, info):
    ref = _channel_ref(dict(info, channelId=channel_id))
    return _page(client().continue_channel(token, "video", ref), "video")


def video_details(video_id):
    details = client().video(video_id)
    video = details.video
    item = models.video_item(
        video_id,
        title=video.title,
        channel=video.channel.name,
        channel_id=video.channel.id,
        avatar=_clean(video.channel.avatar),
    )
    item["description"] = details.description
    item["viewsText"] = details.views_text
    item["publishedText"] = details.published_text
    return item


def resolve_channel(url):
    return client().resolve_channel_id(url)


def _is_mp4(fmt):
    return fmt.mime_type.startswith("video/mp4") and "mp4a" in fmt.mime_type


def player_streams(video_id, wide=False):
    """Look up one playable URL.

    Raises ``Unavailable`` when this particular video cannot be played with a
    single URL (private, restricted, ciphered, or video and audio only come
    separately). Other errors (network, rate limit) are not about the video.
    With *wide*, one more player client is tried.
    """
    library = _library()
    try:
        response = client().streams(
            video_id, WIDE_CLIENTS if wide else None, timeout=STREAM_TIMEOUT
        )
    except (library.PlayabilityError, library.NoStreamError) as exc:
        raise Unavailable(str(exc))
    streaming = response.streaming
    url = streaming.best_url(max_height=STREAM_MAX_HEIGHT)
    if not url:
        raise Unavailable(
            "no single-URL stream (%s: video and audio only come separately)" % response.client
        )
    muxed = {}
    for fmt in streaming.muxed():
        if fmt.url and fmt.height and _is_mp4(fmt):
            muxed[fmt.height] = fmt.url
    formats = [{"height": height, "url": muxed[height]} for height in sorted(muxed, reverse=True)]
    usable = [entry for entry in formats if entry["height"] <= STREAM_MAX_HEIGHT]
    return {
        "url": url,
        "title": response.title,
        "channel": response.author,
        "channelId": response.channel_id,
        "height": usable[0]["height"] if usable else 0,
        "formats": formats,
    }
