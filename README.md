<p align="center">
  <img src="assets/logo.svg" width="128" alt="YouTouch">
</p>

<h1 align="center">YouTouch</h1>

<p align="center">
  The native YouTube app for Ubuntu Touch
</p>

---

<p align="center">
  <a href="https://open-store.io/app/yt.swinit-dev/">
    <img src="https://open-store.io/badges/en_US.svg" width="180" alt="Get it on OpenStore">
  </a>
</p>

---

- App ID: `yt.swinit-dev`
- Version: `0.5.0`
- Framework: `ubuntu-touch-24.04-1.x`

## Features

- Home page with a "For you" mix, built from all your likes and dislikes, and independent category browsing (Music, Gaming, News, Technology, Sports, Science, Cooking, Podcasts)
- Optional minimal mode: disable the feed and keep only the search bar
- Fast search for videos and channels with endless scrolling
- Optional YouTube links in the search bar (video and channel URLs), with a paste button
- Open YouTube links shared from other apps through the system share menu
- Channel pages with subscribe, and a Subscriptions tab with the latest videos from your channels, with endless scrolling
- Video player with a draggable seek bar, double-tap to skip 10 seconds, fullscreen, default and per-video quality, playback speed, repeat, like, dislike, playlists and share (copy link or system share menu)
- The screen stays on only while a video is actually playing
- Resume every video where you stopped, plus a Continue watching list
- Watch history, removable with a swipe
- Local playlists, kept on your device
- Offline downloads as video or audio (M4A, extracted without re-encoding), listed in Me > Downloads and played as Local media
- Miniplayer: leave the Player and the video keeps playing in a small window at the bottom right
- Background audio: playback continues with the screen off or the app in the background (depends on the system media service)
- Video description in the Player and in Shorts
- Optional: disable Shorts, and lock the Settings with a password
- Shorts tab with an endless vertical feed, personalized by your likes and dislikes, with Like, Dislike, Share and Subscribe controls
- Local account: username, picture and interests, stored only on your device
- Export, import and reset of your local data from Settings
- Desktop friendly: wide layouts, keyboard shortcuts and responsive resizing
- No Google account and no API key required
- Updatable components: update or remove InnerPy (Stable, Nightly or Dev), yt-dlp (Stable, Nightly or Master) and QuickJS-NG (any architecture and release) from the Settings page, or update all of them at once, without waiting for an app update
- Choose the order of the playback engines (yt-dlp, InnerPy, Piped / Invidious) in Settings
- Opens YouTube links from other apps (video, channel and youtu.be links; Shorts open in the Shorts tab) directly in YouTouch

## How it works

