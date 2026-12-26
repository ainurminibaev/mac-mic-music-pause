# Mic Pause

A tiny macOS menu bar app: when any app starts using the microphone, your music
pauses; when the microphone is free again, the music continues.

*Любая программа включила микрофон — музыка встаёт на паузу; микрофон свободен —
музыка играет дальше. Живёт в строке меню, без значка в Dock.*

- Works with dictation, voice messages and calls in any app.
- Pauses whatever macOS shows as "Now Playing": browser tabs, Music, Spotify and so on.
- Resumes only what it paused itself. Music you stopped stays stopped.
- Never opens the microphone and asks for no permissions: it only reads from
  macOS which process is using audio input.
- Starts at login. **Quit** in the menu stops it until the next login or until
  you open it again from `~/Applications`.

## Install

Needs macOS 14.2 or later, [Homebrew](https://brew.sh) and the Xcode Command Line
Tools (`xcode-select --install`). The app is built on your Mac.

```sh
brew install media-control
git clone https://github.com/ainurminibaev/mic-pause.git
cd mic-pause
zsh install.sh
```

Update: `git pull && zsh install.sh`. Remove: `zsh install.sh --remove`.

## If an app keeps the microphone open all the time

The music would stay paused. See which app it is in `~/Library/Logs/mic-pause.log`
and ignore it, then quit and reopen Mic Pause:

```sh
defaults write io.github.ainurminibaev.mic-pause IgnoredApps -array com.example.app
```

## Limits

macOS exposes one "Now Playing" app at a time, so only that player is paused.

## Credits

Playback is controlled by [media-control](https://github.com/ungive/media-control)
(BSD-3-Clause), installed separately. Mic Pause is under the [MIT license](LICENSE).
