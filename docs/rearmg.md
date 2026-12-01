# ReaRMG

Reaper Random MIDI Generator. A REAPER script that writes random MIDI notes in a scale, with a seed and one-key re-rolls.

<img src="rearmg.jpg" alt="The ReaRMG panel: preset, key and range fields, six knobs for length, rests, gate, leap, pull and dynamics, a seed field and a Re-roll button" width="400">

- **Generate** notes in a key over a time selection, as a singable line rather than random jumps.
- **Re-pitch** selected notes into a key and keep their rhythm.
- **Live** as you change settings. Close the panel to keep the notes, and one undo removes everything it wrote.
- **Seeded**, so a result you like can be reproduced. Press R to re-roll.
- No SWS needed.

## Install

Add the ReaScripts repository as the [README](../README.md#install) describes, then install **ReaRMG** from Extensions → ReaPack → Browse packages.

It needs nothing else: no SWS, no ReaImGui.

### Moving from the old ReaRMG repository

ReaRMG used to have its own ReaPack repository, which is gone. To switch, install ReaRMG from ReaScripts, then remove the ReaRMG repository in Extensions → ReaPack → Manage repositories. Your settings and presets carry over, but the actions are new, so assign your shortcuts again.

## Use

Select some notes, run **ReaRMG**, and press R until you like what you hear. Space plays and stops while the panel has focus. Then close the panel with × or Esc. Don't like it after all? Undo.

What it works on depends on where you run it:

| Where | What happens |
|---|---|
| MIDI editor, notes selected | Re-pitches the selected notes |
| MIDI editor, no notes selected | Generates over the time selection, or the whole item |
| Arrange view, MIDI items selected | Generates over the time selection, or the whole item if the time selection misses it |
| Arrange view, a track and a time selection | Generates into the MIDI item there, or creates one |

Notes land on the MIDI editor's grid, swing included, so change the editor's grid to get triplets or 1/32s.

Three actions come with it, in both the Main and MIDI Editor sections:

| Action | Suggested shortcut |
|---|---|
| ReaRMG: the panel | Alt+R |
| ReaRMG - Re-roll: last settings, new seed, no panel | Shift+Alt+R |
| ReaRMG - Repeat last: last settings and seed, no panel | |

Drag a knob up or down to turn it, Shift-drag for fine control, and double-click it to reset. Right-click the panel to dock it or change its accent color.

When key snap is on in the MIDI editor, ReaRMG uses its key and scale. The presets (Melody, Bassline, Arp, Sparse pad) are a good place to start, and the presets menu's **Surprise me** randomizes the settings themselves.

## Before ReaScripts

Changes from 0.3.0 on are in the [changelog](../CHANGELOG.md). These came earlier, in ReaRMG's own repository.

### 0.2.1 (2026-11-28)

- The panel uses less CPU while it's open and idle.

### 0.2.0 (2026-11-28)

- The panel no longer has Motif and Mutate knobs, so every phrase is generated fresh rather than repeated.
- The Quantize knob is gone: notes always land on the MIDI editor's grid and swing. For a looser feel, run REAPER's Humanize notes on the result. Existing seeds give different notes than before.
- The floating panel drops its own title and close button, since the window's title bar already has them. The version now shows in the window title. Docked, the panel keeps both.
- The Velocity knob is now Dynamics, and it shows the velocity range you'll get, from Even to 1–127, so loud and soft notes are clearly different at the top. Lower settings narrow the range toward each note's usual level.
- A selected MIDI item now gets the notes even when the time selection is somewhere else. Before, a newly drawn item was skipped in favor of the time selection.
- Generating over a time selection on a track again, from the panel or Re-roll, now rewrites the MIDI item already there instead of stacking a new item on top of it, which showed up as overlapping and grayed-out notes.
- Space plays and stops the project while the panel has focus, so you can audition re-rolls without clicking back into REAPER.
- Gate reads Legato when notes fill their whole step. Turn it one step further to Mixed, and each note gets a short, normal or held length for more phrased lines. Both stops take a wider slice of the knob's travel, so they're easy to land on.

### 0.1.0 (2026-11-27)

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
