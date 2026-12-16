# Vinyl plan

A minimal music player: a spinning record with a tonearm, simple controls under it, and an iOS Music-style library. Plays files on the device and music from my own Navidrome server.

## Decisions

| Topic | Decision |
|---|---|
| Framework | Flutter, in this repo (`App development/Vinyl`) |
| Platforms, in order | Android first (GrapheneOS phone, no Google services), then Linux and macOS, iOS and iPad (lower priority, still wanted) |
| Look | Two styles, switchable in Settings: **Black & white** (default; iOS system colors, as old Vinyl and Cassette) and **Cream & teal** (as Browser and Timer). Each has light and dark. Cream & teal gets richer UI later. All colors come from `VinylPalette` in `lib/ui/theme.dart`, never literals |
| Library | Like the iOS Music app: Playlists, Artists, Albums, Songs, Downloaded, Recently Added |
| Tabs | Library, Search, Settings, with a mini player above the tab bar that opens Now Playing |
| Tracks | One `Track` per song, with a local file, a Navidrome ID, or both. Play the local copy if there is one, else stream |
| Server | Navidrome through the Subsonic/OpenSubsonic API. Browse, search, stream, download, cover art, and write back playlists, favorites and play counts |
| Offline | The server's library index is cached locally, so browsing works offline |
| Local files | Copied into the app's library folder (no bookmarks). mp3, m4a/aac/alac, flac, wav, mp4 audio. Ogg/Opus later |
| Uploads | None. Navidrome reads a music folder and takes no uploads; files reach it by landing in that folder (Syncthing, SFTP, NAS) |
| Old Vinyl | Start clean. Reuse its record, label, tonearm, marquee and Up Next ideas; leave groups, shelf, bookmarks, sleeve tooling and `.vinyl` export |
| From Cassette | `just_audio` + `audio_service` + `audio_session`, drift, ID3 and MP4 parsers, resumable downloads, secure storage, Wi-Fi-only, fake-player tests, animation performance rules |

## Rules carried over from Cassette

- Keep the fast-changing playback clock out of the main state so the library doesn't rebuild twice a second.
- The record spins only while audio plays. Paint the grooves once, rotate a cached layer, stop the ticker when paused.
- Cache decoded cover art. Never write the whole library on every tick.

## Phases

1. **Spike.** Record and tonearm painter smooth at 60fps. One file of each format playing on Android. *The record, label, tonearm and demo Now Playing screen are built and work on the emulator; frame rate is not measured on a real phone, and audio formats are not tried yet.*
2. **Foundation.** Models, drift database, theme, tab shell. *The theme and shell are done.*
3. **Local library.** Import files and folders, read tags, browse Songs, Albums, Artists, play with mini player and Now Playing. *Built and checked on an Android emulator with a tagged FLAC album: import (files or folder), mp3/m4a/mp4/flac tags and covers, Songs/Albums/Artists/album pages, delete a song, play from any list, mini player, Now Playing with the record. Not yet: background playback and lock-screen controls (Phase 4), tags for wav/ogg/opus (they take the file name as the title), mp3/m4a files not tried on a device.*
4. **Queue engine.** Gapless, shuffle, repeat, Up Next, notification and lock screen controls, headphone buttons, resume position.
5. **Navidrome.** Sign-in, index sync, streaming, cover art, scrobbling, the unified library.
6. **Downloads.** Per song, album or playlist; resume; Wi-Fi-only; storage management; offline mode.
7. **Playlists and favorites.** Local playlists, server playlists with write-back, stars.
8. **Polish.** Search, color from art, richer cream & teal, release signing and a GitHub release for Android, then Linux, macOS, iOS.

## Notes

- Bundle ID `Babymechanical.vinyl`, different from the old Swift app's.
- `flutter test` fails when the project path contains an apostrophe; use `tool/test.sh`.
- Check whether the Navidrome version supports API keys; otherwise the password sits in secure storage.
- Reaching the server away from home needs Tailscale or a reverse proxy. Plain `http://` on a LAN needs a cleartext allowance on Android.
- Release signing for Android is not set up yet (builds use the debug key).


