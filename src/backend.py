import importlib
import json
import os
import platform
import re
import shutil
import sys
import time
import urllib.error
import urllib.request
import zipfile

import frontends
import innertube

APP_ID = "yt.swinit-dev"
RELEASE_API = "https://api.github.com/repos/yt-dlp/yt-dlp/releases/latest"
RELEASE_URL = "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp"
USER_AGENT = "YouTouch/0.1"
STREAM_FORMAT = (
    "best[protocol^=m3u8][height<=720][vcodec!=none][acodec!=none]"
    "/best[height<=720][vcodec!=none][acodec!=none]"
    "/best[vcodec!=none][acodec!=none]"
    "/best"
)
VERSION_PATTERN = re.compile(r"__version__\s*=\s*['\"]([^'\"]+)['\"]")

_here = os.path.dirname(os.path.abspath(__file__))
_bundled = os.path.join(_here, "vendor", "yt-dlp")
_engine_dir = None
_ytdlp = None
_load_error = ""
_ytdlp_retry_at = 0.0


def _log(message):
    print("[youtouch] " + message, file=sys.stderr, flush=True)


class _Logger:
    def debug(self, message):
        pass

    def info(self, message):
        pass

    def warning(self, message):
        _log("yt-dlp warning: %s" % message)

    def error(self, message):
        _log("yt-dlp error: %s" % message)


def _current_dir():
    return os.path.join(_engine_dir, "current")


def _parse_version(source):
    match = VERSION_PATTERN.search(source)
    if not match:
        raise ValueError("Could not read the engine version")
    return match.group(1)


def _zip_version(path, verify=False):
    with zipfile.ZipFile(path) as bundle:
        if verify and bundle.testzip() is not None:
            raise ValueError("Downloaded bundle is corrupted")
        return _parse_version(bundle.read("yt_dlp/version.py").decode("utf-8"))


def _dir_version(path):
    version_file = os.path.join(path, "yt_dlp", "version.py")
    if not os.path.isfile(version_file):
        return ""
    try:
        with open(version_file, encoding="utf-8") as handle:
            return _parse_version(handle.read())
    except (OSError, ValueError):
        return ""


def _bundled_version():
    if not os.path.isfile(_bundled) or not zipfile.is_zipfile(_bundled):
        return ""
    try:
        return _zip_version(_bundled)
    except Exception:
        return ""


def _extract(archive, destination):
    if os.path.isdir(destination):
        shutil.rmtree(destination)
    with zipfile.ZipFile(archive) as bundle:
        bundle.extractall(destination)


def _prepare_engine():
    installed = _dir_version(_current_dir())
    bundled = _bundled_version()
    if bundled and (not installed or bundled > installed):
        _extract(_bundled, _current_dir())


def _unload():
    for name in [m for m in sys.modules if m == "yt_dlp" or m.startswith("yt_dlp.")]:
        del sys.modules[name]
    current = _current_dir()
    while current in sys.path:
        sys.path.remove(current)
    importlib.invalidate_caches()


def _load():
    global _ytdlp, _load_error
    started = time.time()
    _unload()
    try:
        _prepare_engine()
        sys.path.insert(0, _current_dir())
        _ytdlp = importlib.import_module("yt_dlp")
        _load_error = ""
    except Exception as exc:
        _unload()
        _ytdlp = None
        _load_error = str(exc)
    _log("engine load finished in %.1fs, ok=%s, error=%s" % (time.time() - started, _ytdlp is not None, _load_error))
    return _ytdlp is not None


def _ensure_loaded():
    if _ytdlp is None:
        _load()
    return _ytdlp is not None


def _probe(url, headers):
    request = urllib.request.Request(url, headers=dict(headers, Range="bytes=0-1"))
    try:
        with urllib.request.urlopen(request, timeout=10) as response:
            return "HTTP %d %s" % (response.status, response.headers.get("Content-Type", ""))
    except urllib.error.HTTPError as exc:
        return "HTTP %d" % exc.code
    except Exception as exc:
        return str(exc)


def _js_runtime_path():
    path = os.path.join(_here, "vendor", "qjs-%s" % platform.machine())
    if not os.path.isfile(path):
        return ""
    if not os.access(path, os.X_OK):
        _log("js runtime found but not executable: %s" % path)
        return ""
    return path


def _opts(extra=None):
    opts = {
        "logger": _Logger(),
        "noplaylist": True,
        "socket_timeout": 20,
    }
    if extra:
        opts.update(extra)
    return opts


def _format_duration(seconds):
    if not seconds:
        return ""
    seconds = int(seconds)
    hours, rest = divmod(seconds, 3600)
    minutes, secs = divmod(rest, 60)
    if hours:
        return "%d:%02d:%02d" % (hours, minutes, secs)
    return "%d:%02d" % (minutes, secs)


