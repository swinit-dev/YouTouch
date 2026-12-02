import json
import os
import re
import shutil
import time
import unicodedata
import urllib.parse
import zipfile

import models

STOPWORDS = frozenset((
    "the", "and", "for", "with", "from", "this", "that", "you", "your", "are", "was", "how",
    "what", "who", "why", "when", "can", "will", "all", "new", "official", "video", "videos",
    "full", "episode", "live", "best", "top", "part", "feat", "ft", "hd", "audio", "lyrics",
    "que", "para", "com", "uma", "dos", "das", "por", "mais", "como", "não", "nao", "são",
))

_root = None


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
    temporary = _path(name) + ".tmp"
    with open(temporary, "w", encoding="utf-8") as handle:
        json.dump(data, handle, ensure_ascii=False, indent=2)
    os.replace(temporary, _path(name))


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
    likes = _read("likes.json", {})
    dislikes = _read("dislikes.json", {})
    likes.pop(video_id, None)
    dislikes.pop(video_id, None)
    entry = {
        "title": meta.get("title", ""),
        "channel": meta.get("channel", ""),
        "channelId": meta.get("channelId", ""),
        "channelAvatar": meta.get("channelAvatar", ""),
        "thumbnail": meta.get("thumbnail", ""),
        "ts": int(time.time()),
    }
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
    return [
        models.video_item(
            video_id,
            title=entry.get("title", ""),
            channel=entry.get("channel", ""),
            channel_id=entry.get("channelId", ""),
            avatar=entry.get("channelAvatar", ""),
            thumbnail=entry.get("thumbnail", ""),
        )
        for video_id, entry in ordered
    ]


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


def top_tokens(prefs, count):
    positive = [(score, token) for token, score in prefs["tokens"].items() if score >= 1.0]
    positive.sort(reverse=True)
    return [token for _, token in positive[:count]]


def for_you_query(prefs, interests):
    tokens = top_tokens(prefs, 3)
    if tokens:
        return " ".join(tokens)
    if interests:
        return " ".join(interests[:2]).lower() + " videos"
    return "popular videos"


def _clamp(value, low, high):
    return max(low, min(high, value))


def _score(item, prefs):
    key = item.get("channelId") or item.get("channel")
    score = _clamp(prefs["channels"].get(key, 0.0), -4.0, 4.0) * 2.0
    for token in set(_tokens(item.get("title", ""))):
        score += _clamp(prefs["tokens"].get(token, 0.0), -3.0, 3.0) * 0.6
    return score


def rank(items, prefs):
    scored = [(_score(item, prefs), index, item) for index, item in enumerate(items)]
    kept = [entry for entry in scored if entry[0] > -2.0]
    if len(kept) < 8:
        kept = scored
    kept.sort(key=lambda entry: (-entry[0], entry[1]))
    return [entry[2] for entry in kept]


def downloads_record(video_id, entry):
    index = _read("downloads.json", {})
    index[video_id] = entry
    _write("downloads.json", index)


def download_path(video_id):
    entry = _read("downloads.json", {}).get(video_id)
    if not entry:
        return ""
    path = os.path.join(downloads_dir(), entry.get("file", ""))
    return path if os.path.isfile(path) else ""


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
            meta="%.1f MB" % (os.path.getsize(path) / 1048576.0),
        )
        item["file"] = path
        items.append(item)
    return items


def downloads_remove(video_id):
    index = _read("downloads.json", {})
    entry = index.pop(video_id, None)
    if entry:
        for key in ("file", "thumb"):
            path = os.path.join(downloads_dir(), entry.get(key, ""))
            if entry.get(key) and os.path.isfile(path):
                os.remove(path)
    _write("downloads.json", index)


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
        known = ("profile.json", "likes.json", "dislikes.json", "subscriptions.json", "downloads.json")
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
