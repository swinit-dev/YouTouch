0.3.0 (2026-12-04)
New features
- Support for ARM64, ARMHF and AMD64 (the AMD64 click package runs on Lomiri desktops)
- Default video quality in Settings (falls back to Auto for a single video when the quality is not available)
- Open YouTube video and channel links from the search bar, with a paste button (optional, off by default)
- Receive YouTube links from other apps through the system share menu
- Share button in the Player: copy the link or share it with another app
- Optional "Disable feed" switch in Settings, for a search-only Home
- Repeat switch in the Player settings
- Download as video or audio, chosen in a popup
- Local playlists, saved on your device
- Watch history, removable with a swipe
- Continue watching: every video resumes exactly where you stopped
- Local media: downloaded videos are identified in the Player and keep their own quality
- Desktop improvements: keyboard shortcuts, wide layouts and responsive resizing
- Settings and About buttons moved to the top toolbar
- New About page with version, description, Source Code button and credits
- Upgrade options: choose the yt-dlp branch (Stable, Nightly or Master), the QuickJS-NG architecture and release, and remove either component
- CONTRIBUTING.md with ways to help the project

Bug fixes
- The screen now stays on only while a video is actually playing
- Playback speed is applied correctly. If your system media player does not support it, the app now says so instead of pretending
- Endless scrolling now works in channel pages and Subscriptions
- Categories like Cooking no longer show content from your recent likes. Only "For you" uses your whole like and dislike history
- Faster video loading: persistent yt-dlp cache, engine preloaded on startup and recently opened videos reopen instantly

0.2.1 (2026-12-03)
- Removed custom icons (using now the native Lomiri icons)
- Updated framework to 24.04-1.x

No bug fixes or new features here. The bug fixes and new features will be in 0.3.0 release.

0.2.0 (2026-12-02)
- Bottom navigation bar: Home, Subscriptions, Downloads and Me
- Home page with a "For you" mix, re-ranked by your local likes and dislikes
- Endless scrolling in search, home and channel lists
- Channel search and channel pages with a Subscribe button
- Subscriptions tab with the latest videos from your channels
- Local account with username, picture and interests, stored only on your device and never sent to YouTube
- Likes and dislikes, saved locally
- Offline downloads, listed in the Downloads tab
- Player: channel icon, Subscribe, Like, Dislike and Download buttons, quality and speed settings
- Player page now scrolls, so rotating the phone no longer breaks the layout
- Settings: export, import and reset your data, plus an Info page

0.1.0 (2026-12-01)
- Home page with category browsing (Music, Gaming, News, Technology, Sports, Science, Cooking, Podcasts)
- Fast search, opened from the magnifier icon in the header
- Video player with a draggable seek bar, double-tap to skip 10 seconds and a fullscreen mode
- No Google account and no API key required
- Updatable engine: upgrade yt-dlp and QuickJS-NG from the Settings page, without waiting for an app update
