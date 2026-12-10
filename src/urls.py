import re
import urllib.parse

VIDEO_ID = re.compile(r"^[A-Za-z0-9_-]{11}$")
CHANNEL_ID = re.compile(r"^UC[A-Za-z0-9_-]{22}$")
URL_PATTERN = re.compile(
    r"(?<![\w.@/-])(?:https?://)?(?:[\w-]+\.)*(?:youtube\.com|youtu\.be|youtube-nocookie\.com)(?:[/?#][^\s]*)?",
    re.IGNORECASE,
)
YOUTUBE_HOSTS = ("youtube.com", "youtube-nocookie.com")
VIDEO_PREFIXES = ("shorts", "embed", "live", "v", "e")
TRAILING = ".,;:!?)]}>'\""


def _clean(candidate):
    return candidate.rstrip(TRAILING)


def _host_matches(host, domain):
    return host == domain or host.endswith("." + domain)


def _video(video_id, short=False):
    if VIDEO_ID.match(video_id or ""):
        return {"type": "video", "id": video_id, "short": short}
    return None


def _from_url(raw):
    candidate = _clean(raw)
    if "://" not in candidate:
        candidate = "https://" + candidate
    try:
        parsed = urllib.parse.urlsplit(candidate)
    except ValueError:
        return None
    host = (parsed.hostname or "").lower()
    segments = [urllib.parse.unquote(part) for part in parsed.path.split("/") if part]
    query = urllib.parse.parse_qs(parsed.query)
    if _host_matches(host, "youtu.be"):
        return _video(segments[0]) if segments else None
    if not any(_host_matches(host, domain) for domain in YOUTUBE_HOSTS):
        return None
    if not segments:
        return None
    first = segments[0]
    if first == "watch":
        return _video((query.get("v") or [""])[0])
    if first in VIDEO_PREFIXES and len(segments) > 1:
        return _video(segments[1], short=first == "shorts")
    if first == "channel" and len(segments) > 1:
        return {"type": "channel", "id": segments[1]} if CHANNEL_ID.match(segments[1]) else None
    if first.startswith("@") and len(first) > 1:
        return {"type": "channel_url", "url": "https://www.youtube.com/" + urllib.parse.quote(first, safe="@")}
    if first in ("c", "user") and len(segments) > 1:
        return {
            "type": "channel_url",
            "url": "https://www.youtube.com/%s/%s" % (first, urllib.parse.quote(segments[1])),
        }
    return None


def parse(text):
    for match in URL_PATTERN.finditer(text or ""):
        result = _from_url(match.group(0))
        if result:
            return result
    return None