def init():
    global _engine_dir
    base = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    _engine_dir = os.path.join(base, APP_ID, "engine")
    os.makedirs(_engine_dir, exist_ok=True)
    legacy = os.path.join(_engine_dir, "yt-dlp")
    if os.path.isfile(legacy):
        os.remove(legacy)
    return {"version": engine_version()}


def engine_version():
    return max(_dir_version(_current_dir()), _bundled_version())


def engine_info():
    return {"version": engine_version(), "error": _load_error}


def search(query, limit=20):
    started = time.time()
    try:
        items = innertube.search(query, limit)
    except Exception as exc:
        _log("search failed after %.1fs: %s" % (time.time() - started, exc))
        return {"error": "Search failed: %s" % exc}
    _log("search returned %d items in %.1fs" % (len(items), time.time() - started))
    return {"items": items}


def _resolve_ytdlp(video_id):
    started = time.time()
    if not _ensure_loaded():
        return {"error": "The yt-dlp engine could not load: %s" % _load_error}
    youtube_args = {"skip": ["dash", "translated_subs"]}
    options = {"format": STREAM_FORMAT, "extractor_args": {"youtube": youtube_args}}
    runtime = _js_runtime_path()
    _log("js runtime: %s" % (runtime or "none"))
    if runtime:
        youtube_args["player_client"] = ["web_embedded", "web_safari"]
        options["js_runtimes"] = {"quickjs": {"path": runtime}}
    try:
        with _ytdlp.YoutubeDL(_opts(options)) as ydl:
            info = ydl.extract_info(
                "https://www.youtube.com/watch?v=" + video_id, download=False
            )
    except Exception as exc:
        _log("resolve failed after %.1fs: %s" % (time.time() - started, exc))
        return {"error": "Could not load video: %s" % exc}
    url = info.get("url") or (info.get("requested_formats") or [{}])[0].get("url")
    if not url:
        return {"error": "No playable stream found"}
    _log("selected format %s ext=%s protocol=%s height=%s" % (
        info.get("format_id"), info.get("ext"), info.get("protocol"), info.get("height")))
    status = _probe(url, info.get("http_headers") or {})
    _log("stream probe: %s" % status)
    if not (status.startswith("HTTP 200") or status.startswith("HTTP 206")):
        return {"error": "yt-dlp stream rejected by the server (%s)" % status}
    _log("resolve ok in %.1fs" % (time.time() - started))
    return {
        "url": url,
        "title": info.get("title") or "",
        "channel": info.get("channel") or info.get("uploader") or "",
    }


def resolve(video_id):
    global _ytdlp_retry_at
    errors = []
    if time.time() >= _ytdlp_retry_at:
        reply = _resolve_ytdlp(video_id)
        if "url" in reply:
            return reply
        errors.append(reply["error"][:200])
        _ytdlp_retry_at = time.time() + 600
    _log("trying public frontends")
    started = time.time()
    reply = frontends.resolve(video_id)
    if "url" in reply:
        _log("frontend stream found in %.1fs" % (time.time() - started))
        return reply
    errors.append(reply["error"])
    return {"error": " | ".join(errors)}


def update_engine():
    try:
        request = urllib.request.Request(
            RELEASE_API,
            headers={"User-Agent": USER_AGENT, "Accept": "application/vnd.github+json"},
        )
        with urllib.request.urlopen(request, timeout=20) as response:
            latest = json.load(response)["tag_name"]
    except Exception as exc:
        return {"status": "error", "message": "Could not check for updates: %s" % exc}
    current = engine_version()
    if current and current == latest:
        return {"status": "up_to_date", "version": current}
    archive = os.path.join(_engine_dir, "download.tmp")
    staging = os.path.join(_engine_dir, "staging")
    previous = os.path.join(_engine_dir, "previous")
    try:
        request = urllib.request.Request(RELEASE_URL, headers={"User-Agent": USER_AGENT})
        with urllib.request.urlopen(request, timeout=60) as response, open(archive, "wb") as out:
            shutil.copyfileobj(response, out)
        if not zipfile.is_zipfile(archive):
            raise ValueError("Downloaded file is not a valid yt-dlp bundle")
        _zip_version(archive, verify=True)
        _extract(archive, staging)
        _unload()
        if os.path.isdir(previous):
            shutil.rmtree(previous)
        if os.path.isdir(_current_dir()):
            os.rename(_current_dir(), previous)
        os.rename(staging, _current_dir())
    except Exception as exc:
        if not os.path.isdir(_current_dir()) and os.path.isdir(previous):
            os.rename(previous, _current_dir())
        shutil.rmtree(staging, ignore_errors=True)
        _ytdlp_reset()
        return {"status": "error", "message": "Update failed: %s" % exc}
    finally:
        if os.path.exists(archive):
            os.remove(archive)
    shutil.rmtree(previous, ignore_errors=True)
    _load()
    return {"status": "updated", "version": engine_version()}


def _ytdlp_reset():
    global _ytdlp
    _ytdlp = None
