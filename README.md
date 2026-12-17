# VitrTone

[![Build](https://github.com/Real3rr0r303YT/VitrTone/actions/workflows/build.yml/badge.svg)](https://github.com/Real3rr0r303YT/VitrTone/actions/workflows/build.yml)
[![Buy Me a Coffee](https://img.shields.io/badge/Buy%20Me%20a%20Coffee-support-FFDD00?logo=buymeacoffee&logoColor=black)](https://buymeacoffee.com/3rr0r303YT)

A cross-platform music player with a liquid glass interface: frosted translucent panels, rounded corners, a floating now-playing bar, light and dark themes and smooth animations. One Flutter codebase builds for **Windows**, **macOS**, **Linux**, **Android** and **iOS / iPadOS**.

Made by **3rr0r303YT** on TikTok.

## Features

- **Offline library** – import MP3, FLAC, WAV, OGG and M4A files. They are copied into the app's own storage, so they keep working offline. Cover art and tags (title, artist, album, duration) are read automatically.
- **Playlists & queue** – create playlists, add local or online songs, reorder and edit the queue.
- **Playback** – shuffle, repeat (all / one), seek bar, background playback with notification and lock-screen controls (Android, iOS), headphone and media-key controls (Windows).
- **Sleep timer** – pause the music after 5 to 45 minutes.
- **Playback speed** – tap the speed button in the player to cycle 0.5× · 0.75× · 1× · 1.25× · 1.5× · 2× (handy for podcasts and audiobooks).
- **Favorites** – tap the heart in the player; your favorites get their own playlist.
- **See-through look** – the blurred cover of the playing song shines through the glass (can be turned off in Settings).
- **Offline playlists** – download a playlist with one tap; its songs and covers play without internet.
- **Online search & streaming** – search songs and stream their audio through public video-platform endpoints (regular audio streams only, no DRM circumvention). Results can be played right away or saved into your playlists.
- **Playlist import & merge** – import a public Spotify playlist or album, a YouTube playlist, an Apple Music album, or an exported CSV/JSON file. Every song is matched automatically. Import several links into the same playlist to merge YouTube, Spotify and the rest into one; songs added to any of the originals later are picked up automatically (and downloaded, if the playlist is offline).
- **Song links from anywhere** – paste a link from TikTok, SoundCloud, Apple Music, Spotify or YouTube into the search or the import dialog: listen right away or add it to any playlist. A TikTok sound is saved straight away, so it always plays offline.
- **Smooth on fast screens** – uses the full refresh rate of 90/120 Hz phones.
- **5 languages** – English, German, Turkish, Spanish and French, switchable in Settings.
- **Themes** – system, light and dark.

## Download & install

Builds are created automatically by GitHub Actions. Get them from the [Releases](https://github.com/Real3rr0r303YT/VitrTone/releases) page (or from the artifacts of the latest workflow run).

### Windows

- **Installer:** run `VitrTone-<version>-windows-setup.exe` and follow the wizard. Windows SmartScreen may warn because the installer is not code-signed: click *More info → Run anyway*.
- **Portable:** unzip `VitrTone-windows-portable.zip` anywhere and start `vitrtone.exe`.

### Android

1. Download `VitrTone-android.apk` on your phone.
2. Allow *Install unknown apps* for your browser or file manager when asked.
3. Open the APK and install it. Allow notifications so the playback controls can appear.

From version 1.0.1 on, every APK is signed with the same release key, so new versions install as updates and keep your library. If you installed 1.0.0, uninstall it once before installing 1.0.1.


### iOS / iPadOS (unsigned IPA)

`VitrTone-ios-unsigned.ipa` is unsigned and must be signed while sideloading:

- **AltStore / SideStore:** open the app, go to *My Apps → +* and select the IPA. It is signed with your Apple ID (free accounts: renew every 7 days).
- **TrollStore:** open the IPA with TrollStore and tap *Install*.

Background audio is enabled (`UIBackgroundModes: audio` in `Info.plist`), so music keeps playing with the screen locked. Imported files can also be managed through the Files app.

### macOS

Unzip `VitrTone-macos.zip` and move `vitrtone.app` to *Applications*. The app is not notarized: on first start, right-click it and choose *Open*, or run `xattr -dr com.apple.quarantine /Applications/vitrtone.app`.

### Linux (AppImage)

```bash
chmod +x VitrTone-linux-x86_64.AppImage
./VitrTone-linux-x86_64.AppImage
```

Playback uses your system's libmpv: install `libmpv2` (Debian/Ubuntu), `mpv-libs` (Fedora) or `mpv` (Arch) if it is missing. File import uses `zenity` or `kdialog`.

## Importing a playlist

- **Link:** copy a link, open *Playlists* and tap the import button: a copied link is filled in automatically (or tap the paste icon), then tap *Import link*. Supported:
  - Spotify playlist or album (`https://open.spotify.com/playlist/...`), up to about 100 songs; every song is matched automatically.
  - YouTube or YouTube Music playlist (`...?list=...`), imported 1:1.
  - YouTube or YouTube Music song (`youtu.be/...`, `.../watch?v=...`): pick the playlist to add it to.
  The playlist must be public; *Liked songs* on YouTube Music are always private, so copy them into a public playlist first.
- **Search:** you can also paste a YouTube link into the search field to play that song or playlist directly.
- **CSV:** any CSV with a `Track Name` (or `Title`) column and an `Artist Name(s)` column, e.g. an export from [Exportify](https://exportify.app).
- **JSON:** the `Playlist1.json` file from your Spotify account data download, or a plain list: `[{"title": "...", "artist": "..."}]`.

## Build from source

Requirements: [Flutter](https://docs.flutter.dev/get-started/install) (stable channel). Windows builds need Visual Studio with the *Desktop development with C++* workload; Linux builds need `clang cmake ninja-build pkg-config libgtk-3-dev libmpv-dev`; iOS and macOS builds need a Mac with Xcode.

```bash
flutter pub get
flutter test
flutter run                                 # run on a connected device
flutter build windows --release             # build/windows/x64/runner/Release/
flutter build linux --release               # build/linux/x64/release/bundle/
flutter build apk --release                 # build/app/outputs/flutter-apk/
flutter build ios --release --no-codesign   # build/ios/iphoneos/Runner.app
```

To publish a release, push a tag such as `v1.0.0`: the workflow builds all platforms and attaches the files to a GitHub release. Each platform uploads as soon as its build is done.

## Project structure

```
lib/
  main.dart                    app start, themes, home shell with glass navigation
  models.dart                  Track, Playlist, SongRef
  services/
    library.dart               offline library and playlists (JSON storage, file import, tags, downloads, link sync)
    player.dart                audio player, queue, shuffle/repeat, sleep timer
    online.dart                online search and lazily resolved audio streams
    playlist_import.dart       playlist link, CSV and JSON import parsers
    settings.dart              theme, language and translations
  ui/
    glass.dart                 glass panel, animated background, cover art
    now_playing.dart           floating now-playing bar, full player, queue
    screens.dart               library, search, playlists, playlist detail
    settings_screen.dart       settings, about and support
    track_tile.dart            song row and playlist picker
assets/i18n/                   en, de, tr, es, fr translation files
installer/vitrtone.iss         Windows installer (Inno Setup)
.github/workflows/build.yml    CI: tests, Windows .exe/.zip, Linux AppImage, Android .apk, iOS .ipa, macOS .zip, releases
android/ ios/ linux/ macos/ windows/ platform projects
test/                          unit tests
```

## Support

If you like VitrTone, you can support its development:

[![Buy Me a Coffee](https://img.shields.io/badge/Buy%20Me%20a%20Coffee-3rr0r303YT-FFDD00?logo=buymeacoffee&logoColor=black)](https://buymeacoffee.com/3rr0r303YT)

Support link: [https://buymeacoffee.com/3rr0r303YT](https://buymeacoffee.com/3rr0r303YT). In the app, open **Settings → About → Support / Buy Me a Coffee**.

## Disclaimer

VitrTone is an independent project and is not affiliated with or endorsed by any music or video streaming service. All trademarks belong to their owners. Only stream content you are allowed to access, and respect the terms of the services you use.

## License

VitrTone is free software, licensed under the [GNU General Public License v3.0](LICENSE). You may use, study, share and change it; if you distribute a changed version, it must stay under the GPL-3.0 with its source code available.

## Credits

Made by 3rr0r303YT on TikTok.

## License

Copyright (C) 2026 Real3rr0r303YT

Licensed under the GNU General Public License v3.0 (GPLv3). See [LICENSE](LICENSE).
