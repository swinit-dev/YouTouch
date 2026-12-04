# Contributing to YouTouch

Thank you for helping to make YouTouch better. There are three ways to contribute, and all of them are welcome.

## Bug Hunters

You find bugs and report them.

- Open an issue on [GitHub Issues](https://github.com/swinit-dev/YouTouch/issues), or leave a review on the OpenStore.
- Say which YouTouch version, Ubuntu Touch version and device (or desktop) you use.
- Explain what you did, what you expected and what happened instead.
- If a video does not play, try upgrading yt-dlp and QuickJS-NG from Settings first, and mention the result.
- Logs help a lot. On a device, run `clickable log`.

## Improvement Guys

You suggest improvements and new ideas.

- Open an issue on [GitHub Issues](https://github.com/swinit-dev/YouTouch/issues), or leave a review on the OpenStore.
- Describe the problem you want to solve, not only the solution you imagine.
- Check the existing issues first to avoid duplicates.

## Community Coders

You write code and open pull requests.

- Fork the repository and create your branch from `dev`.
- Open your pull request against the `dev` branch. Pull requests to `main` are not accepted, because `main` only receives merges from `dev`.
- Keep the code clean, without comments, and write everything in English: code, program messages, error messages and commit messages.
- Keep the app as Lomiri as possible: use Lomiri components and existing icons from the theme instead of inventing new ones.
- Test on a device or with `clickable desktop` before submitting.
- Keep each pull request focused on one change.

## Building

```
clickable build --arch arm64
clickable install
clickable log
```

Other architectures: `clickable build --arch armhf` and `clickable build --arch amd64`.
