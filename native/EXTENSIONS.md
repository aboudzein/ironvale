# Extend Ironvale

There are two ways to extend the finished game. Players can drop JSON packs into the user extensions folder. Contributors who need custom behavior can add a trusted Godot module to the source project. To put a new building or unit in the game itself, see [Contributing](../CONTRIBUTING.md#add-a-building).

**Your extensions are yours.** Share them, sell them and license them however you like. The [license](../LICENSE) says what you may copy from the game.

## Add a weapon without recompiling

For a ready-made example, copy the entire [harbor folder](../examples/harbor/) into the directory shown by **Open Folder**, then follow steps 3 and 4. The Linux zip also contains this example. To write the pack by hand, use the full procedure below.

1. In Ironvale, press `E` to open **Extensions** and choose **Open Folder**.
2. Create a subfolder named `harbor` and save the following JSON as `harbor/extension.json`. The filename matters. Keep one manifest per direct subfolder.
3. Choose **Rescan** and enable **Harbor Guard** if needed. A skipped pack displays its validation error in the list.
4. Choose **Apply & Restart** to replace the current base with a fresh game, or close the menu to keep playing your existing battle. The registry gives each game its own copy of the chosen weapons. In Skirmish and No Rush, look under **Defense**. Use the next page if the first is full.

```json
{
  "api": 1,
  "id": "harbor",
  "version": "1.0.0",
  "name": "Harbor Guard",
  "description": "Adds a fast cannon to protect exposed refineries from scouts.",
  "structures": [
    {
      "id": "watch",
      "name": "Watchtower",
      "description": "Fast firing with a short reach. Place it near a bend.",
      "sprite": "cannon",
      "color": "79edcf",
      "cost": 185,
      "power": 12,
      "damage": 12,
      "range": 255,
      "interval": 0.22
    }
  ],
  "tips": [
    "Place Watchtowers near a refinery to intercept scouts at close range."
  ]
}
```

If a saved city uses a pack, keep that pack enabled when you load the city. Loading with a missing tower leaves the current game and the saved city intact.

The game identifies this tower as `harbor.watch`. Use that ID when discussing a bug or testing the catalog. Keep the pack ID stable between versions so the player's preference carries over.

The player directory is `user://extensions/` in Godot. On Linux it normally resolves to `~/.local/share/ironvale/extensions/`. Use the folder button for the exact location. A compiled game can discover new JSON packs there. Installed packs are enabled on first discovery. The settings file `user://extensions.json` records individual changes. To uninstall, remove the pack folder, choose **Rescan** and start a fresh skirmish.

## Manifest API 1

The registry validates the whole manifest before exposing its content. It skips invalid packs, reports the reason, and continues loading the rest. It reads only the fixed filename, rejects linked folders and manifests, and accepts no script, path or resource fields. Each manifest must be a JSON object of at most 64 KiB.

| Field | Meaning |
| --- | --- |
| `api` | Number `1` |
| `id` | 1–32 characters, beginning with a lowercase ASCII letter. Remaining characters can be lowercase letters, digits, underscores or hyphens. |
| `version` | Three dot-separated groups of digits, up to 24 characters total |
| `name`, `description` | Display name up to 40 characters and description up to 160 |
| `structures` | Optional array of up to 16 weapons |
| `tips` | Optional array of up to eight field tips, each up to 160 characters |

Include at least one weapon or tip. All labels and tips are nonempty single lines without square brackets or surrounding whitespace. Unknown fields are rejected.

| Weapon field | Meaning |
| --- | --- |
| `id` | Same rules as the pack ID. Must be unique inside the pack. |
| `name`, `description` | Card name up to 20 characters and description up to 160 |
| `sprite` | `cannon` fires at one unit, `missile` deals delayed splash damage, and `tesla` chains and slows. `barrage` fires three rockets per salvo with a preference for siege, `gatling` favors scouts and does double damage to them, and `mortar` fires indirect shells at spotted targets. The choice sets art, footprint and behavior. |
| `color` | Six hexadecimal RGB digits without a leading hash. Use `ffffff` for the original colors. |
| `cost` | 1–9,999 credits |
| `power` | 1–100 power consumed |
| `damage` | 1–1,000 base damage |
| `range` | 50–900 world units (221–900 for `mortar`) |
| `interval` | 0.1–10 seconds between shots |

All weapon fields are required. The interval accepts decimals. Other numeric weapon fields are whole numbers. Income is zero for these weapons. The standard upgrade and resale rules apply.

In Skirmish a pack weapon also takes its health, footprint, sight, kind of damage and required buildings from the built-in weapon it uses for its `sprite`. A weapon based on `missile`, for example, needs a Radar Station. Its build time follows from its `cost`.

The registry scans bundled packs first, then player packs, with folders sorted within each location. The first valid pack keeps its ID even if disabled. Later duplicates are reported and skipped. See [Longbow Artillery](extensions/longbow/extension.json) for a bundled example. Removing every pack leaves the base mission playable.

## Add a trusted module in source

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

### Hooks for source modules

| Hook | Data |
| --- | --- |
| `on_event("start", payload)` | Reset mission state here. Read `mode` for `skirmish`, `no_rush` or `classic`. Older modules can still read `wave`, which stays at 1 throughout Skirmish. |
| `on_event("combat", payload)` | A chronological `events` array, before and during combat. Each event is a dictionary with a `type`. Skirmish and the wave modes send different events, listed below. |
| `on_event("cue", payload)` | An interface cue named `select` or `error`. |
| `on_event("mute", payload)` | A `muted` boolean. The [sound module](modules/sound/module.gd) joins the `ironvale_audio` group to expose the mute control. |

### Events in Skirmish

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

### Events in No Rush and Classic

Preparation sends `build`, `upgrade`, `sell`, `pickup` and `capture` (lookout `site` index and `pos`). No Rush also sends `delivery` (dock position, refinery `home`, credits in `amount` and `alloy`), `income` (credits in `amount` plus `alloy`), `blocked` (factory position and vehicle type) and `trained` (vehicle ID, kind, position and factory position in `site`). Combat sends `incoming` (attacker ID, origin, target position and damage, with zero indicating suppression), `shield` (source, protected position and charges spent), `jammed` (disabled site position), `wave`, `shot`, `strike`, `destroy`, `breach`, `clear`, `victory` and `defeat`.

To add off-screen shortcuts, join the `ironvale_markers` group in `_ready()` and provide `map_markers(state: Dictionary) -> Array`. Each redraw provides `hq` and `tank` world positions and a `hostiles` array of visible enemy positions. Return dictionaries containing a world `pos`, a short `label` or the `armor` icon, and an optional Godot `Color` in `color`. Ironvale handles clipping, overlap, clicks and camera motion. See the [threat module](modules/threats/module.gd).

## Verify your changes

From the repository root with Godot 4.8 on your path, run the extension suite.

```sh
godot --headless --path native --script res://tests/extensions_test.gd
```

The suite uses temporary files and isolated settings. Play a game both with and without your extension before you share it.
