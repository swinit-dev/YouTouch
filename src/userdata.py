import json
import os
import re
import shutil
import time
import threading
import unicodedata
import urllib.parse
import uuid
import zipfile

import models

STOPWORDS = frozenset((
    "the", "and", "for", "with", "from", "this", "that", "you", "your", "are", "was", "how",
    "what", "who", "why", "when", "can", "will", "all", "new", "official", "video", "videos",
    "full", "episode", "live", "best", "top", "part", "feat", "ft", "hd", "audio", "lyrics",
    "que", "para", "com", "uma", "dos", "das", "por", "mais", "como", "não", "nao", "são",
))

HISTORY_LIMIT = 300
PROGRESS_MIN_MS = 5000

_root = None
_lock = threading.RLock()


def init(base):
    global _root
    _root = os.path.join(base, "user")
    os.makedirs(os.path.join(_root, "Downloads"), exist_ok=True)


def downloads_dir():
    return os.path.join(_root, "Downloads")


def _path(name):
    return os.path.join(_root, name)


def _read(name, default):
    try:
        with open(_path(name), encoding="utf-8") as handle:
            return json.load(handle)
    except (OSError, ValueError):
        return default


def _write(name, data):
    with _lock:
        temporary = _path(name) + ".tmp"
        with open(temporary, "w", encoding="utf-8") as handle:
            json.dump(data, handle, ensure_ascii=False, indent=2)
        os.replace(temporary, _path(name))


