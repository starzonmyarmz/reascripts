# Changelog

What changed for people using ReaRMG, newest first. Code-only work stays in the git history. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow [SemVer](https://semver.org).

## [Unreleased]

## [0.2.1] - 2026-11-28

- The panel uses less CPU while it's open and idle.

## [0.2.0] - 2026-11-28

- The panel no longer has Motif and Mutate knobs, so every phrase is generated fresh rather than repeated.
- The Quantize knob is gone: notes always land on the MIDI editor's grid and swing. For a looser feel, run REAPER's Humanize notes on the result. Existing seeds give different notes than before.
- The floating panel drops its own title and close button, since the window's title bar already has them. The version now shows in the window title. Docked, the panel keeps both.
- The Velocity knob is now Dynamics, and it shows the velocity range you'll get, from Even to 1–127, so loud and soft notes are clearly different at the top. Lower settings narrow the range toward each note's usual level.
- A selected MIDI item now gets the notes even when the time selection is somewhere else. Before, a newly drawn item was skipped in favor of the time selection.
- Generating over a time selection on a track again, from the panel or Re-roll, now rewrites the MIDI item already there instead of stacking a new item on top of it, which showed up as overlapping and grayed-out notes.
- Space plays and stops the project while the panel has focus, so you can audition re-rolls without clicking back into REAPER.
- Gate reads Legato when notes fill their whole step. Turn it one step further to Mixed, and each note gets a short, normal or held length for more phrased lines. Both stops take a wider slice of the knob's travel, so they're easy to land on.

## [0.1.0] - 2026-11-27

- Re-roll and Repeat last actions write random notes in a key without opening the panel. Run from the MIDI editor with notes selected, they re-pitch those notes and keep the rhythm. Otherwise they generate over the time selection or the selected item.
- The ReaRMG panel previews notes live as you turn its knobs for length (short, medium, long or mixed), rests, gate, leap, pull toward the root, motif, mutation, quantize and velocity variation, and pick the key and octave range. Notes follow the MIDI editor's grid and swing. Close the panel to keep the notes; one undo removes everything it wrote.
- Needs nothing but REAPER: no ReaImGui or SWS.
- The panel follows what you select while it's open. Right-click it to dock it or pick an accent color: amber, teal, coral, violet or lime.
- Press R to re-roll with a new seed, or type a seed to get a result back.
- Shift-drag a knob for fine control.
- The panel uses almost no CPU while you're not touching it, so it can stay docked. Turn on Show resource usage in its right-click menu to see what it uses.
- Presets for Melody, Bassline, Arp and Sparse pad, plus saving your own. Surprise me, in the presets menu, randomizes the settings themselves.
- Motif mode repeats a one- or two-bar phrase with small changes.
- Follows the MIDI editor's key snap when it's on, unless you pick a key in the panel.
