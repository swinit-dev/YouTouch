import importlib
import json
import os
import platform
import re
import shutil
import socket
import struct
import subprocess
import sys
import tarfile
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from concurrent.futures import ThreadPoolExecutor

import appsettings
import audio
import frontends
import lock
import models
import source
import urls
import userdata

try:
    import pyotherside
except ImportError:
    pyotherside = None

APP_ID = "yt.swinit-dev"
YTDLP_CHANNELS = (
    ("stable", "Stable", "yt-dlp/yt-dlp"),
    ("nightly", "Nightly", "yt-dlp/yt-dlp-nightly-builds"),
    ("master", "Master", "yt-dlp/yt-dlp-master-builds"),
)
INNERPY_BRANCHES = (
    ("stable", "Stable"),
    ("nightly", "Nightly"),
    ("dev", "Dev"),
)
INNERPY_COMMIT_API = "https://api.github.com/repos/InnerPy/InnerPy/commits/%s"
INNERPY_ARCHIVE_URL = "https://github.com/InnerPy/InnerPy/archive/%s.zip"
ENGINE_LABELS = (
    ("innerpy", "InnerPy"),
    ("ytdlp", "yt-dlp"),
    ("frontends", "Piped / Invidious"),
)
ARCHITECTURES = (("arm64", "ARM64"), ("amd64", "AMD64"), ("armhf", "ARMHF"))
URL_CACHE_TTL = 5400
URL_CACHE_LIMIT = 40
SUBSCRIPTIONS_PAGE = 20
CHANNEL_PAGE = 30
UPLOAD_PLAYLISTS = ("UULF", "UU")
AUDIO_FORMAT = (
    "bestaudio[ext=m4a][protocol^=http][protocol!*=m3u8][protocol!*=dash]"
    "/bestaudio[acodec^=mp4a][protocol^=http][protocol!*=m3u8][protocol!*=dash]"
    "/bestaudio[ext=m4a]"
    "/bestaudio[acodec^=mp4a]"
    "/bestaudio"
)
AUDIO_SOURCE_FORMAT = (
    "best[height<=360][protocol^=http][vcodec!=none][acodec!=none]"
    "/best[height<=360][vcodec!=none][acodec!=none]"
    "/worst[vcodec!=none][acodec!=none]"
)
USER_AGENT = "YouTouch/0.1"
STREAM_FORMAT = (
    "best[protocol^=m3u8][height<=720][vcodec!=none][acodec!=none]"
    "/best[height<=720][vcodec!=none][acodec!=none]"
    "/best[vcodec!=none][acodec!=none]"
    "/best"
)
VERSION_PATTERN = re.compile(r"__version__\s*=\s*['\"]([^'\"]+)['\"]")

QUICKJS_RELEASE_API = "https://api.github.com/repos/quickjs-ng/quickjs/releases/latest"
QUICKJS_TAG_API = "https://api.github.com/repos/quickjs-ng/quickjs/releases/tags/%s"
QUICKJS_RELEASES_API = "https://api.github.com/repos/quickjs-ng/quickjs/releases?per_page=8"
ARCH_TOKENS = {
    "arm64": ("aarch64", "arm64"),
    "amd64": ("x86_64", "amd64", "x64"),
    "armhf": ("armv7", "armv7l", "armhf", "arm32"),
}
SKIPPED_ASSET_MARKERS = (
    "qjsc", "wasm", "windows", "darwin", "macos", "android",
    ".sha", ".sig", ".asc", ".txt", ".json",
)

_here = os.path.dirname(os.path.abspath(__file__))
_bundled = os.path.join(_here, "vendor", "yt-dlp")
_engine_dir = None
_ytdlp = None
_resolver = None
_load_error = ""
_load_lock = threading.Lock()
_resolver_lock = threading.Lock()
_url_cache = {}
_inflight = {}
_inflight_lock = threading.Lock()
_fast = {"failures": 0, "paused_until": 0.0}
_short_failed = {}
FAST_FAILURE_LIMIT = 3
FAST_PAUSE_SECONDS = 60
RESOLVER_WAIT_SECONDS = 60
SHORT_FAILURE_TTL = 600
_subscriptions = {"pool": [], "seen": set(), "offset": 0, "streams": {}}
_subscriptions_lock = threading.Lock()
_active_downloads = set()
_export_lock = threading.Lock()
_jobs = {}
_jobs_lock = threading.Lock()
_job_context = threading.local()


def _log(message):
    print("[youtouch] " + message, file=sys.stderr, flush=True)


_system_getaddrinfo = socket.getaddrinfo


def _ipv4_first(*args, **kwargs):
    results = _system_getaddrinfo(*args, **kwargs)
    return sorted(results, key=lambda entry: entry[0] != socket.AF_INET)


def _prefer_ipv4():
    """Try IPv4 addresses first for every connection of this process.

    Many mobile networks hand out an IPv6 address that cannot reach YouTube. The
    connection then waits for a timeout before falling back to IPv4, which makes
    yt-dlp and the public frontends look frozen.
    """
    socket.getaddrinfo = _ipv4_first


class _Logger:
    def debug(self, message):
        pass

    def info(self, message):
        _log("yt-dlp: %s" % message)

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
    global _resolver
    _resolver = None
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
    with _load_lock:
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
    return _quickjs_path() if _quickjs_ready() else ""


def _cache_dir():
    base = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
    path = os.path.join(base, APP_ID, "yt-dlp")
    try:
        os.makedirs(path, exist_ok=True)
    except OSError:
        return False
    return path


