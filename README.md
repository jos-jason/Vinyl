# Vinyl

A minimal music player built around a spinning record. It plays your own music files and music from your own [Navidrome](https://www.navidrome.org) server.

<p>
  <img src="docs/now-playing.png" width="300" alt="Now Playing: a spinning record with a ceramic tonearm and watercolor buttons">
  &nbsp;&nbsp;
  <img src="docs/library.png" width="300" alt="Library: playlists, favorites, artists, albums, songs and downloads">
</p>

## Features

- **The record.** It turns while music plays, and the tonearm tracks the song. Drag the arm to seek.
- **Library.** Playlists, Favorites, Artists, Albums, Songs, Downloaded and Recently Added, plus search.
- **Your files.** Import files or folders. Tags and cover art are read from mp3, m4a, mp4 and FLAC; other audio formats go by file name.
- **Navidrome.** Sign in, sync your library, stream, and download songs or whole albums to keep on the phone.
- **Queue.** Shuffle, repeat, Up Next, and notification and lock screen controls.
- **Two looks.** Black & white, or cream & teal with hand-drawn ceramic and watercolor art. Both have light and dark.

## Status

Android comes first, and there is no downloadable release yet. The Linux, macOS and iOS project folders are in the repo but those platforms are untested.

Still to come:

- Syncing playlists and favorites back to Navidrome
- Play counts (scrobbling)
- Testing against a real Navidrome server (so far it has been run against a stand-in)

## Building

You need [Flutter](https://docs.flutter.dev/get-started) and the Android SDK.

```bash
flutter pub get
```

```bash
flutter run
```

For a release APK for 64-bit ARM phones:

```bash
flutter build apk --release --target-platform android-arm64
```

To sign it with your own key, add `android/key.properties` with `storeFile`, `storePassword`, `keyAlias` and `keyPassword`. Without that file the build uses the debug key.

Tests:

```bash
tool/test.sh
```

## Layout

| Folder | Contents |
|---|---|
| `lib/ui` | Screens, themes, the turntable |
| `lib/playback` | Queue and audio handling |
| `lib/navidrome` | Subsonic API client, sync, downloads |
| `lib/library`, `lib/media` | Import and tag reading |
| `lib/data` | Database (drift) |
| `assets/ceramic` | Watercolor art, cut with `tool/cut_ceramic.swift` |

The plan and build notes are in [PLAN.md](PLAN.md).

## Credits

The cream & teal look uses the [Nunito](third_party/Nunito-OFL.txt) font (SIL Open Font License).
