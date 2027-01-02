# Trusted source modules

A module adds behavior to the source project and ships with a new build. To add buildings or weapons to an installed game, use a [JSON pack](EXTENSIONS.md).

## Add a module

Create `modules/battle_log/module.gd` next to the project's other source modules. Use a Godot `Node` that can be constructed without arguments. The loader discovers direct subfolders of `res://modules/` at startup. Include the module when building the native executable.

```gdscript
extends Node

func on_event(event: String, payload: Dictionary) -> void:
    if event == "start":
        print("A new skirmish has started.")
    if event == "combat":
        for change in payload.get("events", []):
            if change.get("type") == "destroy":
                print("Enemy destroyed at ", change.get("pos"))
```

The optional `on_event` callback receives the event name and a copy of the payload. Nested arrays and dictionaries are copied for each listener. Keep payloads to plain data. Setup replaces previous instances. Shutdown frees each module and its child nodes. Use `_exit_tree()` for any cleanup outside that subtree.

**Source modules execute with the game's full permissions.** Review code before adding it to a project. Keep each feature's scripts and resources together, and use the shared event contract instead of importing another module. The player extensions directory is exclusively for declarative JSON.

## Hooks for source modules

| Hook | Data |
| --- | --- |
| `on_event("start", payload)` | Reset mission state here. Read `mode` for `skirmish`, `no_rush` or `classic`. Older modules can still read `wave`, which stays at 1 throughout Skirmish. `phase` is `prep`, or `combat` when a saved game opens during a war or a wave. |
| `on_event("combat", payload)` | A chronological `events` array, before and during combat. Each event is a dictionary with a `type`. Skirmish and the wave modes send different events, listed below. |
| `on_event("cue", payload)` | An interface cue named `select` or `error`. |
| `on_event("menu", payload)` | The page on the screen changed. `page` is its name, and empty while the game runs. `title` is true on the title screen and on the pages over it. |
| `on_event("mute", payload)` | A `muted` boolean. The [sound module](modules/sound/module.gd) joins the `ironvale_audio` group to expose the mute control. |
| `on_event("volume", payload)` | How loud the player wants `music` and `effects`, from 0 to 1. Sent before the first `start` and on every change. |

## Events in Skirmish

Every event has a `side`, either `player` or `rival`. Both sides send the same events, including what the player can't see. A module that shows or plays something should leave out the rival's private ones, as the [sound module](modules/sound/module.gd) does.

| `type` | When, and what it carries |
| --- | --- |
| `build`, `upgrade`, `built`, `sell` | Work started, an upgrade started, work finished, a building was sold. Each has the building's `id`, `kind`, `pos` and `level`. A sale adds the `amount` paid. |
| `trained`, `blocked`, `refit`, `refitted`, `mended` | A unit left its building (`site`), couldn't leave, went in for a refit, came back, or something was fully repaired. Each has `id`, `kind`, `pos` and `level`. |
| `income`, `delivery` | Taxes and unloaded ore. `amount` is in credits, plus `alloy`. A delivery adds the refinery in `home` and the truck's `id` and `pos`. |
| `pickup`, `capture`, `taken` | A supply crate (`amount`), a lookout (`site` is its number on the map) and an enemy building captured by Engineers (`id`, `kind`, `from` names the old owner). |
| `entered`, `left` | A squad (`id`) went into or out of a `bunker`. |
| `power` | `low` is true when buildings start to switch off and false when all are back. |
| `shot`, `hit`, `shield`, `strike` | A shot goes `from` one place `to` another and has the shooter's `id`, its `target`, the weapon's look in `kind` and its `flight` in seconds. A hit has the `id` of what was hit, the `amount` and the shooter in `from`. A shield absorbed a hit at `pos`. A strike is the airstrike at `pos`, with the `ids` of the two jets that fly it. |
| `destroy`, `collapse`, `truck_lost` | A unit, a building and a truck were lost. An aircraft adds `layer` and `angle`, and `why` is `fuel` when it found no pad in time. |
| `airborne`, `landed`, `armed` | An aircraft took off, touched down, or is ready on its pad. Each has `id`, `kind`, `pos` and its Airfield in `site`. |
| `hack` | A hacker's work changed. `id` is the hacker, with `op`, `target`, `pos` and `state`: `breaking`, `connected`, `left` or `cut`. `why` says what ended it. |
| `siphon`, `trade`, `project` | Credits taken from the other side (`amount`), freight delivered (`way`, `amount`, `alloy`), and a finished research `project`. |
| `alert` | What the sidebar warns about. `kind` is `attack`, `lost`, `power`, `ready`, `blocked`, `breach`, `traced`, `air` or `fuel`, with `id` and `pos`. |
| `automatic` | Standing orders spent something, described in `text`. |
| `war`, `victory`, `defeat` | The ceasefire ended, or the match did. |

## Events in No Rush and Classic

Preparation sends `build`, `upgrade`, `sell`, `pickup` and `capture` (lookout `site` index and `pos`). No Rush also sends `delivery` (dock position, refinery `home`, credits in `amount` and `alloy`), `income` (credits in `amount` plus `alloy`), `blocked` (factory position and vehicle type) and `trained` (vehicle ID, kind, position and factory position in `site`). Combat sends `incoming` (attacker ID, origin, target position and damage, with zero indicating suppression), `shield` (source, protected position and charges spent), `jammed` (disabled site position), `wave`, `shot`, `strike`, `destroy`, `breach`, `clear`, `victory` and `defeat`.

## Music and map markers

The [music module](modules/music/module.gd) follows the match with these events alone. It joins the `ironvale_music` group, which puts its slider on the **Sound** page, and its `credits()` returns an array of dictionaries with `title`, `author`, `site`, `license` and the `pieces` it is heard in for the page behind it.

To add off-screen shortcuts, join the `ironvale_markers` group in `_ready()` and provide `map_markers(state: Dictionary) -> Array`. Each redraw provides `hq` and `tank` world positions and a `hostiles` array of visible enemy positions. Return dictionaries containing a world `pos`, a short `label` or the `armor` icon, and an optional Godot `Color` in `color`. Ironvale handles clipping, overlap, clicks and camera motion. See the [threat module](modules/threats/module.gd).

## Verify your changes

From the repository root with Godot 4.8 on your path, run both extension suites.

```sh
XDG_DATA_HOME=$(mktemp -d) godot --headless --max-fps 0 --path native --script res://tests/extensions_test.gd
XDG_DATA_HOME=$(mktemp -d) godot --headless --max-fps 0 --path native --script res://tests/pack_buildings_test.gd
```

The suites use temporary files and isolated settings. Play a game both with and without your extension before you share it.
