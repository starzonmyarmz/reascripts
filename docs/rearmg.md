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

ReaRMG used to have its own ReaPack repository, which no longer gets updates. To switch, install ReaRMG from ReaScripts, then remove the ReaRMG repository in Extensions → ReaPack → Manage repositories. Your settings and presets carry over, but the actions are new, so assign your shortcuts again.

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

Versions up to 0.2.1 are in the [old repository's changelog](https://github.com/starzonmyarmz/rearmg/blob/main/CHANGELOG.md).
