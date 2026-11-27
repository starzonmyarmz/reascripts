# Changelog

What changed for people using ReaRMG, newest first. Code-only work stays in the git history. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow [SemVer](https://semver.org).

## [Unreleased]

- Re-roll and Repeat last actions write random notes in a key without opening a dialog. Run from the MIDI editor with notes selected, they re-pitch those notes and keep the rhythm. Otherwise they generate over the time selection or the selected item.
- The ReaRMG dialog previews notes live as you change the key, octave range, note lengths, rests and leap size, with grid, quantize, gate and velocity under More. Apply is a single undo step and Cancel puts everything back.
- The dialog follows what you select while it's open, and can dock in REAPER's docker.
- Press R in the dialog to re-roll with a new seed, or type a seed to get a result back.
- Presets for Melody, Bassline, Arp and Sparse pad, plus saving your own. Surprise me randomizes the settings themselves.
- Motif mode repeats a one- or two-bar phrase with small changes.
- Follows the MIDI editor's key snap when it's on.