def _opts(extra=None):
    opts = {
        "logger": _Logger(),
        "noplaylist": True,
        "socket_timeout": 20,
        "cachedir": _cache_dir(),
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
    _prefer_ipv4()
    userdata.init(os.path.join(base, APP_ID))
    appsettings.init(os.path.join(base, APP_ID))
    lock.init(os.path.join(base, APP_ID))
    source.init(_innerpy_current())
    legacy = os.path.join(_engine_dir, "yt-dlp")
    if os.path.isfile(legacy):
        os.remove(legacy)
    return {"version": engine_version()}


def engine_version():
    return max(_dir_version(_current_dir()), _bundled_version())


def engine_info():
    return {"version": engine_version(), "error": _load_error}


def _ydl_options(video_format):
    youtube_args = {"skip": ["dash", "translated_subs"]}
    options = {"format": video_format, "extractor_args": {"youtube": youtube_args}}
    runtime = _js_runtime_path()
    if runtime:
        youtube_args["player_client"] = ["web_embedded", "web_safari"]
        options["js_runtimes"] = {"quickjs": {"path": runtime}}
    return _opts(options)


def _muxed_formats(info):
    best = {}
    for fmt in info.get("formats") or []:
        url = fmt.get("url")
        height = fmt.get("height")
        if not url or not height:
            continue
        if fmt.get("vcodec") in (None, "none") or fmt.get("acodec") in (None, "none"):
            continue
        protocol = fmt.get("protocol") or ""
        if not (protocol.startswith("http") or protocol.startswith("m3u8")):
            continue
        rank = 0 if protocol.startswith("http") else 1
        if height not in best or rank < best[height][0]:
            best[height] = (rank, url)
    return [{"height": height, "url": best[height][1]} for height in sorted(best, reverse=True)]


def _get_resolver():
    global _resolver
    if _resolver is None:
        _resolver = _ytdlp.YoutubeDL(_ydl_options(STREAM_FORMAT))
    return _resolver


def _warm_worker():
    if not engine_version():
        return
    started = time.time()
    try:
        if _ensure_loaded():
            with _resolver_lock:
                _get_resolver()
    except Exception as exc:
        _log("warm up failed: %s" % exc)
    _log("warm up finished in %.1fs" % (time.time() - started))


def warm_up():
    threading.Thread(target=_warm_worker, daemon=True).start()
    return {"started": True}


def _cache_get(video_id):
    entry = _url_cache.get(video_id)
    if entry and time.time() - entry[0] < URL_CACHE_TTL:
        return dict(entry[1])
    _url_cache.pop(video_id, None)
    return None


def _cache_put(video_id, reply):
    if len(_url_cache) >= URL_CACHE_LIMIT:
        oldest = min(_url_cache, key=lambda key: _url_cache[key][0])
        del _url_cache[oldest]
    _url_cache[video_id] = (time.time(), dict(reply))


def _resolve_ytdlp(video_id):
    started = time.time()
    if not _ensure_loaded():
        return {"error": "The yt-dlp engine could not load: %s" % _load_error}
    if not _resolver_lock.acquire(timeout=RESOLVER_WAIT_SECONDS):
        _log("yt-dlp is still busy after %ds, giving up on %s" % (RESOLVER_WAIT_SECONDS, video_id))
        return {"error": "yt-dlp is still busy with another video"}
    try:
        info = _get_resolver().extract_info(
            "https://www.youtube.com/watch?v=" + video_id, download=False
        )
    except Exception as exc:
        _log("resolve failed after %.1fs: %s" % (time.time() - started, exc))
        return {"error": "Could not load video: %s" % exc}
    finally:
        _resolver_lock.release()
    url = info.get("url") or (info.get("requested_formats") or [{}])[0].get("url")
    if not url:
        return {"error": "No playable stream found"}
    status = _probe(url, info.get("http_headers") or {})
    if not (status.startswith("HTTP 200") or status.startswith("HTTP 206")):
        return {"error": "yt-dlp stream rejected by the server (%s)" % status}
    _log("resolve ok in %.1fs (%s)" % (time.time() - started, info.get("format_id")))
    return {
        "url": url,
        "title": info.get("title") or "",
        "channel": info.get("channel") or info.get("uploader") or "",
        "height": info.get("height") or 0,
        "formats": _muxed_formats(info),
    }


def _resolve_innerpy(video_id, wide=False):
    if _fast["paused_until"] > time.time():
        return {"error": "InnerPy is paused for a moment after repeated failures"}
    started = time.time()
    try:
        reply = source.player_streams(video_id, wide)
    except source.NotInstalled as exc:
        return {"error": str(exc)}
    except source.Unavailable as exc:
        _log("InnerPy cannot play %s: %s" % (video_id, exc))
        return {"error": "InnerPy: %s" % exc}
    except Exception as exc:
        _fast["failures"] += 1
        _log("InnerPy resolve failed (%d): %s" % (_fast["failures"], exc))
        if _fast["failures"] >= FAST_FAILURE_LIMIT:
            _fast["failures"] = 0
            _fast["paused_until"] = time.time() + FAST_PAUSE_SECONDS
        return {"error": "InnerPy: %s" % exc}
    _fast["failures"] = 0
    reply["fast"] = True
    _log("InnerPy resolve ok in %.2fs" % (time.time() - started))
    return reply


def _resolve_frontends(video_id):
    _log("trying public frontends")
    reply = frontends.resolve(video_id)
    if "url" in reply:
        reply.setdefault("height", 0)
        reply.setdefault("formats", [])
    return reply


def _resolve_short(video_id, slow):
    """Shorts only use InnerPy: yt-dlp is too slow for a swipe feed."""
    if slow:
        return {"error": "This Short could not be played"}
    reply = _resolve_innerpy(video_id, wide=True)
    if "url" not in reply:
        _short_failed[video_id] = time.time()
    return reply


def _resolve_full(video_id, slow):
    resolvers = {
        "innerpy": _resolve_innerpy,
        "ytdlp": _resolve_ytdlp,
        "frontends": _resolve_frontends,
    }
    errors = []
    for engine in appsettings.get()["engineOrder"]:
        if slow and engine == "innerpy":
            continue
        reply = resolvers[engine](video_id)
        if "url" in reply:
            return reply
        errors.append(reply.get("error", "unknown error")[:200])
    return {"error": " | ".join(errors)}


def _short_known_bad(video_id):
    failed_at = _short_failed.get(video_id)
    if failed_at is None:
        return False
    if time.time() - failed_at < SHORT_FAILURE_TTL:
        return True
    del _short_failed[video_id]
    return False


def resolve(video_id, slow=False, short=False):
    if slow:
        _url_cache.pop(video_id, None)
    cached = _cache_get(video_id)
    if cached:
        _log("resolve served from cache")
        return cached
    if short and not slow and _short_known_bad(video_id):
        return {"error": "This Short could not be played"}
    with _inflight_lock:
        event = _inflight.get(video_id)
        owner = event is None
        if owner:
            event = threading.Event()
            _inflight[video_id] = event
    if not owner:
        event.wait(40)
        cached = _cache_get(video_id)
        if cached:
            return cached
    try:
        reply = _resolve_short(video_id, bool(slow)) if short else _resolve_full(video_id, bool(slow))
        if "url" in reply:
            _cache_put(video_id, reply)
        return reply
    finally:
        if owner:
            with _inflight_lock:
                _inflight.pop(video_id, None)
            event.set()


def prefetch(video_id, short=False):
    if _cache_get(video_id) or video_id in _inflight or (short and _short_known_bad(video_id)):
        return {"started": False}
    threading.Thread(target=resolve, args=(video_id, False, bool(short)), daemon=True).start()
    return {"started": True}


SHORT_FALLBACK_QUERIES = ("#shorts", "funny #shorts", "satisfying #shorts")


def _short_queries():
    interests = userdata.profile_get()["interests"]
    base = userdata.for_you_queries(userdata.preferences(), interests)
    queries = []
    for text in base:
        text = text.replace(" videos", "").replace("popular", "").strip()
        if text:
            queries.append("%s #shorts" % text)
    for fallback in SHORT_FALLBACK_QUERIES:
        if len(queries) >= 3:
            break
        if fallback not in queries:
            queries.append(fallback)
    return queries[:3]


def _rank_shorts(items):
    disliked = userdata.disliked_ids()
    kept = [item for item in _unique_videos(items) if item["videoId"] not in disliked]
    return userdata.rank(kept, userdata.preferences(), False)


def shorts_feed():
    queries = _short_queries()
    cancel = _current_job()

    def load(text):
        if cancel.is_set():
            return None
        try:
            return source.shorts_page(text)
        except Exception as exc:
            _log("shorts query failed (%s): %s" % (text, exc))
            return None

    with ThreadPoolExecutor(max_workers=3) as pool:
        pages = list(pool.map(load, queries))
    if cancel.is_set():
        return {"cancelled": True}
    groups = [page["items"] for page in pages if page]
    first = next((page for page in pages if page), None)
    if first is None:
        return {"error": "Could not load Shorts. Check your connection and try again."}
    return {"items": _rank_shorts(_interleave(groups)), "next": first["next"]}


def shorts_more(token):
    try:
        page = source.shorts_more(token)
    except Exception as exc:
        return {"error": "Could not load more Shorts: %s" % exc}
    return {"items": _rank_shorts(page["items"]), "next": page["next"]}


def _channel_repo(channel):
    for identifier, _, repo in YTDLP_CHANNELS:
        if identifier == channel:
            return repo
    return YTDLP_CHANNELS[0][2]


def update_engine(channel=""):
    channel = channel or appsettings.get()["ytdlpChannel"]
    repo = _channel_repo(channel)
    try:
        request = urllib.request.Request(
            "https://api.github.com/repos/%s/releases/latest" % repo,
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
        url = "https://github.com/%s/releases/latest/download/yt-dlp" % repo
        request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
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
    _url_cache.clear()
    _load()
    return {"status": "updated", "version": engine_version()}


def remove_engine():
    global _load_error
    with _load_lock:
        _unload()
        _ytdlp_reset()
        _load_error = ""
        shutil.rmtree(_current_dir(), ignore_errors=True)
    _url_cache.clear()
    return {"ok": True}


def _ytdlp_reset():
    global _ytdlp, _resolver
    _ytdlp = None
    _resolver = None


def _fetch_json(url):
    request = urllib.request.Request(
        url, headers={"User-Agent": USER_AGENT, "Accept": "application/vnd.github+json"}
    )
    with urllib.request.urlopen(request, timeout=20) as response:
        return json.load(response)


def _download(url, destination):
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=90) as response, open(destination, "wb") as out:
        shutil.copyfileobj(response, out)


def _quickjs_dir():
    return os.path.join(_engine_dir, "quickjs")


def _quickjs_path():
    return os.path.join(_quickjs_dir(), "qjs")


def _quickjs_ready():
    path = _quickjs_path()
    return os.path.isfile(path) and os.access(path, os.X_OK)


def _quickjs_version():
    try:
        with open(os.path.join(_quickjs_dir(), "version"), encoding="utf-8") as handle:
            return handle.read().strip()
    except OSError:
        return ""


def device_arch():
    machine = platform.machine().lower()
    thirty_two_bit = struct.calcsize("P") == 4
    if machine in ("aarch64", "arm64"):
        return "armhf" if thirty_two_bit else "arm64"
    if machine.startswith("arm"):
        return "armhf"
    if machine in ("x86_64", "amd64"):
        return "amd64"
    return "arm64"


def _quickjs_arch():
    try:
        with open(os.path.join(_quickjs_dir(), "arch"), encoding="utf-8") as handle:
            return handle.read().strip()
    except OSError:
        return ""


def _quickjs_asset(assets, arch):
    tokens = ARCH_TOKENS.get(arch, ())
    matches = []
    for asset in assets:
        name = asset.get("name", "").lower()
        if "linux" not in name or not any(token in name for token in tokens):
            continue
        if any(marker in name for marker in SKIPPED_ASSET_MARKERS):
            continue
        matches.append((0 if name.startswith("qjs") else 1, len(name), asset))
    if not matches:
        return None
    return min(matches, key=lambda entry: (entry[0], entry[1]))[2]


def _extract_quickjs(archive, destination, asset_name):
    lower = asset_name.lower()
    if lower.endswith(".zip"):
        with zipfile.ZipFile(archive) as bundle:
            member = next((n for n in bundle.namelist() if os.path.basename(n) == "qjs"), None)
            if member is None:
                raise ValueError("The downloaded archive has no qjs binary")
            with bundle.open(member) as source, open(destination, "wb") as out:
                shutil.copyfileobj(source, out)
    elif lower.endswith((".tar.gz", ".tgz")):
        with tarfile.open(archive) as bundle:
            member = next((m for m in bundle.getmembers() if os.path.basename(m.name) == "qjs"), None)
            if member is None:
                raise ValueError("The downloaded archive has no qjs binary")
            with bundle.extractfile(member) as source, open(destination, "wb") as out:
                shutil.copyfileobj(source, out)
    else:
        shutil.copyfile(archive, destination)


def _check_quickjs(path):
    try:
        result = subprocess.run(
            [path, "-e", "console.log(1+1)"], capture_output=True, text=True, timeout=15
        )
    except Exception as exc:
        raise ValueError("QuickJS-NG was downloaded but cannot be executed here: %s" % exc)
    if result.returncode != 0 or result.stdout.strip() != "2":
        raise ValueError("QuickJS-NG failed its self-test (exit code %d)" % result.returncode)


def update_quickjs(arch="", release=""):
    settings = appsettings.get()
    arch = arch or settings["quickjsArch"] or device_arch()
    release = release or settings["quickjsRelease"]
    url = QUICKJS_RELEASE_API if release in ("", "latest") else QUICKJS_TAG_API % urllib.parse.quote(release)
    try:
        info = _fetch_json(url)
    except Exception as exc:
        return {"status": "error", "message": "Could not check for updates: %s" % exc}
    latest = info.get("tag_name", "")
    installed = _quickjs_version() if _quickjs_ready() else ""
    if installed and installed == latest and _quickjs_arch() == arch:
        return {"status": "up_to_date", "version": installed}
    asset = _quickjs_asset(info.get("assets", []), arch)
    if asset is None:
        return {
            "status": "error",
            "message": "No QuickJS-NG build found for %s in %s" % (arch, latest),
        }
    os.makedirs(_quickjs_dir(), exist_ok=True)
    archive = os.path.join(_quickjs_dir(), "download.tmp")
    candidate = os.path.join(_quickjs_dir(), "qjs.new")
    try:
        _download(asset["browser_download_url"], archive)
        _extract_quickjs(archive, candidate, asset["name"])
        os.chmod(candidate, 0o755)
        if arch == device_arch():
            _check_quickjs(candidate)
        os.replace(candidate, _quickjs_path())
        with open(os.path.join(_quickjs_dir(), "version"), "w", encoding="utf-8") as handle:
            handle.write(latest)
        with open(os.path.join(_quickjs_dir(), "arch"), "w", encoding="utf-8") as handle:
            handle.write(arch)
    except Exception as exc:
        if os.path.exists(candidate):
            os.remove(candidate)
        _log("quickjs update failed: %s" % exc)
        return {"status": "error", "message": str(exc)}
    finally:
        if os.path.exists(archive):
            os.remove(archive)
    _unload_resolver()
    _log("quickjs installed: %s (%s)" % (latest, asset["name"]))
    return {"status": "updated", "version": latest}


def _unload_resolver():
    global _resolver
    _resolver = None
    _url_cache.clear()


def remove_quickjs():
    shutil.rmtree(_quickjs_dir(), ignore_errors=True)
    _unload_resolver()
    return {"ok": True}


def quickjs_releases():
    options = [{"id": "latest", "label": "Latest release"}]
    try:
        for release in _fetch_json(QUICKJS_RELEASES_API):
            tag = release.get("tag_name")
            if tag:
                options.append({"id": tag, "label": tag})
    except Exception as exc:
        _log("could not list quickjs releases: %s" % exc)
    return {"releases": options}


def upgrade_options():
    settings = appsettings.get()
    return {
        "architectures": [{"id": key, "label": label} for key, label in ARCHITECTURES],
        "deviceArch": device_arch(),
        "ytdlpChannels": [{"id": key, "label": label} for key, label, _ in YTDLP_CHANNELS],
        "settings": settings,
    }


def _innerpy_dir():
    return os.path.join(_engine_dir, "innerpy")


def _innerpy_current():
    return os.path.join(_innerpy_dir(), "current")


def _innerpy_state_path():
    return os.path.join(_innerpy_dir(), "state.json")


def _innerpy_state():
    try:
        with open(_innerpy_state_path(), encoding="utf-8") as handle:
            state = json.load(handle)
    except (OSError, ValueError):
        return {}
    return state if isinstance(state, dict) else {}


def _innerpy_dir_version(path):
    version_file = os.path.join(path, "innerpy", "_version.py")
    try:
        with open(version_file, encoding="utf-8") as handle:
            return _parse_version(handle.read())
    except (OSError, ValueError):
        return ""


def innerpy_version():
    return _innerpy_dir_version(_innerpy_current())


def _extract_innerpy(archive, destination):
    """Extract only src/innerpy from a GitHub branch archive."""
    if os.path.isdir(destination):
        shutil.rmtree(destination)
    root = os.path.realpath(destination)
    with zipfile.ZipFile(archive) as bundle:
        if bundle.testzip() is not None:
            raise ValueError("Downloaded InnerPy archive is corrupted")
        for name in bundle.namelist():
            parts = name.split("/")
            if len(parts) < 4 or parts[1:3] != ["src", "innerpy"] or name.endswith("/"):
                continue
            relative = parts[2:]
            if any(part in ("", ".", "..") for part in relative):
                raise ValueError("Unsafe path in the InnerPy archive: %s" % name)
            target = os.path.realpath(os.path.join(root, *relative))
            if not target.startswith(root + os.sep):
                raise ValueError("Unsafe path in the InnerPy archive: %s" % name)
            os.makedirs(os.path.dirname(target), exist_ok=True)
            with bundle.open(name) as origin, open(target, "wb") as out:
                shutil.copyfileobj(origin, out)
    for required in ("__init__.py", "_version.py", "client.py"):
        if not os.path.isfile(os.path.join(root, "innerpy", required)):
            raise ValueError("The InnerPy archive is incomplete (missing %s)" % required)
    return _innerpy_dir_version(root)


def update_innerpy(branch=""):
    branch = branch or appsettings.get()["innerpyBranch"]
    if branch not in [identifier for identifier, _ in INNERPY_BRANCHES]:
        return {"status": "error", "message": "Unknown InnerPy branch: %s" % branch}
    try:
        latest = _fetch_json(INNERPY_COMMIT_API % urllib.parse.quote(branch))["sha"]
    except Exception as exc:
        return {"status": "error", "message": "Could not check for updates: %s" % exc}
    state = _innerpy_state()
    installed = innerpy_version()
    if installed and state.get("branch") == branch and state.get("commit") == latest:
        return {"status": "up_to_date", "version": installed}
    root = _innerpy_dir()
    os.makedirs(root, exist_ok=True)
    archive = os.path.join(root, "download.tmp")
    staging = os.path.join(root, "staging")
    previous = os.path.join(root, "previous")
    swapped = False
    try:
        _download(INNERPY_ARCHIVE_URL % latest, archive)
        version = _extract_innerpy(archive, staging)
        source.unload()
        shutil.rmtree(previous, ignore_errors=True)
        if os.path.isdir(_innerpy_current()):
            os.rename(_innerpy_current(), previous)
        os.rename(staging, _innerpy_current())
        swapped = True
        source.check()
    except Exception as exc:
        if swapped:
            shutil.rmtree(_innerpy_current(), ignore_errors=True)
            if os.path.isdir(previous):
                os.rename(previous, _innerpy_current())
        elif not os.path.isdir(_innerpy_current()) and os.path.isdir(previous):
            os.rename(previous, _innerpy_current())
        shutil.rmtree(staging, ignore_errors=True)
        source.unload()
        _log("InnerPy update failed: %s" % exc)
        return {"status": "error", "message": "Update failed: %s" % exc}
    finally:
        if os.path.exists(archive):
            os.remove(archive)
    shutil.rmtree(previous, ignore_errors=True)
    with open(_innerpy_state_path(), "w", encoding="utf-8") as handle:
        json.dump({"branch": branch, "commit": latest}, handle)
    _url_cache.clear()
    _fast["failures"] = 0
    _fast["paused_until"] = 0.0
    _short_failed.clear()
    _log("InnerPy installed: %s (%s, %s)" % (version, branch, latest[:7]))
    return {"status": "updated", "version": version}


def remove_innerpy():
    source.unload()
    shutil.rmtree(_innerpy_dir(), ignore_errors=True)
    _url_cache.clear()
    return {"ok": True}


def components_info():
    innerpy = innerpy_version()
    ytdlp = engine_version()
    quickjs = _quickjs_version() if _quickjs_ready() else ""
    missing = []
    if not innerpy:
        missing.append("InnerPy")
    if not ytdlp:
        missing.append("yt-dlp")
    if not quickjs:
        missing.append("QuickJS-NG")
    return {
        "innerpy": innerpy,
        "innerpyBranch": _innerpy_state().get("branch", ""),
        "ytdlp": ytdlp,
        "quickjs": quickjs,
        "missing": missing,
        "error": _load_error,
    }


def install_missing():
    missing = components_info()["missing"]
    problems = []
    if "InnerPy" in missing:
        reply = update_innerpy()
        if reply["status"] == "error":
            problems.append("InnerPy: %s" % reply["message"])
    if "yt-dlp" in missing:
        reply = update_engine()
        if reply["status"] == "error":
            problems.append("yt-dlp: %s" % reply["message"])
    if "QuickJS-NG" in missing:
        reply = update_quickjs(device_arch())
        if reply["status"] == "error":
            problems.append("QuickJS-NG: %s" % reply["message"])
    return {"ok": not problems, "message": " | ".join(problems)}


def search(query, kind="video"):
    started = time.time()
    try:
        result = source.search_page(query, kind)
    except Exception as exc:
        _log("search failed after %.1fs: %s" % (time.time() - started, exc))
        return {"error": "Search failed: %s" % exc}
    _log("search returned %d items in %.1fs" % (len(result["items"]), time.time() - started))
    return result


def search_more(token, kind="video"):
    try:
        return source.search_more(token, kind)
    except Exception as exc:
        return {"error": "Could not load more results: %s" % exc}


def _unique_videos(items):
    seen = set()
    unique = []
    for item in items:
        if item["videoId"] not in seen:
            seen.add(item["videoId"])
            unique.append(item)
    return unique


def _personalize(items, scoped):
    disliked = userdata.disliked_ids()
    kept = [item for item in _unique_videos(items) if item["videoId"] not in disliked]
    return userdata.rank(kept, userdata.preferences(), scoped)


def _interleave(groups):
    merged = []
    longest = max((len(group) for group in groups), default=0)
    for index in range(longest):
        for group in groups:
            if index < len(group):
                merged.append(group[index])
    return merged


def feed(query):
    started = time.time()
    scoped = bool(query)
    if scoped:
        queries = [query]
    else:
        queries = userdata.for_you_queries(
            userdata.preferences(), userdata.profile_get()["interests"]
        )

    cancel = _current_job()

    def load(text):
        if cancel.is_set():
            return None
        try:
            return source.search_page(text)
        except Exception as exc:
            _log("feed query failed (%s): %s" % (text, exc))
            return None

    with ThreadPoolExecutor(max_workers=3) as pool:
        pages = list(pool.map(load, queries))
    if cancel.is_set():
        return {"cancelled": True}
    first = next((page for page in pages if page), None)
    if first is None:
        return {"error": "Could not load videos. Check your connection and try again."}
    groups = [page["items"] for page in pages if page]
    items = groups[0] if scoped else _interleave(groups)
    ranked = _personalize(items, scoped)
    _log("feed %s returned %d items in %.1fs" % (queries, len(ranked), time.time() - started))
    return {"items": ranked, "next": first["next"]}


def feed_more(token, scoped=False):
    try:
        page = source.search_more(token)
    except Exception as exc:
        return {"error": "Could not load more videos: %s" % exc}
    return {"items": _personalize(page["items"], bool(scoped)), "next": page["next"]}


def _clock(seconds):
    total = int(seconds or 0)
    hours, rest = divmod(total, 3600)
    minutes, secs = divmod(rest, 60)
    if hours:
        return "%d:%02d:%02d" % (hours, minutes, secs)
    return "%d:%02d" % (minutes, secs)


def _compact(number):
    number = int(number or 0)
    for limit, suffix in ((1000000000, "B"), (1000000, "M"), (1000, "K")):
        if number >= limit:
            value = number / float(limit)
            return ("%.1f" % value).rstrip("0").rstrip(".") + suffix
    return str(number)


def _flat_item(entry, info):
    views = entry.get("view_count")
    return models.video_item(
        entry["id"],
        title=entry.get("title") or "",
        channel=info.get("name") or entry.get("channel") or entry.get("uploader") or "",
        channel_id=info.get("channelId", ""),
        avatar=info.get("avatar", ""),
        duration=_clock(entry["duration"]) if entry.get("duration") else "",
        meta="%s views" % _compact(views) if views else "",
    )


def _channel_uploads(channel_id, offset, info):
    if not channel_id.startswith("UC") or not _ensure_loaded():
        return {"items": [], "next": ""}
    entries = []
    for prefix in UPLOAD_PLAYLISTS:
        options = _ydl_options(STREAM_FORMAT)
        options.update({
            "extract_flat": "in_playlist",
            "noplaylist": False,
            "playlist_items": "%d-%d" % (offset + 1, offset + CHANNEL_PAGE),
        })
        try:
            with _ytdlp.YoutubeDL(options) as ydl:
                data = ydl.extract_info(
                    "https://www.youtube.com/playlist?list=" + prefix + channel_id[2:], download=False
                )
        except Exception as exc:
            _log("uploads page failed (%s): %s" % (prefix, exc))
            continue
        entries = [entry for entry in (data.get("entries") or []) if entry and entry.get("id")]
        if entries:
            break
    items = [_flat_item(entry, info) for entry in entries]
    following = "ytdlp:%d" % (offset + len(entries)) if len(entries) >= CHANNEL_PAGE else ""
    return {"items": items, "next": following}


def channel(channel_id):
    try:
        result = source.channel(channel_id)
    except Exception as exc:
        return {"error": "Could not load the channel: %s" % exc}
    if not result["next"]:
        result["next"] = "ytdlp:%d" % len(result["items"])
    return result


def channel_more(channel_id, token, name, avatar):
    info = {"channelId": channel_id, "name": name, "avatar": avatar}
    try:
        if token.startswith("ytdlp:"):
            return _channel_uploads(channel_id, int(token[6:]), info)
        return source.channel_more(channel_id, token, info)
    except Exception as exc:
        return {"error": "Could not load more videos: %s" % exc}


def _subscription_page():
    with _subscriptions_lock:
        pool = _subscriptions["pool"]
        start = _subscriptions["offset"]
        page = pool[start:start + SUBSCRIPTIONS_PAGE]
        _subscriptions["offset"] = start + len(page)
        return page


def _subscriptions_exhausted():
    with _subscriptions_lock:
        pending = _subscriptions["offset"] < len(_subscriptions["pool"])
        streams = _subscriptions["streams"]
        return not pending and all(stream["done"] for stream in streams.values())


def subscriptions_feed():
    channels = userdata.subscriptions()
    with _subscriptions_lock:
        _subscriptions.update({"pool": [], "seen": set(), "offset": 0, "streams": {}})
    if not channels:
        return {"items": [], "channels": [], "more": False}

    cancel = _current_job()

    def load(entry):
        if cancel.is_set():
            return []
        try:
            return source.rss_videos(entry["channelId"], entry)
        except Exception as exc:
            _log("feed for %s failed: %s" % (entry["channelId"], exc))
            return []

    with ThreadPoolExecutor(max_workers=6) as pool:
        groups = list(pool.map(load, channels))
    items = [item for group in groups for item in group]
    items.sort(key=lambda item: item["published"], reverse=True)
    with _subscriptions_lock:
        if cancel.is_set():
            return {"cancelled": True}
        for item in items:
            if item["videoId"] not in _subscriptions["seen"]:
                _subscriptions["seen"].add(item["videoId"])
                _subscriptions["pool"].append(item)
        _subscriptions["streams"] = {
            entry["channelId"]: {"info": entry, "token": "", "started": False, "done": False}
            for entry in channels
        }
    return {"items": _subscription_page(), "channels": channels, "more": not _subscriptions_exhausted()}


def _deep_page(channel_id, stream):
    info = stream["info"]
    try:
        if not stream["started"]:
            result = source.channel(channel_id)
        elif stream["token"]:
            result = source.channel_more(channel_id, stream["token"], info)
        else:
            return None
    except Exception as exc:
        _log("deeper feed for %s failed: %s" % (channel_id, exc))
        return None
    return result


def subscriptions_more():
    with _subscriptions_lock:
        has_pending = _subscriptions["offset"] < len(_subscriptions["pool"])
    if not has_pending:
        with _subscriptions_lock:
            active = [(key, stream) for key, stream in _subscriptions["streams"].items() if not stream["done"]]
        cancel = _current_job()
        with ThreadPoolExecutor(max_workers=6) as pool:
            results = list(pool.map(
                lambda pair: None if cancel.is_set() else _deep_page(pair[0], pair[1]), active
            ))
        groups = []
        with _subscriptions_lock:
            if cancel.is_set():
                return {"cancelled": True}
            for (key, stream), result in zip(active, results):
                if result is None:
                    stream["done"] = True
                    continue
                stream["started"] = True
                stream["token"] = result.get("next", "")
                if not stream["token"]:
                    stream["done"] = True
                fresh = [item for item in result["items"] if item["videoId"] not in _subscriptions["seen"]]
                for item in fresh:
                    _subscriptions["seen"].add(item["videoId"])
                groups.append(fresh)
            _subscriptions["pool"].extend(_interleave(groups))
    if _current_job().is_set():
        return {"cancelled": True}
    return {"items": _subscription_page(), "more": not _subscriptions_exhausted()}


def library_state(video_id, channel_id):
    path = userdata.download_path(video_id) if video_id else ""
    return {
        "rating": userdata.rating(video_id) if video_id else 0,
        "subscribed": userdata.is_subscribed(channel_id) if channel_id else False,
        "downloaded": bool(path),
        "position": userdata.progress_position(video_id) if video_id else 0,
    }


def _current_job():
    return getattr(_job_context, "event", None) or threading.Event()


def _run_job(job_id, handler, args, event):
    _job_context.event = event
    try:
        reply = handler(*args)
    except Exception as exc:
        _log("job %s failed: %s" % (job_id, exc))
        reply = {"error": str(exc)}
    finally:
        with _jobs_lock:
            _jobs.pop(job_id, None)
    if not event.is_set() and pyotherside is not None:
        pyotherside.send("job", job_id, reply)


def start_job(job_id, method, args=None):
    handler = _ASYNC_METHODS.get(method)
    if handler is None:
        return {"started": False}
    event = threading.Event()
    with _jobs_lock:
        _jobs[job_id] = event
    threading.Thread(
        target=_run_job, args=(job_id, handler, list(args or []), event), daemon=True
    ).start()
    return {"started": True}


def cancel_job(job_id):
    with _jobs_lock:
        event = _jobs.get(job_id)
    if event is not None:
        event.set()
    return {"cancelled": event is not None}


def _settings_reply(settings):
    settings["deviceArch"] = device_arch()
    settings["settingsLocked"] = lock.enabled()
    return settings


def settings_get():
    return _settings_reply(appsettings.get())


def settings_set(key, value):
    return _settings_reply(appsettings.set_value(key, value))


def lock_verify(password):
    return {"ok": lock.verify(password)}


def lock_set(current, password):
    error = lock.set_password(current, password)
    return {"error": error} if error else {"ok": True}


def lock_clear(current):
    error = lock.clear(current)
    return {"error": error} if error else {"ok": True}


def open_url(text):
    parsed = urls.parse(text)
    if not parsed:
        return {"type": "none"}
    if parsed["type"] == "video":
        return {"type": "video", "videoId": parsed["id"], "short": bool(parsed.get("short"))}
    if parsed["type"] == "channel":
        return {"type": "channel", "channel": {"channelId": parsed["id"], "name": "", "avatar": ""}}
    try:
        channel_id = source.resolve_channel(parsed["url"])
    except Exception as exc:
        return {"error": "Could not open the channel: %s" % exc}
    return {"type": "channel", "channel": {"channelId": channel_id, "name": "", "avatar": ""}}


def video_info(video_id):
    try:
        return {"video": source.video_details(video_id)}
    except Exception as exc:
        return {"error": str(exc)}


def history_add(video_id, meta):
    userdata.history_add(video_id, meta)
    return {"ok": True}


def history_list():
    return {"items": userdata.history_items()}


def history_remove(video_id):
    userdata.history_remove(video_id)
    return {"ok": True}


def progress_save(video_id, position, duration, meta):
    userdata.progress_save(video_id, position, duration, meta)
    return {"ok": True}


def progress_clear(video_id):
    userdata.progress_clear(video_id)
    return {"ok": True}


def continue_list():
    return {"items": userdata.continue_items()}


def playlists_list(video_id=""):
    return {"items": userdata.playlists_list(video_id)}


def playlist_create(name):
    return {"playlistId": userdata.playlist_create(name)}


def playlist_rename(playlist_id, name):
    return {"name": userdata.playlist_rename(playlist_id, name)}


def playlist_delete(playlist_id):
    userdata.playlist_delete(playlist_id)
    return {"ok": True}


def playlist_toggle(playlist_id, video_id, meta):
    return {"contains": userdata.playlist_toggle(playlist_id, video_id, meta)}


def playlist_remove(playlist_id, video_id):
    userdata.playlist_remove(playlist_id, video_id)
    return {"ok": True}


def playlist_items(playlist_id):
    return userdata.playlist_items(playlist_id)


def rate(video_id, value, meta):
    return {"rating": userdata.rate(video_id, value, meta)}


def toggle_subscription(channel_id, name, avatar):
    return {"subscribed": userdata.toggle_subscription(channel_id, name, avatar)}


def likes_list():
    return {"items": userdata.likes_items()}


def profile_get():
    return userdata.profile_get()


def profile_save(username, avatar_url, interests):
    return userdata.profile_save(username, avatar_url, interests)


def downloads_list():
    return {"items": userdata.downloads_items()}


def download_delete(video_id):
    userdata.downloads_remove(video_id)
    return {"ok": True}


def _emit(video_id, state, percent=0.0, message=""):
    if pyotherside is not None:
        pyotherside.send("download", video_id, state, float(percent), message)


def _save_thumbnail(video_id):
    name = "%s.jpg" % video_id
    try:
        _download(
            "https://i.ytimg.com/vi/%s/mqdefault.jpg" % video_id,
            os.path.join(userdata.downloads_dir(), name),
        )
        return name
    except Exception:
        return ""


def _normalize_audio(path):
    try:
        with open(path, "rb") as handle:
            head = handle.read(12)
    except OSError:
        return path
    if head[:1] == b"G" and head[4:8] not in (b"ftyp", b"styp", b"moof"):
        renamed = os.path.splitext(path)[0] + ".ts"
        os.replace(path, renamed)
        return renamed
    return path


def _download_file(video_id, video_format, hook):
    options = _ydl_options(video_format)
    options.update({
        "outtmpl": os.path.join(userdata.downloads_dir(), video_id + ".%(ext)s"),
        "progress_hooks": [hook],
        "noprogress": True,
        "overwrites": True,
        "fixup": "never",
    })
    with _ytdlp.YoutubeDL(options) as ydl:
        info = ydl.extract_info("https://www.youtube.com/watch?v=" + video_id, download=True)
        path = ydl.prepare_filename(info)
    if not os.path.isfile(path):
        raise ValueError("The downloaded file was not found")
    return path, info


def _audio_from_source(video_id, hook):
    path, _ = _download_file(video_id, AUDIO_SOURCE_FORMAT, hook)
    _emit(video_id, "downloading", 99.0)
    base = os.path.join(userdata.downloads_dir(), video_id)
    try:
        return audio.extract(path, base)
    except audio.AudioError as exc:
        raise ValueError("Could not extract the audio from this video: %s" % exc)
    finally:
        if os.path.exists(path):
            os.remove(path)


def _download_audio(video_id, hook):
    try:
        path, _ = _download_file(video_id, AUDIO_FORMAT, hook)
        return _normalize_audio(path)
    except Exception as exc:
        if "Requested format is not available" not in str(exc):
            raise
    _log("no audio-only format for %s, extracting the audio from a video stream" % video_id)
    return _audio_from_source(video_id, hook)


def _download_worker(video_id, meta, height, kind):
    limit = height if height > 0 else 720
    video_format = ""
    if kind != "audio":
        video_format = (
            "best[protocol^=http][height<=%d][vcodec!=none][acodec!=none]"
            "/best[height<=%d][vcodec!=none][acodec!=none]"
            "/best[vcodec!=none][acodec!=none]"
        ) % (limit, limit)
    last = {"percent": -1}

    def hook(data):
        if data.get("status") != "downloading":
            return
        total = data.get("total_bytes") or data.get("total_bytes_estimate")
        done = data.get("downloaded_bytes")
        if total and done:
            percent = 100.0 * done / total
        elif data.get("fragment_count"):
            percent = 100.0 * (data.get("fragment_index") or 0) / data["fragment_count"]
        else:
            return
        percent = min(99.0, percent)
        if int(percent) != last["percent"]:
            last["percent"] = int(percent)
            _emit(video_id, "downloading", percent)

    try:
        _emit(video_id, "downloading", 0.0)
        if not _ensure_loaded():
            raise ValueError("The yt-dlp engine could not load: %s" % _load_error)
        if kind == "audio":
            path = _download_audio(video_id, hook)
            info = {}
        else:
            path, info = _download_file(video_id, video_format, hook)
        userdata.downloads_record(video_id, {
            "title": meta.get("title") or info.get("title") or "",
            "channel": meta.get("channel") or info.get("uploader") or "",
            "channelId": meta.get("channelId", ""),
            "channelAvatar": meta.get("channelAvatar", ""),
            "duration": meta.get("duration", ""),
            "file": os.path.basename(path),
            "kind": kind,
            "thumb": _save_thumbnail(video_id),
            "ts": int(time.time()),
        })
        _emit(video_id, "done", 100.0)
    except Exception as exc:
        _log("download failed for %s: %s" % (video_id, exc))
        _emit(video_id, "error", 0.0, str(exc))
    finally:
        _active_downloads.discard(video_id)


def download_start(video_id, meta, height, kind="video"):
    if video_id in _active_downloads:
        return {"started": False}
    _active_downloads.add(video_id)
    kind = "audio" if kind == "audio" else "video"
    threading.Thread(
        target=_download_worker, args=(video_id, dict(meta), int(height or 0), kind), daemon=True
    ).start()
    return {"started": True}


def _emit_export(ok, value):
    if pyotherside is not None:
        pyotherside.send("export", bool(ok), value)


def _export_worker():
    with _export_lock:
        try:
            base = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
            path = userdata.export_zip(os.path.join(base, APP_ID, "export"))
            _emit_export(True, path)
        except Exception as exc:
            _log("export failed: %s" % exc)
            _emit_export(False, "Export failed: %s" % exc)


def export_start():
    if _export_lock.locked():
        return {"started": False}
    threading.Thread(target=_export_worker, daemon=True).start()
    return {"started": True}


def import_data(url):
    source = urllib.parse.unquote(url[7:] if url.startswith("file://") else url)
    try:
        profile = userdata.import_zip(source)
    except Exception as exc:
        _log("import failed: %s" % exc)
        return {"ok": False, "message": "Import failed: %s" % exc}
    return {"ok": True, "profile": profile}


def reset_data():
    return userdata.reset()


_ASYNC_METHODS = {
    "search": search,
    "search_more": search_more,
    "feed": feed,
    "feed_more": feed_more,
    "channel": channel,
    "channel_more": channel_more,
    "subscriptions_feed": subscriptions_feed,
    "subscriptions_more": subscriptions_more,
    "shorts_feed": shorts_feed,
    "shorts_more": shorts_more,
    "video_info": video_info,
    "lock_verify": lock_verify,
    "lock_set": lock_set,
    "lock_clear": lock_clear,
    "open_url": open_url,
    "resolve": resolve,
}
