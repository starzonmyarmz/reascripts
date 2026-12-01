# Changelog

What changed for people using ReaScripts, newest first. Code-only work stays in the git history. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow [SemVer](https://semver.org).

## [Unreleased]

## [0.3.0] - 2026-12-01

### Added

- **ReaRMG**, the random MIDI generator, moved here from its own repository, which is gone. Install it from ReaScripts and remove the old repository. Your settings carry over, but assign your shortcuts again.
- **Stockpot** (experimental) masters a song toward a reference track: it matches the tone with ReaEQ and the loudness with ReaLimit, in one FX container on the master. Aim for one song or a folder of songs. A report explains every EQ move, what it couldn't reach, and checks for clipping, phase problems, DC offset and lossy references. Compare Original and Stockpot level-matched, so louder doesn't win.
- **Render selected takes to MP3** opens the macOS folder browser to pick where the files go, without needing js_ReaScriptAPI, so ⌘D for the Desktop works.

### Fixed

- ReaPack's History tab shows release notes as plain text, without stray `###` and `**` marks.

## [0.1.0] - 2026-12-01

### Added

- **Render selected takes to MP3**: renders each selected item to its own 192 kbps MP3, through the track and master FX, into a folder you pick. Your project's render settings stay as they were.
- **Render selected takes to MP3 (no master FX)**: the same, but skipping the master, so a master limiter doesn't end up in the files.