## Phase 5 status: Navidrome (done)
- Settings > Navidrome: address, user, password (password in the Android keystore); Connect checks the login, Sync now, Disconnect.
- Sync reads every song with `search3` (500 at a time), links songs already on the phone (same title/artist/album, length within 3 s) instead of duplicating, adds the rest as streamed songs (cloud icon), drops songs that left the server, fetches each album cover once.
- A song plays from its local file if there is one, else streams from the server. Not yet: downloading a streamed song to keep (Phase 6), offline handling, scrobbling, server playlists (Phase 7).
- Database is version 2 (`file` nullable, `remoteId`, `remoteArt`); upgrade from version 1 is tested.

## Phase 6 status: Downloads (done)
- Long-press a streamed song > Download; the album page has Download album / Download N songs. Two at a time, with a progress ring on the row; errors show in a snackbar.
- Files come from the server's `download` (the original file), are written as `.part` and renamed when complete, and keep their real extension.
- "Remove download" on a song that is also on the server deletes only the phone's copy; it stays as a streamed song.
- Library > Downloaded lists every song with a file on the device (imported or downloaded).
- Not yet: download whole artists or "keep everything" automatically, offline mode that hides streamed songs, storage used, cancel button.

## Phase 7 status: Playlists and favorites (done, on this device)
- Playlists (Library > Playlists): create, rename, delete; add songs from any song's long-press menu ("Add to playlist…" can also make a new one); drag to reorder, swipe to remove one place; a song can be in a playlist twice. Play and Shuffle.
- Favorites: heart on Now Playing or "Favorite" in the song menu; Library > Favorites.
- Deleting a song removes it from playlists. Database is version 3 (upgrades from 1 and 2 are tested).
- Not yet: syncing playlists and favorites with Navidrome (`getPlaylists`/`createPlaylist`, `star`/`unstar`), "save queue as playlist", playlist cover collage.

### Phase 8 status (in progress)
- Done: real Search tab (artists, albums, songs; every word must match, accents and case ignored). Tested in `test/domain/search_test.dart` and checked on the emulator.
- Still to do: colors from album art, richer cream & teal, signed Android release, Linux/macOS/iOS builds, plus the Navidrome playlist/favorite sync ideas.
- Done: album-art color. Now Playing fades to a tint of the cover's most vivid color (`lib/ui/art_color.dart`); gray/black-and-white art gets no tint; Settings > "Color from album art" turns it off. Checked on the emulator.
- Done: richer cream & teal (`VinylPalette.rich`): raised cards with teal-tinted shadows (`palette.card()`), Library rows in one card with teal icon badges, floating mini player, tab pill, Now Playing record on a plinth with teal tonearm, glowing play button and a soft gradient background. Black & white is unchanged. Checked on the emulator.
- Done: signed Android release. Vinyl has its own key at `~/.android/vinyl/vinyl-release.jks` (alias `vinyl`; passwords in the git-ignored `android/key.properties`). Build with `flutter build apk --release --target-platform android-arm64` (the 32-bit ARM compiler isn't installed in this Flutter). Back the key up: without it, new versions can't install over old ones. Not yet: GitHub repo/release, CI build.
- Done: cream & teal rebuilt from the "Cream Ceramic" document: paper and card creams, charcoal ink, Nunito, hand-drawn sketch outlines (from Checklist) on the library card, plinth, mini player, search field and tab bar edge, turquoise bubbles with charcoal glyphs, and play/pause/previous/next cut from the watercolour art (`assets/ceramic/`, made by `tool/cut_ceramic.swift`). Dark cream & teal is unchanged colors with the same shapes; the document has no night glaze yet.
- Done: ceramic tonearm in cream & teal: the glaze bubble (`tool/art/glaze_bubble.webp`) is its base; arm and head are drawn as cream ceramic with turquoise glaze and a charcoal outline.
- Done: cream & teal Settings: sketched cards, loose glaze pours on chosen options and the main button, a glaze-bubble switch (`lib/ui/glaze.dart`). Black & white is unchanged.
- Done: lighter cream & teal outlines (`palette.outline`; the watercolour rings keep their full depth). App icon from `tool/art/app_icon.webp` on cream, drawn by `tool/make_icon.swift` for Android, iOS and macOS.
- Done: Library icons sit on the icon art itself with its note painted out (`assets/ceramic/dab.png`).
