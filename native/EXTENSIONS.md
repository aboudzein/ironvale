# Extend Ironvale

There are two ways to extend the finished game. Players can drop JSON packs into the user extensions folder. Contributors who need custom behavior can add a trusted Godot module to the source project. To put a new building or unit in the game itself, see [Contributing](../CONTRIBUTING.md#add-a-building).

**Your extensions are yours.** Share them, sell them and license them however you like. The [license](../LICENSE) says what you may copy from the game.

## Build a Field Hospital in ten minutes

You need Ironvale 0.15 and a plain text editor. This example adds a green aid station to **Skirmish**. It heals infantry, hides them from radar and satellite scans and supplies crew. Enemy scouts can still see it up close.

1. On the title screen, choose **Extensions → Open Folder**. During a match, press **E**. Leave the Extensions page open.
2. In the folder that opens, create a folder called `relief`. Inside it, create **extension.json**. Check the spelling and make sure your editor hasn't added `.txt`. The last two parts of the path should be `relief/extension.json`.
3. Paste the following into that file and save as plain UTF-8 text. You can also copy the [finished relief folder](../examples/relief/) directly into the Extensions folder.

```json
{
  "api": 2,
  "id": "relief",
  "version": "1.0.0",
  "name": "Frontline Relief",
  "description": "A field hospital for infantry fighting far from the Barracks.",
  "buildings": [
    {
      "id": "hospital",
      "name": "Field Hospital",
      "short": "Hospital",
      "tab": "city",
      "order": 55,
      "class": "city",
      "price": 650,
      "power": 15,
      "group": "shields",
      "needs": ["barracks"],
      "radius": 90,
      "sight": 450,
      "model": "depot",
      "color": "63efbd",
      "text": "Heals stationary infantry and hides the aid station from radar and scans.",
      "adds": ["Heal and hide within 260", "360 reach and four crew", "460 reach and six crew"],
      "facts": [["HEAL", "reach"], ["COVER", "cover"], ["CREW", "crew"]],
      "jobs": {
        "recover": {"reach": [260, 360, 460]},
        "veil": {"cover": [260, 360, 460]},
        "crew": {"crew": [2, 4, 6]}
      }
    }
  ],
  "tips": ["Stop wounded squads beside a Field Hospital. They can heal even when you have no credits."]
}
```

4. Return to Ironvale and choose **Rescan**. Look for **Frontline Relief** with **Field Hospital** under its name. Check the next page if you have several packs. Click **Disabled** if you need to turn it on. If the entry says **Skipped**, read the reason, correct the file, save and rescan.
5. Choose **Done → New Game → Skirmish**. On **Highland Reach**, choose **Start with Outpost**. Stay in the ceasefire. If you opened Extensions during a match, save first. **Apply & Restart** replaces the current match after confirmation. A rescan alone leaves it unchanged.
6. Your outpost already has a Power Plant. Choose **Military → Barracks** and click clear ground near your headquarters. The Barracks cost 400 of your 850 credits. Wait for construction to finish and for your refinery truck to bring your balance up to 650. If you chose **Deploy HQ** instead, build **City → Power Plant** first.
7. Choose **City → Field Hospital**. Look for the pink puzzle piece on the card. Check the numbered pages if necessary. Click clear, explored land away from the Barracks. The hospital draws 15 power and takes about 22 seconds to build with one ordinary crew.
8. Look at **Crew** in the sidebar. Capacity should rise from four to six. Click the building to see **Field Hospital**, **Working** and the ring marking its reach. Choose **Switch Off** on that panel. Crew capacity drops to four and healing and cover stop. Switch it back on and check that capacity returns to six.

**Optional healing test.** Select the Barracks and train a Rifle Squad. Choose **Declare War**, send the squad toward the enemy and order it home as soon as it takes a hit. Stop inside the hospital’s ring, away from the Barracks. Look for **Being repaired** and watch health rise. Healing is free, even with no credits.

**Make it yours.** Change `name` and `short` inside the building to `Aid Post`, change `price` to `450` and `color` to `f3a154`. Save, rescan and start a fresh Skirmish. Look for the new name, price and orange paint. While experimenting, leave `version` unchanged and old saves will use your new rules. Once others have your pack, raise `version` with every rule change and keep the old folder, because saves will ask for the version they were made with.

### Saves and troubleshooting

- Skirmish identifies this building as `relief.hospital`. Saves record which packs and versions they need, including marked sites, buildings under construction and shots still in flight. The rules come from the installed pack. Give your own pack a unique ID and name before sharing it, and keep both pack and building IDs stable.
- If loading stops, install the requested version or enable the pack on the Extensions page, **Rescan** after file changes and load again. The saved slot and current match are left intact. Install only one version of each pack at a time.
- If nothing shows up, check for an extra folder level, a hidden filename extension or a second pack with the same ID. Use straight double quotes, a comma between fields, and no comments. An error in one building skips its entire pack.
- The Union cannot build from packs. Your own standing orders can build, upgrade and rebuild them. Their work counts in the City Ledger. API 2 buildings stay out of Classic and No Rush. For a weapon that also works in those modes, see [API 1](#manifest-api-1).

## Manifest API 2

Use the same pack header and ID rules as [API 1](#manifest-api-1), with `api` set to `2` and **buildings** in place of **structures**. Supply 1–16 buildings and optionally up to eight tips. The whole file must fit in 64 KiB and at most eight nested arrays or objects. Use one real folder and file, without links. Paths, scripts, new assets, unfamiliar fields and new jobs cannot supply behavior.

### Anatomy of a building

The example contains all required fields. `short` and `group` are optional. You may also set `health`, `prices`, `site` and `hull`.

- **Card.** Use a unique `id` within the pack, a `name` of up to 20 characters, an optional `short` of up to 16, and `text` of up to 160. Give `adds` three lines of up to 80 characters each, one per level. All labels are nonempty single lines without square brackets or spaces at the ends.
- **Menu.** Both `tab` and `class` take `city`, `military` or `defense`. The tab and ascending `order` place the card. The class sets starting health to 1,600, 4,000 or 2,000 respectively unless you set `health`. Each upgrade adds 25% of starting health.
- **Construction.** `price` is in credits. A normal crew builds 30 credits of work per second. Upgrades cost 80% and 120% of the original price unless `prices` gives all three costs, starting with `price`. List up to eight different built-in IDs in `needs`. Use `[]` for no prerequisite. `radius` is the footprint and `sight` is visual range in map units.
- **Power.** Positive `power` draws electricity, plus five per upgrade. Zero draws nothing. A negative number supplies power and must match the first value of the `power` job. Use `group` to set power-cut priority. Choices are `production` (default), `guns`, `radar`, `shields`, `research`, `hackers` and `trade`. Weapons, radar and shields automatically use their own groups.
- **Appearance.** `color` takes six RGB hex digits, without a hash. Use `ffffff` to keep the original paint. `model` selects an existing building's appearance. It gives the building no jobs by itself.
- **Numbers on the card.** Give `facts` zero to three pairs such as `["HEAL", "reach"]`. The first item is a label of at most 16 characters. The second is `health`, `power`, `sight` or a numeric parameter of one of this building's jobs. The game reads the value for the current level.

Use these IDs for models and prerequisites. The built-in `hq`, `wall` and `gate` are available only as prerequisites. Headquarters replacement, walls and gates need special controls and placement. Packs cannot add them.

```text
airfield barracks barrage bastion bunker bureau cannon coastal depot district
factory flak freight gatling interceptor lab missile mortar offshore power radar
reactor refinery satellite shield shipyard silo skyguard tesla veil yard
```

### Jobs and numeric limits

Give `jobs` at least one job. For example, `"income": {"income": [60, 120, 200]}` pays 60, 120 and 200 credits per minute at the three levels. Most job numbers and booleans take one value for all levels or three values in level order. Capacities such as seats, pads and rounds cannot shrink. Two jobs cannot set the same statistic. For example, you cannot combine vehicle repair (`mend`) and infantry healing (`recover`) in one building. Both set `reach`, even if you give them the same value.

All limits include both ends. Numbers are whole except `rate`, `interval` and `flight`. Distances are in map units and times are in seconds. A question mark marks an optional field. Leave the question mark out of your JSON.

| Building or job | Parameters and limits |
| --- | --- |
| `building` | `order` 0–9999, `price` 1–9999, `power` −1000–500, `radius` 30–135, `sight` 0–2000, `health?` 1–10000, `prices?` 1–9999 |
| `power` | `power` −1000–−1, `blast?` 1–5000, `blast_reach?` 1–900 |
| `income` | `income` 1–2000 |
| `crew` | `crew` 1–50 |
| `truck` | `load` 1–1000, `alloy` 1–50 |
| `produce` | `units` see below, `lines` 1–5 |
| `builders` | `builders` 1–3, `rate?` 1.0–3.0 |
| `mend` | `bays` 1–12, `reach` 0–1000 |
| `garrison` | `slots` 1–8, `bonus` 0–300 |
| `weapon` | `weapon` see below, `look` see below, `damage` 1–3000, `range` 50–1200, `interval` 0.1–30.0, `aims?` see below, `splash?` 0–500, `minimum?` 0–1199, `spot?` true or false, `flight?` 0.05–1.5, `salvo?` 1–3, `priority?` see below, `sonar?` 0–1500, `barrels?` 1–2, `rounds?` 1–8, `reload?` 1–120 |
| `shield` | `shield` 1–10, `range` 1–1000 |
| `radar` | `range` 1–4000 |
| `recover` | `reach` 1–1000 |
| `hack` | `seats` 1–12, `reach` 1–4000 |
| `research` | `projects` see below |
| `veil` | `cover` 1–1200 |
| `trade` | `trucks` 1–4, `buy` 1–1000, `sell` 1–1000, `lot` 1–50 |
| `pads` | `pads` 1–6, `arm` 1–120, `mend` 1–120, `spots` six pairs, each coordinate −135–135, building `radius` 53–135 |
| `dock` | `repair` 1–200 |
| `rig` | `burn` 1–60 |
| `scan` | `width` 1–2000, `lasts` 1–120, `wait` 1–600, `all` true or false |
| `silo` | `build` 1–600, `damage` 1–5000, `edge` 0–5000, `reach` 1–900, `price` 1–9999, `alloy` 0–100 |
| `bastion` | `reach` 1–900, `away` 1–4000, `lasts` 1–120, `wait` 1–600 |
| `intercept` | `rounds` 1–5, `reload` 1–120, `reach` 1–1500 |

### Choosing compatible jobs

- **Power and support.** Pair `blast` with `blast_reach` for a generator that explodes when destroyed. The maximum is three construction crews across the side. `rate` multiplies build speed. `recover` heals infantry, `mend` repairs vehicles and nearby buildings, and `veil` hides from radar and scans. A `garrison` gives sheltered squads extra range.
- **Production.** Give `produce.units` one to four different unit IDs. On land choose from `rifle rocket engineer operator scout tank flaktrack siege`. Aircraft need `pads` and a menu from `drone jet gunship`. Ships need `dock` and a menu from `boat lander submarine frigate`. Each unit keeps its usual level requirement. Never mix the three menus.
- **Airfields.** Start with the airfield model and radius 135. Give `spots` six distinct coordinate pairs within the building radius. The original layout is `[[-22,48],[-22,-48],[30,48],[30,-48],[82,48],[82,-48]]`. Pads, interception and weapons need separate buildings.
- **Coasts.** A dock needs `"site": "shore"`. A rig needs `"site": "deposit"` and `"hull": "ship"`. Give it an income job to earn credits. Use `"site": "coast"` for a building on land near water. These cards only appear on coastal maps. Keep production off rigs and twin barrels off docks.
- **Transport and research.** Ore trucks and freight trucks need separate buildings on land. Give trade three `buy` and three `sell` prices, with a single `lot` size. Use the game's research pairs in level order, `"projects": [["mining","armor"],["loaders","ghost"],["grid","barrels"]]`.
- **Guns.** Pair `look` with `weapon` as follows. Use `cannon` with `shell`, `gatling` with `bullet`, `tesla` with `tesla`, `missile` or `barrage` with `rocket`, `mortar` with `siege`, and `flak` or `skyguard` with `flak`. A gun's `look` describes the shot. The building's `model` describes the building.
- **Targeting.** Choose `["ground"]` (default), `["air"]`, both in priority order, or `["hull"]` alone for ships. Only a cannon aimed at hulls takes `barrels`. Optional `priority` is `heavy` or `scout`. Set `spot` to true to require detection. Keep `minimum` below `range`.
- **Long Barrels.** Any weapon with `minimum` above zero counts as a mortar and gains 15% range from this research.
- **Shots.** Missile, barrage and mortar need `flight` and `splash`. Only these take `salvo`. Flak and Skyguard must aim only at air. Flak needs `splash`. Only Skyguard takes `rounds` and `reload` and needs both. Its reload must be at least its firing interval.
- **Strategic weapons.** `scan.width` is the radius. Set `all` to true for the whole map. Keep `wait` at least as long as `lasts`. A silo's `edge` cannot exceed its center `damage`. Its job's price and alloy buy each replacement missile. `bastion.away` limits how far from the projector you can put a shield. An interceptor spends three rounds on a strategic missile.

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
| `on_event("start", payload)` | Reset mission state here. Read `mode` for `skirmish`, `no_rush` or `classic`. Older modules can still read `wave`, which stays at 1 throughout Skirmish. `phase` is `prep`, or `combat` when a saved game opens during a war or a wave. |
| `on_event("combat", payload)` | A chronological `events` array, before and during combat. Each event is a dictionary with a `type`. Skirmish and the wave modes send different events, listed below. |
| `on_event("cue", payload)` | An interface cue named `select` or `error`. |
| `on_event("menu", payload)` | The page on the screen changed. `page` is its name, and empty while the game runs. `title` is true on the title screen and on the pages over it. |
| `on_event("mute", payload)` | A `muted` boolean. The [sound module](modules/sound/module.gd) joins the `ironvale_audio` group to expose the mute control. |
| `on_event("volume", payload)` | How loud the player wants `music` and `effects`, from 0 to 1. Sent before the first `start` and on every change. |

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

The [music module](modules/music/module.gd) follows the match with these events alone. It joins the `ironvale_music` group, which puts its slider on the **Sound** page, and its `credits()` returns an array of dictionaries with `title`, `author`, `site` and `license` for the page behind it.

To add off-screen shortcuts, join the `ironvale_markers` group in `_ready()` and provide `map_markers(state: Dictionary) -> Array`. Each redraw provides `hq` and `tank` world positions and a `hostiles` array of visible enemy positions. Return dictionaries containing a world `pos`, a short `label` or the `armor` icon, and an optional Godot `Color` in `color`. Ironvale handles clipping, overlap, clicks and camera motion. See the [threat module](modules/threats/module.gd).

## Verify your changes

From the repository root with Godot 4.8 on your path, run both extension suites.

```sh
XDG_DATA_HOME=$(mktemp -d) godot --headless --max-fps 0 --path native --script res://tests/extensions_test.gd
XDG_DATA_HOME=$(mktemp -d) godot --headless --max-fps 0 --path native --script res://tests/pack_buildings_test.gd
```

The suite uses temporary files and isolated settings. Play a game both with and without your extension before you share it.
