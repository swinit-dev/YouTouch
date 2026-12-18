import json
import os
import threading

QUALITIES = (0, 144, 240, 360, 480, 720, 1080)
CHANNELS = ("stable", "nightly", "master")
INNERPY_BRANCHES = ("stable", "nightly", "dev")
ENGINES = ("innerpy", "ytdlp", "frontends")
ARCHITECTURES = ("", "arm64", "amd64", "armhf")

SCHEMA = 4
RESET_SINCE = {
    "ytdlpChannel": 2,
    "quickjsArch": 2,
    "quickjsRelease": 2,
    "searchUrls": 3,
    "innerpyBranch": 4,
    "engineOrder": 4,
}

DEFAULTS = {
    "defaultQuality": 0,
    "searchUrls": True,
    "feedDisabled": False,
    "shortsDisabled": False,
    "autoRepeat": False,
    "ytdlpChannel": "stable",
    "quickjsArch": "",
    "quickjsRelease": "latest",
    "innerpyBranch": "stable",
    "engineOrder": ["ytdlp", "innerpy", "frontends"],
}

_path = None
_lock = threading.Lock()
_cache = None


def init(base):
    global _path, _cache
    _path = os.path.join(base, "settings.json")
    _cache = None


def _valid(key, value):
    if key not in DEFAULTS:
        return False
    if key == "defaultQuality":
        return isinstance(value, int) and not isinstance(value, bool) and value in QUALITIES
    if key == "ytdlpChannel":
        return value in CHANNELS
    if key == "innerpyBranch":
        return value in INNERPY_BRANCHES
    if key == "engineOrder":
        return isinstance(value, list) and all(isinstance(v, str) for v in value) and sorted(value) == sorted(ENGINES)
    if key == "quickjsArch":
        return value in ARCHITECTURES
    if key == "quickjsRelease":
        return isinstance(value, str) and 0 < len(value) <= 64
    return isinstance(value, bool)


def _load():
    data = _copy(DEFAULTS)
    try:
        with open(_path, encoding="utf-8") as handle:
            stored = json.load(handle)
    except (OSError, ValueError):
        return data
    if isinstance(stored, dict):
        schema = stored.get("schema", 1)
        for key, value in stored.items():
            if schema < RESET_SINCE.get(key, 0):
                continue
            if _valid(key, value):
                data[key] = value
    return data


def _copy(data):
    return {key: list(value) if isinstance(value, list) else value for key, value in data.items()}


def get():
    global _cache
    with _lock:
        if _cache is None:
            _cache = _load()
        return _copy(_cache)


def set_value(key, value):
    global _cache
    with _lock:
        if _cache is None:
            _cache = _load()
        if _valid(key, value):
            _cache[key] = value
            temporary = _path + ".tmp"
            with open(temporary, "w", encoding="utf-8") as handle:
                json.dump(dict(_cache, schema=SCHEMA), handle, indent=2)
            os.replace(temporary, _path)
        return _copy(_cache)