- Search, channels, Shorts and category listings use [InnerPy](https://github.com/InnerPy/InnerPy), an independent library for YouTube's InnerTube API that the app downloads and updates.
- Playback links are resolved by the engines you order in Settings. The default order is [yt-dlp](https://github.com/yt-dlp/yt-dlp) (which uses [QuickJS-NG](https://github.com/quickjs-ng/quickjs) as its JavaScript runtime, and starts resolving the moment you touch a video), then InnerPy, then public Piped and Invidious instances. When an engine fails, the next one is tried. Putting InnerPy first starts videos faster when it works, but a failure adds its waiting time before the next engine starts.
- InnerPy cannot decipher signatures, so videos that only offer separate video and audio streams, or ciphered ones, are resolved by the next engine.
- Shorts only use InnerPy, because yt-dlp is too slow for a swipe feed. Shorts that InnerPy cannot play are skipped automatically.
- Video is played with the system media player (media-hub).
- The QML interface talks to the Python backend through PyOtherSide.

### First launch

InnerPy, yt-dlp and QuickJS-NG are not part of the app. When any of them is missing, a "Missing components!" dialog offers to download only what is missing. If you choose "Not now", the dialog appears again the next time the app starts.

Both components can be upgraded at any time from Settings.

### Keyboard shortcuts

| Keys | Action |
| --- | --- |
| `Space` or `K` | Play or pause |
| `Left` and `Right` | Seek 5 seconds back or forward |
| `J` and `L` | Seek 10 seconds back or forward |
| `F` and `Esc` | Enter and leave fullscreen |
| `M` | Mute or unmute |
| `Ctrl+F` | Search |
| `Ctrl+1` to `Ctrl+4` | Switch tabs |
| `Ctrl+,` | Settings |
| `Alt+Left` | Go back |

### Where data is stored

| What | Location |
| --- | --- |
| InnerPy | `~/.local/share/yt.swinit-dev/engine/innerpy/current/` |
| yt-dlp | `~/.local/share/yt.swinit-dev/engine/current/` |
| QuickJS-NG | `~/.local/share/yt.swinit-dev/engine/quickjs/` |
| Profile, likes, dislikes, subscriptions, history, playlists, watch progress | `~/.local/share/yt.swinit-dev/user/` |
| App settings | `~/.local/share/yt.swinit-dev/settings.json` |
| yt-dlp cache | `~/.cache/yt.swinit-dev/yt-dlp/` |
| Downloaded videos | `~/.local/share/yt.swinit-dev/user/Downloads/` |

Deleting `~/.local/share/yt.swinit-dev/engine` resets the app to its first-launch state.

## Privacy

YouTouch has no YouTube accounts, no analytics and no telemetry. The local account, likes, dislikes, subscriptions and downloads never leave your device and are not sent to YouTube. It talks to these hosts:

- `youtube.com`, `googlevideo.com` and `i.ytimg.com` for search, streams and thumbnails
- `api.github.com` and `github.com` to download and update InnerPy, yt-dlp and QuickJS-NG
- Public Piped and Invidious instances, only as a fallback when the engines before them in your order cannot resolve a video

## Known limitations

- YouTube changes its protections often. If a video stops playing, use Update all in Settings first.
- Some Shorts cannot be played and are skipped, because only InnerPy resolves them.
- Some videos may fail to resolve (restricted, region-locked, or affected by YouTube changes).
- Background audio is not implemented yet.
- ARMHF builds are provided without testing on a physical device.
- Playback speed depends on media-hub support for `playbackRate` on your system image.
- Available video qualities depend on what YouTube offers without a login; some videos only have one.

## Building

Requirements: [Clickable](https://clickable-ut.dev/) and Docker.

```
clickable build --arch arm64
clickable install
clickable log
```

Supported architectures: `arm64`, `armhf` and `amd64` (a `.click` package for Lomiri desktops).

```
clickable build --arch armhf
clickable build --arch amd64
```

Other useful commands:

```
clickable desktop
clickable build --arch amd64
clickable review
```

The app can optionally embed a copy of yt-dlp by placing the official `yt-dlp` zipapp at `src/vendor/yt-dlp`. When it is absent, the app downloads yt-dlp on first launch instead.

## Project layout

```
.
├── CMakeLists.txt
├── CONTRIBUTING.md
├── clickable.yaml
├── manifest.json.in
├── yt.swinit-dev.apparmor
├── yt.swinit-dev.content-hub.json
├── yt.swinit-dev.desktop
├── assets/
│   ├── banner.svg
│   ├── play.svg
│   └── logo.svg
├── qml/
│   ├── Main.qml
│   ├── components/
│   └── pages/
└── src/
    ├── appsettings.py
    ├── audio.py
    ├── backend.py
    ├── frontends.py
    ├── source.py
    ├── models.py
    ├── urls.py
    ├── userdata.py
    └── vendor/
```

## Disclaimer

YouTouch is an independent project and is not affiliated with, endorsed by or sponsored by YouTube or Google. You are responsible for using it in accordance with the terms of the services it accesses.

## Credits

- [InnerPy](https://github.com/InnerPy/InnerPy)
- [yt-dlp](https://github.com/yt-dlp/yt-dlp)
- [QuickJS-NG](https://github.com/quickjs-ng/quickjs)
- [PyOtherSide](https://github.com/thp/pyotherside)
- [Clickable](https://clickable-ut.dev/)
- [Lomiri](https://lomiri.com/) and the UBports community

## License

See the [LICENSE](/LICENSE) file.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).