def _clock(milliseconds):
    total = max(0, int(milliseconds // 1000))
    hours, rest = divmod(total, 3600)
    minutes, seconds = divmod(rest, 60)
    if hours:
        return "%d:%02d:%02d" % (hours, minutes, seconds)
    return "%d:%02d" % (minutes, seconds)


def _entry(meta, **extra):
    entry = {
        "title": meta.get("title", ""),
        "channel": meta.get("channel", ""),
        "channelId": meta.get("channelId", ""),
        "channelAvatar": meta.get("channelAvatar", ""),
        "thumbnail": meta.get("thumbnail", ""),
        "duration": meta.get("duration", ""),
        "ts": round(time.time(), 3),
    }
    entry.update(extra)
    return entry


def _item(video_id, entry, meta=""):
    return models.video_item(
        video_id,
        title=entry.get("title", ""),
        channel=entry.get("channel", ""),
        channel_id=entry.get("channelId", ""),
        avatar=entry.get("channelAvatar", ""),
        duration=entry.get("duration", ""),
        thumbnail=entry.get("thumbnail", ""),
        meta=meta,
    )


def profile_get():
    data = _read("profile.json", {})
    if not isinstance(data, dict) or not data.get("username"):
        return {"exists": False, "username": "", "avatar": "", "interests": []}
    avatar = _path(data["avatar"]) if data.get("avatar") else ""
    return {
        "exists": True,
        "username": data["username"],
        "avatar": avatar if avatar and os.path.isfile(avatar) else "",
        "interests": data.get("interests", []),
    }


def profile_save(username, avatar_url, interests):
    data = _read("profile.json", {})
    if not isinstance(data, dict):
        data = {}
    data["username"] = username.strip()
    data["interests"] = list(interests)
    data.setdefault("created", int(time.time()))
    if avatar_url:
        source = urllib.parse.unquote(avatar_url[7:] if avatar_url.startswith("file://") else avatar_url)
        if os.path.isfile(source):
            name = "avatar-%d%s" % (int(time.time()), os.path.splitext(source)[1].lower() or ".png")
            shutil.copyfile(source, _path(name))
            previous = data.get("avatar")
            if previous and previous != name and os.path.isfile(_path(previous)):
                os.remove(_path(previous))
            data["avatar"] = name
    _write("profile.json", data)
    return profile_get()


def rating(video_id):
    if video_id in _read("likes.json", {}):
        return 1
    if video_id in _read("dislikes.json", {}):
        return -1
    return 0


def rate(video_id, value, meta):
    with _lock:
        likes = _read("likes.json", {})
        dislikes = _read("dislikes.json", {})
        likes.pop(video_id, None)
        dislikes.pop(video_id, None)
        entry = _entry(meta)
        if value == 1:
            likes[video_id] = entry
        elif value == -1:
            dislikes[video_id] = entry
        _write("likes.json", likes)
        _write("dislikes.json", dislikes)
    return value if value in (1, -1) else 0


def disliked_ids():
    return set(_read("dislikes.json", {}))


def likes_items():
    entries = _read("likes.json", {})
    ordered = sorted(entries.items(), key=lambda pair: pair[1].get("ts", 0), reverse=True)
    return [_item(video_id, entry) for video_id, entry in ordered]


def subscriptions():
    entries = _read("subscriptions.json", {})
    items = [
        {"channelId": channel_id, "name": entry.get("name", ""), "avatar": entry.get("avatar", "")}
        for channel_id, entry in entries.items()
    ]
    return sorted(items, key=lambda item: item["name"].lower())


def is_subscribed(channel_id):
    return channel_id in _read("subscriptions.json", {})


def toggle_subscription(channel_id, name, avatar):
    with _lock:
        entries = _read("subscriptions.json", {})
        if channel_id in entries:
            del entries[channel_id]
            subscribed = False
        else:
            entries[channel_id] = {"name": name, "avatar": avatar, "ts": int(time.time())}
            subscribed = True
        _write("subscriptions.json", entries)
    return subscribed


def _tokens(text):
    return [
        token for token in re.findall(r"\w+", text.lower())
        if len(token) >= 3 and not token.isdigit() and token not in STOPWORDS
    ]


def preferences():
    channels = {}
    tokens = {}
    for name, weight in (("likes.json", 1.0), ("dislikes.json", -1.5)):
        for entry in _read(name, {}).values():
            key = entry.get("channelId") or entry.get("channel")
            if key:
                channels[key] = channels.get(key, 0.0) + weight
            for token in set(_tokens(entry.get("title", ""))):
                tokens[token] = tokens.get(token, 0.0) + weight
    return {"channels": channels, "tokens": tokens}


def for_you_queries(prefs, interests, count=3):
    queries = []
    used = set()
    liked = sorted(_read("likes.json", {}).values(), key=lambda entry: entry.get("ts", 0), reverse=True)
    for entry in liked:
        tokens = [
            token for token in dict.fromkeys(_tokens(entry.get("title", "")))
            if token not in used and prefs["tokens"].get(token, 0.0) >= 1.0
        ]
        if not tokens:
            continue
        tokens.sort(key=lambda token: -prefs["tokens"][token])
        chosen = tokens[:2]
        used.update(chosen)
        queries.append(" ".join(chosen))
        if len(queries) >= count:
            break
    for interest in interests:
        if len(queries) >= count:
            break
        text = interest.lower() + " videos"
        if text not in queries:
            queries.append(text)
    return queries or ["popular videos"]


def _clamp(value, low, high):
    return max(low, min(high, value))


def _score(item, prefs, scoped):
    key = item.get("channelId") or item.get("channel")
    score = _clamp(prefs["channels"].get(key, 0.0), -4.0, 4.0) * 2.0
    if not scoped:
        for token in set(_tokens(item.get("title", ""))):
            score += _clamp(prefs["tokens"].get(token, 0.0), -3.0, 3.0) * 0.6
    return score


def rank(items, prefs, scoped=False):
    scored = [(_score(item, prefs, scoped), index, item) for index, item in enumerate(items)]
    kept = [entry for entry in scored if entry[0] > -2.0]
    if len(kept) < 8:
        kept = scored
    kept.sort(key=lambda entry: (-entry[0], entry[1]))
    return [entry[2] for entry in kept]


def downloads_record(video_id, entry):
    with _lock:
        index = _read("downloads.json", {})
        index[video_id] = entry
        _write("downloads.json", index)


def download_path(video_id):
    entry = _read("downloads.json", {}).get(video_id)
    if not entry:
        return ""
    path = os.path.join(downloads_dir(), entry.get("file", ""))
    return path if os.path.isfile(path) else ""


def download_kind(video_id):
    return _read("downloads.json", {}).get(video_id, {}).get("kind", "video")


def downloads_items():
    index = _read("downloads.json", {})
    ordered = sorted(index.items(), key=lambda pair: pair[1].get("ts", 0), reverse=True)
    items = []
    for video_id, entry in ordered:
        path = os.path.join(downloads_dir(), entry.get("file", ""))
        if not os.path.isfile(path):
            continue
        thumb = os.path.join(downloads_dir(), entry.get("thumb", ""))
        item = models.video_item(
            video_id,
            title=entry.get("title", ""),
            channel=entry.get("channel", ""),
            channel_id=entry.get("channelId", ""),
            avatar=entry.get("channelAvatar", ""),
            duration=entry.get("duration", ""),
            thumbnail="file://" + thumb if entry.get("thumb") and os.path.isfile(thumb) else "",
            meta="%.1f MB" % (os.path.getsize(path) / 1048576.0) + (" • Audio" if entry.get("kind") == "audio" else ""),
            file=path,
            kind=entry.get("kind", "video"),
        )
        items.append(item)
    return items


def downloads_remove(video_id):
    with _lock:
        index = _read("downloads.json", {})
        entry = index.pop(video_id, None)
        if entry:
            for key in ("file", "thumb"):
                path = os.path.join(downloads_dir(), entry.get(key, ""))
                if entry.get(key) and os.path.isfile(path):
                    os.remove(path)
        _write("downloads.json", index)


def history_add(video_id, meta):
    with _lock:
        entries = _read("history.json", {})
        entries[video_id] = _entry(meta)
        if len(entries) > HISTORY_LIMIT:
            ordered = sorted(entries.items(), key=lambda pair: pair[1].get("ts", 0), reverse=True)
            entries = dict(ordered[:HISTORY_LIMIT])
        _write("history.json", entries)


def history_items():
    entries = _read("history.json", {})
    ordered = sorted(entries.items(), key=lambda pair: pair[1].get("ts", 0), reverse=True)
    return [_item(video_id, entry) for video_id, entry in ordered]


def history_remove(video_id):
    with _lock:
        entries = _read("history.json", {})
        if entries.pop(video_id, None) is not None:
            _write("history.json", entries)


def progress_save(video_id, position, duration, meta):
    position = int(position)
    duration = max(0, int(duration))
    if position < PROGRESS_MIN_MS or (duration > 0 and position >= duration):
        return
    with _lock:
        entries = _read("progress.json", {})
        entries[video_id] = _entry(meta, position=position, length=duration)
        _write("progress.json", entries)


def progress_clear(video_id):
    with _lock:
        entries = _read("progress.json", {})
        if entries.pop(video_id, None) is not None:
            _write("progress.json", entries)


def progress_position(video_id):
    entry = _read("progress.json", {}).get(video_id)
    if not entry:
        return 0
    return int(entry.get("position", 0))


def continue_items():
    entries = _read("progress.json", {})
    ordered = sorted(entries.items(), key=lambda pair: pair[1].get("ts", 0), reverse=True)
    items = []
    for video_id, entry in ordered:
        length = entry.get("length", 0)
        meta = "Resume at %s" % _clock(entry.get("position", 0))
        if length > 0:
            meta += " of %s" % _clock(length)
        items.append(_item(video_id, entry, meta))
    return items


def _playlist_video(video_id, meta):
    video = _entry(meta)
    video["videoId"] = video_id
    return video


def playlists_list(video_id=""):
    entries = _read("playlists.json", {})
    ordered = sorted(entries.items(), key=lambda pair: pair[1].get("created", 0))
    return [
        {
            "playlistId": playlist_id,
            "name": entry.get("name", ""),
            "count": len(entry.get("videos", [])),
            "contains": any(video.get("videoId") == video_id for video in entry.get("videos", [])) if video_id else False,
        }
        for playlist_id, entry in ordered
    ]


def playlist_create(name):
    with _lock:
        entries = _read("playlists.json", {})
        playlist_id = uuid.uuid4().hex[:12]
        entries[playlist_id] = {"name": name.strip() or "Playlist", "created": time.time(), "videos": []}
        _write("playlists.json", entries)
    return playlist_id


def playlist_rename(playlist_id, name):
    with _lock:
        entries = _read("playlists.json", {})
        if playlist_id in entries and name.strip():
            entries[playlist_id]["name"] = name.strip()
            _write("playlists.json", entries)
        return entries.get(playlist_id, {}).get("name", "")


def playlist_delete(playlist_id):
    with _lock:
        entries = _read("playlists.json", {})
        if entries.pop(playlist_id, None) is not None:
            _write("playlists.json", entries)


def playlist_toggle(playlist_id, video_id, meta):
    with _lock:
        entries = _read("playlists.json", {})
        playlist = entries.get(playlist_id)
        if playlist is None:
            return False
        videos = playlist.setdefault("videos", [])
        remaining = [video for video in videos if video.get("videoId") != video_id]
        contains = len(remaining) == len(videos)
        if contains:
            remaining.append(_playlist_video(video_id, meta))
        playlist["videos"] = remaining
        _write("playlists.json", entries)
        return contains


def playlist_remove(playlist_id, video_id):
    with _lock:
        entries = _read("playlists.json", {})
        playlist = entries.get(playlist_id)
        if playlist is not None:
            playlist["videos"] = [v for v in playlist.get("videos", []) if v.get("videoId") != video_id]
            _write("playlists.json", entries)


def playlist_items(playlist_id):
    playlist = _read("playlists.json", {}).get(playlist_id)
    if playlist is None:
        return {"name": "", "items": []}
    items = []
    for video in playlist.get("videos", []):
        video_id = video.get("videoId", "")
        item = _item(video_id, video)
        path = download_path(video_id)
        if path:
            item["file"] = path
            item["kind"] = download_kind(video_id)
        items.append(item)
    return {"name": playlist.get("name", ""), "items": items}


def _slug(text):
    ascii_text = unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode("ascii")
    return re.sub(r"[^a-z0-9]+", "-", ascii_text.lower()).strip("-")


def export_zip(directory):
    name = _slug(profile_get()["username"]) or "youtouch-data"
    os.makedirs(directory, exist_ok=True)
    path = os.path.join(directory, name + ".zip")
    temporary = path + ".tmp"
    with zipfile.ZipFile(temporary, "w", zipfile.ZIP_DEFLATED) as bundle:
        for folder, _, files in os.walk(_root):
            for filename in files:
                if filename.endswith(".tmp"):
                    continue
                full = os.path.join(folder, filename)
                arcname = os.path.relpath(full, _root)
                is_media = arcname.startswith("Downloads" + os.sep) and not arcname.endswith(".json")
                bundle.write(full, arcname, zipfile.ZIP_STORED if is_media else zipfile.ZIP_DEFLATED)
    os.replace(temporary, path)
    return path


def import_zip(path):
    if not zipfile.is_zipfile(path):
        raise ValueError("The selected file is not a zip archive")
    staging = _root + ".import"
    previous = _root + ".old"
    shutil.rmtree(staging, ignore_errors=True)
    os.makedirs(staging)
    try:
        with zipfile.ZipFile(path) as bundle:
            names = [n for n in bundle.namelist() if not n.endswith("/")]
            prefix = "user/" if names and all(n.startswith("user/") for n in names) else ""
            root = os.path.realpath(staging)
            for member in bundle.infolist():
                if member.filename.endswith("/"):
                    continue
                target = os.path.realpath(os.path.join(staging, member.filename[len(prefix):]))
                if not target.startswith(root + os.sep):
                    raise ValueError("The archive contains an unsafe path")
                os.makedirs(os.path.dirname(target), exist_ok=True)
                with bundle.open(member) as source, open(target, "wb") as out:
                    shutil.copyfileobj(source, out)
        known = (
            "profile.json", "likes.json", "dislikes.json", "subscriptions.json", "downloads.json",
            "history.json", "progress.json", "playlists.json",
        )
        if not any(os.path.isfile(os.path.join(staging, name)) for name in known):
            raise ValueError("This zip is not a YouTouch data export")
        shutil.rmtree(previous, ignore_errors=True)
        os.rename(_root, previous)
        try:
            os.rename(staging, _root)
        except OSError:
            os.rename(previous, _root)
            raise
    except Exception:
        shutil.rmtree(staging, ignore_errors=True)
        raise
    shutil.rmtree(previous, ignore_errors=True)
    os.makedirs(downloads_dir(), exist_ok=True)
    return profile_get()


def reset():
    shutil.rmtree(_root, ignore_errors=True)
    os.makedirs(downloads_dir(), exist_ok=True)
    return profile_get()
