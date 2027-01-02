# Extend Ironvale

Add buildings and weapons to a finished game with a JSON pack and a text editor. For custom behavior in the source project, see [Trusted source modules](MODULES.md) or [Contributing](../CONTRIBUTING.md#add-a-building).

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

**Optional healing test.** Select the Barracks and train a Rifle Squad. Choose **Declare War**, send the squad toward the enemy and order it home as soon as it takes a hit. Stop inside the hospital’s ring, away from the Barracks. Look for **Recovering** and watch health rise. Healing is free, even with no credits.

**Make it yours.** Change `name` and `short` inside the building to `Aid Post`, change `price` to `450` and `color` to `f3a154`. Save, rescan and start a fresh Skirmish. Look for the new name, price and orange paint. While experimenting, leave `version` unchanged and old saves will use your new rules. Once others have your pack, raise `version` with every rule change and keep the old folder, because saves will ask for the version they were made with.

### Saves and troubleshooting

- Skirmish identifies this building as `relief.hospital`. Saves record which packs and versions they need, including marked sites, buildings under construction and shots still in flight. The rules come from the installed pack. Give your own pack a unique ID and name before sharing it, and keep both pack and building IDs stable.
- If loading stops, install the requested version or enable the pack on the Extensions page, **Rescan** after file changes and load again. The saved slot and current match are left intact. Install only one version of each pack at a time.
- If nothing shows up, check for an extra folder level, a hidden filename extension or a second pack with the same ID. Use straight double quotes, a comma between fields, and no comments. An error in one building skips its entire pack.
- The Union cannot build from packs. Your own standing orders can build, upgrade and rebuild them. Their work counts in the City Ledger. API 2 buildings stay out of Classic and No Rush. For a weapon that also works in those modes, see [API 1](#manifest-api-1).

## Manifest API 2

Save one UTF-8 file named `extension.json` in a direct subfolder of the Extensions folder. Use real folders and files, without links. Keep the file within 64 KiB and eight nested arrays or objects. Ironvale accepts only the fields below. A pack cannot load scripts, paths or new assets.

| Field | What to put in the file |
| --- | --- |
| `api` | The number `2`. |
| `id` | A unique pack ID such as `relief`. Use 1–32 characters. Start with a lowercase English letter. After that you can also use digits, `_` and `-`. The same rules apply to each building ID. |
| `version` | Three groups of digits separated by dots, such as `"1.0.0"`. Maximum 24 characters including dots. Saves ask for this exact version. |
| `name`, `description` | The pack name and summary on the Extensions page. Use up to 40 and 160 characters respectively. |
| `buildings` | A list of 1–16 buildings. Give each a different ID within this pack. |
| `tips` | Optional list of up to eight player hints, each up to 160 characters. For example, `["Stop wounded squads beside the hospital."]` |

Write all names, descriptions and tips on one line each, without square brackets or spaces at either end. Leave out optional fields you don't need.

### Anatomy of a building

The example contains all required fields. `short` and `group` are optional. You may also set `health`, `prices`, `site` and `hull`.

- **Card.** Use a unique `id` within the pack, a `name` of up to 20 characters, an optional `short` of up to 16, and `text` of up to 160. Give `adds` three lines of up to 80 characters each, one per level. All labels are nonempty single lines without square brackets or spaces at the ends.
- **Menu.** Both `tab` and `class` take `city`, `military` or `defense`. The tab and ascending `order` place the card. Inside Defense and Military it finds its group by itself: a weapon stands under every target in its `aims`, whatever protects under **Protect**, and whatever trains units under **Train**. The class sets starting health to 1,600, 4,000 or 2,000 respectively unless you set `health`. Each upgrade adds 25% of starting health.
- **Construction.** `price` is in credits. A normal crew builds 30 credits of work per second. Upgrades cost 80% and 120% of the original price unless `prices` gives all three costs, starting with `price`. List up to eight different built-in IDs in `needs`. Use `[]` for no prerequisite. `radius` is the footprint and `sight` is visual range in map units.
- **Power.** Positive `power` draws electricity, plus five per upgrade. Zero draws nothing. A negative number supplies power and must match the first value of the `power` job. Use `group` to set power-cut priority. Choices are `production` (default), `guns`, `radar`, `shields`, `research`, `hackers` and `trade`. Weapons, radar and shields automatically use their own groups.
- **Appearance.** `color` takes six RGB hex digits, without a hash. Use `ffffff` to keep the original paint. `model` selects an existing building's appearance. It gives the building no jobs by itself.
- **Numbers on the card.** Give `facts` zero to three pairs such as `["HEAL", "reach"]`. The first item is a label of at most 16 characters. The second is `health`, `power`, `sight` or a numeric parameter of one of this building's jobs. The game reads the value for the current level.

### Models and prerequisites

Use these IDs for `model` and `needs`. The last column marks signs that stay on the model even if you change its jobs. For example, a land gun using `coastal` still shows a ship. The paint on `reactor` covers only a small part of the building.

| Model ID | Building in the game | Sign or marking |
| --- | --- | --- |
| `airfield` | Airfield | Pad markings |
| `barracks` | Barracks | — |
| `barrage` | Rocket Rack | Tank |
| `bastion` | Bastion Projector | House under a dome |
| `bunker` | Bunker | — |
| `bureau` | Signals Bureau | Keyhole |
| `cannon` | Cannon | — |
| `coastal` | Coastal Battery | Ship |
| `depot` | Repair Depot | — |
| `district` | Housing | — |
| `factory` | Vehicle Works | — |
| `flak` | Flak Battery | Aircraft |
| `freight` | Freight Terminal | Trade board |
| `gatling` | Rotary Gun | — |
| `interceptor` | Interceptor Battery | Falling missile |
| `lab` | Research Lab | — |
| `missile` | Missiles | Tank |
| `mortar` | Heavy Mortar | — |
| `offshore` | Offshore Rig | — |
| `power` | Power Plant | — |
| `radar` | Radar Station | — |
| `reactor` | Fusion Reactor | Atom |
| `refinery` | Refinery | — |
| `satellite` | Satellite Station | Satellite |
| `shield` | Shield Array | — |
| `shipyard` | Shipyard | Anchor |
| `silo` | Missile Silo | Rocket |
| `skyguard` | Skyguard Battery | Aircraft |
| `tesla` | Tesla Coil | — |
| `veil` | Veil Tower | Crossed-out eye |
| `yard` | Engineering Yard | — |

You can also use `hq` (Command Center), `wall` (Wall) and `gate` (Gate) in `needs` only. Their placement and controls are special, so packs cannot add them or use their models.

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

Find a job below and copy the object beside a building name as that job’s value. These examples come from the game’s own rules. For example, paste this object as the value of `jobs` to give a building the Cannon’s gun.

```json
{"weapon": {"weapon": "shell", "look": "cannon", "damage": [18, 31, 48], "range": [300, 320, 340], "interval": 0.39, "splash": 0}}
```

When you change jobs, update the card’s `facts` and `adds` too. Use `"facts": []` while testing.

#### `power` generates electricity

- Negative `power` supplies that much electricity. Match the building’s own `power` to the first level.
- Add both `blast` (damage at the center on destruction) and `blast_reach` (radius) to make a generator explode. Selling it is safe.
- **Power Plant** `{"power": [-60, -105, -150]}`
- **Fusion Reactor** `{"power": [-400, -550, -700], "blast": 1500, "blast_reach": 300}`

#### `income` earns credits

- `income` pays credits per minute while working, without a truck.
- **Housing** `{"income": [60, 120, 200]}`

#### `crew` houses troops

- `crew` increases the number of crew available for training units. Construction crews use `builders`.
- **Housing** `{"crew": [6, 10, 15]}`

#### `truck` delivers ore

- Each delivery brings `load` credits and `alloy` units of alloy. Build on land, separate from `trade`.
- **Refinery** `{"load": [90, 122, 158], "alloy": [3, 4, 5]}`

#### `builders` speeds up construction

- `builders` adds construction crews, up to three across your side including headquarters.
- `rate` multiplies construction speed. Only the highest working rate applies.
- **Engineering Yard** `{"builders": 1, "rate": [1.0, 1.25, 1.5]}`

#### `produce` trains units

- `units` lists one to four different unit IDs. Each keeps its normal level requirement. `lines` is the number of units trained at once.
- On land choose from `rifle rocket engineer operator scout tank flaktrack siege`.
- Aircraft require `pads`. Choose from `drone jet gunship`. Ships require `dock`. Choose from `boat lander submarine frigate`. Keep the three menus separate.
- **Barracks** `{"units": ["rifle", "rocket", "engineer"], "lines": [1, 1, 2]}`
- **Vehicle Works** `{"units": ["scout", "tank", "flaktrack", "siege"], "lines": 1}`

#### `mend` repairs vehicles and buildings

- `bays` counts vehicles that can be repaired at once. `reach` sets the radius for repairing nearby buildings. Zero leaves vehicle service available.
- Keep `recover` on a separate building. Both jobs set `reach`.
- **Repair Depot** `{"bays": [2, 4, 6], "reach": [0, 0, 500]}`

#### `recover` heals infantry

- Stationary infantry within `reach` recover health for free. The Vanguard replacement job is reserved for headquarters.
- **Barracks** `{"reach": 200}`

#### `garrison` shelters infantry

- `slots` is the number of squads that can enter. `bonus` adds to their firing range while inside.
- **Bunker** `{"slots": [2, 3, 4], "bonus": 50}`

#### `weapon` fires at enemies

- `damage` is the base hit before armor. At level one a Cannon deals 18 and a Coastal Battery deals 220. Compare `interval` too. It measures seconds between shots or volleys.
- `range` is maximum reach. Keep `minimum` below it to leave a blind spot close to the gun. A positive minimum makes the gun a mortar for Long Barrels research, which adds 15% range.
- `aims` lists targets in priority order. Use `["ground"]` (default), `["air"]`, both in either order, or `["hull"]` alone for ships.
- `priority` favors `heavy` targets (siege vehicles, then tanks) or `scout`. Set `spot` to true to require detection.
- `splash` is the damage radius around a hit. `flight` delays impact in seconds and `salvo` counts shots in a volley. Missile, barrage and mortar require flight and splash. Only these three take salvo.
- `sonar` is submarine detection range. Only a cannon aimed at hulls takes `barrels`. Two barrels give a follow-up shot. Keep them off docks.
- Flak and Skyguard must aim only at air. Flak needs `splash`. Only Skyguard uses `rounds` (magazine capacity) and `reload` (seconds to refill an empty magazine). Supply both and make reload at least as long as interval.

Choose `weapon` for damage type and `look` for how the shot travels and appears. The building’s `model` is independent.

| `weapon` | Allowed `look` |
| --- | --- |
| `shell` | `cannon` |
| `bullet` | `gatling` |
| `tesla` | `tesla` |
| `rocket` | `missile` or `barrage` |
| `siege` | `mortar` |
| `flak` | `flak` or `skyguard` |

- **Cannon** `{"weapon": "shell", "look": "cannon", "damage": [18, 31, 48], "range": [300, 320, 340], "interval": 0.39, "splash": 0}`
- **Coastal Battery** `{"weapon": "shell", "look": "cannon", "aims": ["hull"], "sonar": [0, 600, 600], "barrels": [1, 1, 2], "damage": 220, "range": 900, "interval": 5.0}`
- **Rocket Rack** `{"weapon": "rocket", "look": "barrage", "damage": [48, 82, 127], "range": [510, 530, 550], "interval": 2.65, "splash": 82, "flight": 0.32, "salvo": 3, "priority": "heavy"}`
- **Heavy Mortar** `{"weapon": "siege", "look": "mortar", "damage": [128, 218, 339], "range": [760, 780, 800], "interval": 3.3, "splash": 168, "minimum": 220, "spot": true, "flight": 0.83}`
- **Skyguard Battery** `{"weapon": "flak", "look": "skyguard", "aims": ["air"], "damage": 180, "range": 800, "interval": 0.8, "rounds": [4, 6, 8], "reload": 10}`

#### `shield` protects buildings

- `shield` counts charges. Each absorbs one hit on a building within `range`. A silo missile gets through.
- **Shield Array** `{"shield": [2, 3, 4], "range": [380, 420, 460]}`

#### `radar` detects enemies

- `range` is the radius of radar coverage. Radar and a shield cannot share a building because both set `range`.
- **Radar Station** `{"range": [2100, 2450, 2800]}`

#### `hack` hosts hackers

- `seats` sets how many hackers can work here. `reach` is the maximum distance to their target. It cannot decrease on upgrade.
- **Signals Bureau** `{"seats": [2, 3, 4], "reach": 2400}`

#### `research` unlocks projects

- `projects` must use these three pairs in level order. Each lab can finish one project from each pair. A second lab can finish the other.
- **Research Lab** `{"projects": [["mining", "armor"], ["loaders", "ghost"], ["grid", "barrels"]]}`

#### `veil` conceals friendly forces

- `cover` is the radius hidden from radar and satellite scans. Enemies close enough to see inside can still spot you.
- **Veil Tower** `{"cover": [450, 550, 650]}`

#### `trade` moves alloy by road

- `trucks` sets fleet size. Each trip trades one `lot` of alloy. `buy` is the price paid in credits for a lot, `sell` the credits received.
- Supply three buy and sell prices, one for each level, and one fixed lot size. Use a land site separate from ore trucks.
- **Freight Terminal** `{"trucks": [1, 2, 2], "sell": [120, 120, 140], "buy": [160, 160, 140], "lot": 10}`

#### `pads` houses aircraft

- `pads` counts parking places. Pair with aircraft production. Keep pads, weapons and interception on separate buildings.
- `spots` lists six different parking positions as coordinate pairs relative to the center, all within the building radius. Start with the Airfield model and radius 135.
- `mend` is repair health per second. `arm` gives the rearming time shown on the card. Actual timing comes from the aircraft, 12 seconds for a jet and 15 for a Gunship.
- **Airfield** `{"pads": [2, 4, 6], "arm": 12, "mend": 8, "spots": [[-22, 48], [-22, -48], [30, 48], [30, -48], [82, 48], [82, -48]]}`

#### `dock` services ships

- Use `"site": "shore"` with ship production. `repair` is the health restored per second at the quay.
- For a land building near water use `"site": "coast"` without a dock. Cards with a site requirement appear only on coastal maps.
- **Shipyard** `{"repair": 50}`

#### `rig` occupies an offshore deposit

- Give the building `"site": "deposit"` and `"hull": "ship"`. Add `income` to earn credits. Rigs cannot produce units.
- `burn` counts seconds the site stays on fire after destruction, blocking a replacement.
- **Offshore Rig** `{"burn": 40}`

#### `scan` reveals an area

- `width` is the scan radius. Set `all` to true for the entire map.
- `lasts` is the duration in seconds. `wait` runs from the start of the scan until the next one is available, so it must be at least as long.
- **Satellite Station** `{"width": 450, "lasts": [20, 20, 10], "wait": [90, 60, 60], "all": [false, false, true]}`

#### `silo` launches strategic missiles

- `build` is the time to make a missile in combat. The first comes with the silo. Its job’s `price` and `alloy` pay for each replacement.
- `reach` is the blast radius. Damage falls from `damage` at the center to `edge` at the rim. Edge damage cannot exceed center damage.
- **Missile Silo** `{"build": [300, 240, 180], "damage": 3000, "edge": 600, "reach": 350, "price": 1500, "alloy": 12}`

#### `bastion` projects a protective dome

- `reach` is the dome radius. `away` limits how far from the projector its center can start.
- `lasts` is the duration. The recharge time `wait` starts when protection ends.
- **Bastion Projector** `{"reach": 350, "away": 2400, "lasts": [12, 15, 18], "wait": 240}`

#### `intercept` stops incoming fire

- `reach` is the distance to the predicted impact. `rounds` is ammunition capacity. Each spent round takes `reload` seconds to replace.
- A strategic missile takes three rounds, which nearby batteries can share. A rocket volley, mortar shell or bomb run costs one.
- **Interceptor Battery** `{"rounds": [3, 4, 5], "reload": 20, "reach": 500}`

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
