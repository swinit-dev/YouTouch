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

> [!WARNING]
> YouTouch requires Ubuntu Touch 24.04 (Noble)!
>
> Although the package uses the 20.04 SDK framework, it will NOT work on Ubuntu Touch 20.04 (Focal) because yt-dlp requires Python 3.10+ (Focal only includes Python 3.8).

- App ID: `yt.swinit-dev`
- Version: `0.2.0`
- Framework: `ubuntu-sdk-20.04`

## Features

- Home page with a "For you" mix and category browsing (Music, Gaming, News, Technology, Sports, Science, Cooking, Podcasts), re-ranked by your local likes and dislikes
- Fast search for videos and channels, opened from the magnifier icon in the header, with endless scrolling
- Channel pages with subscribe, and a Subscriptions tab with the latest videos from your channels
- Video player with a draggable seek bar, double-tap to skip 10 seconds, fullscreen, quality and speed settings, like, dislike and download
- Offline downloads, listed in the Downloads tab
- Local account: username, picture and interests, stored only on your device
- Export, import and reset of your local data from Settings
- No Google account and no API key required
- Updatable engine: upgrade yt-dlp and QuickJS-NG from the Settings page, without waiting for an app update

## How it works

- Search and category listings use YouTube's public web endpoints, so they do not need yt-dlp.
- Playback links are resolved by [yt-dlp](https://github.com/yt-dlp/yt-dlp), which uses [QuickJS-NG](https://github.com/quickjs-ng/quickjs) as its JavaScript runtime.
- Video is played with the system media player (media-hub).
- The QML interface talks to the Python backend through PyOtherSide.

### First launch

yt-dlp and QuickJS-NG are not part of the app. When one of them is missing, a "Missing components!" dialog offers to download only what is missing. If you choose "Not now", the dialog appears again the next time the app starts.

Both components can be upgraded at any time from Settings.

### Where data is stored

| What | Location |
| --- | --- |
| yt-dlp | `~/.local/share/yt.swinit-dev/engine/current/` |
| QuickJS-NG | `~/.local/share/yt.swinit-dev/engine/quickjs/` |
| Profile, likes, dislikes, subscriptions | `~/.local/share/yt.swinit-dev/user/` |
| Downloaded videos | `~/.local/share/yt.swinit-dev/user/Downloads/` |

Deleting `~/.local/share/yt.swinit-dev/engine` resets the app to its first-launch state.

## Privacy

YouTouch has no YouTube accounts, no analytics and no telemetry. The local account, likes, dislikes, subscriptions and downloads never leave your device and are not sent to YouTube. It talks to these hosts:

- `youtube.com`, `googlevideo.com` and `i.ytimg.com` for search, streams and thumbnails
- `api.github.com` and `github.com` to download and upgrade yt-dlp and QuickJS-NG
- Public Piped and Invidious instances, only as a last-resort fallback when yt-dlp cannot resolve a video

## Known limitations

- YouTube changes its protections often. If a video stops playing, upgrade yt-dlp and QuickJS-NG from Settings first.
- Some videos may fail to resolve (restricted, region-locked, or affected by YouTube changes).
- Background audio and watch history are not implemented yet.
- Available video qualities depend on what YouTube offers without a login; some videos only have one.

## Building

Requirements: [Clickable](https://clickable-ut.dev/) and Docker.

```
clickable build --arch arm64
clickable install
clickable log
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
├── clickable.yaml
├── manifest.json.in
├── yt.swinit-dev.apparmor
├── yt.swinit-dev.desktop
├── assets/
│   ├── logo.svg
│   └── icons/
├── qml/
│   ├── Main.qml
│   ├── components/
│   └── pages/
└── src/
    ├── backend.py
    ├── frontends.py
    ├── innertube.py
    ├── models.py
    ├── userdata.py
    └── vendor/
```

## Disclaimer

YouTouch is an independent project and is not affiliated with, endorsed by or sponsored by YouTube or Google. You are responsible for using it in accordance with the terms of the services it accesses.

## Credits

- [yt-dlp](https://github.com/yt-dlp/yt-dlp)
- [QuickJS-NG](https://github.com/quickjs-ng/quickjs)
- [PyOtherSide](https://github.com/thp/pyotherside)
- [Clickable](https://clickable-ut.dev/)
- [Lomiri](https://lomiri.com/) and the UBports community

## License

See the [LICENSE](/LICENSE) file.
