# Ironvale

[Play on desktop](#play-on-desktop) · [Skirmish](#command-a-faction) · [Defenses](#read-an-attack) · [Harvesters](#follow-a-harvester) · [Standing orders](#standing-orders) · [Build a city](#build-a-city) · [Controls](#controls) · [Maps](MAPS.md) · [Roadmap](ROADMAP.md) · [Make an extension](native/EXTENSIONS.md) · [Architecture](ARCHITECTURE.md) · [Contribute](CONTRIBUTING.md)

![Ironvale main menu with an ore harvester working outside a Highland Reach refinery](.github/main-menu.jpg)

Ironvale is an open-source 3D strategy and tower defense game built in Godot. Explore the [shoreline of Twin Lakes](.github/shoreline.png), develop a city and field an army. Fight a rival base in Skirmish or defend against 12 waves in No Rush and Classic.

Choose **New Game → Highland Reach → Skirmish → Start with Outpost**. Highland Reach has nine times the area of Twin Lakes. You can pick one of four suggested HQ sites or start anywhere on clear terrain. Starting with the outpost gives you a working refinery from the first second.

## Command a faction

You lead **Vale Command**. Across the map, the **Cinder Union** has a headquarters, a refinery and a vehicle factory. The red diamond previews the rival HQ for your chosen start. The rest of the base stays hidden until you scout it.

1. **Build during the ceasefire.** There is no timer. Place Vehicle Works, upgrade it once and train two tanks. Defend your HQ before moving out. The Union earns credits and alloy and can park six completed vehicles.
2. **Declare war** on the right or press **Space**. The rival sends its reserves first, then vehicles it can afford to manufacture. A lull gives you time to regroup. The war continues until a headquarters falls.
3. **Go on the offensive.** Select units with a drag box, **T** for Vanguard or **G** for the trained army. Click **Rival HQ**, then right-click the red diamond. The group finds firing positions. A new target becomes the priority for friendly vehicles in range.
4. **Choose your target.** Destroy the refinery to stop new income. Destroy the factory to stop production and HQ repairs. Vehicles already built can still fight. Destroy the HQ to win. If your own HQ falls, you lose.
5. **Use support.** During war, press **Space** and click visible ground for an airstrike. It recharges in 60 seconds. Shield arrays recover one charge every 30 seconds.

Hover over the scouted factory to see what it’s building and which vehicles are in reserve. In this match the line has stopped because all six spaces are full. Even if you knock out the factory now, those six vehicles can still roll out.

![Vanguard scouting the Cinder Union factory, HQ and refinery during a ceasefire on Highland Reach](.github/cinder-union.jpg)

**Pause → Save Game** keeps the ceasefire or active war, including both economies, orders and units. **New Game** starts a separate match. This first opponent follows a fixed production plan and uses role-specific vehicle tactics. Player vehicles do not yet take damage. Persistent worlds, multiple AI rivals and multiplayer are on the [roadmap](ROADMAP.md).

## Read an attack

[Watch a battle on Twin Lakes](https://aboudzein.github.io/ironvale/defense.mp4). This staged demonstration starts at wave 12 with all five new defenses in place. It runs at normal speed. Hover over a visible enemy to read its order. A dashed line shows its target. Radar contacts stay anonymous until someone has direct sight.

![A siege vehicle aims at headquarters while a tank disables the radar on Twin Lakes](.github/defense.jpg)

- **Scouts** run for headquarters. Guard tight approaches with a **Rotary Gun**. It prioritizes scouts and deals double damage to them.
- **Tanks** stop to aim at an active defense. Each tank can disable one site for two seconds. A **Shield Array** starts each wave with two charges at level one. Each charge blocks a disable attempt or one point of HQ damage within coverage.
- **Siege vehicles** deploy, aim and fire twice before advancing again. A **Rocket Rack** favors siege vehicles and fires a three-rocket salvo. Hit the gun during deployment or aim to stop an incoming shot.
- **Radar Stations** spot distant columns for **Heavy Mortars**. Mortars can fire at unseen contacts, with a blind spot inside 220 ground units. Send a scout to reveal the terrain for construction.

In Skirmish or No Rush, open **Defense** on the right and use `[` and `]` to page through the cards. The original Cannon, Missiles and Tesla Coil are still available. Each of the eight core defenses has three levels. See the [20-option defense study](DEFENSES.md) for the five additions and fifteen future possibilities.

## Follow a harvester

[Watch a trip from the ore field to the refinery](https://aboudzein.github.io/ironvale/harvest.mp4). Click the yellow truck and press **I** to follow it. The cutter lowers, the belt feeds the bed and the truck returns to tip its load onto the receiving grate. Press **I** or **Esc** to return. Click its refinery for the route, cargo level and delivery count. The city ledger (**C**) separates regular production from ore receipts.

Each player refinery in Skirmish or No Rush sends out one harvester even when automatic spending is off. A level 1 load is worth **55 credits and 2 alloy**. Level 2 pays **75 and 3**, and level 3 pays **100 and 4**. The stockpile changes when unloading finishes. Short journeys pay more often. Deposits can supply multiple refineries and currently never run out.

Explore to find ore. Building across a route sends the truck around the obstruction. If the route is sealed, the truck waits until you open a path or discover an accessible deposit. The refinery keeps its regular ten-second output. Selling the refinery retires its truck and forfeits any undelivered load.

## Standing orders

In **Skirmish** and **No Rush**, command the city by setting spending priorities, marking future building sites and choosing the army you want. [Watch a 29-second time-lapse](https://aboudzein.github.io/ironvale/command.mp4) of a four-site expansion, from marking the ground to the arrival of the sixth vehicle. The middle of the recording is accelerated 10×.

![The standing orders console with an army goal, upgrade levels and protected reserves](.github/standing-orders.png)

**Try a hands-off buildup from the starting outpost.**

1. Press **L**. Choose **Vehicle Works** and click explored ground with space around its doors. Choose **Housing** and click a second site. You can [mark up to 24 sites](.github/build-plan.png) before you have the money. Each card stays active for repeated placement. Click the active card again, then click a marker to remove it.
2. Press **O** or click **Orders** on the right. Choose **Army**. The preset turns on automatic spending and sets a force of two scouts, three tanks and one siege vehicle. It also authorizes factory, power, housing and refinery upgrades. You can change any target.
3. Keep **300 credits** available for emergency defenses, or set your own credit and alloy reserves. Choose **Set Point** and click explored open ground for new vehicles to assemble there. The city resumes. Press **F** to speed it up.
4. Scout with Vanguard while the city grows. Press **O** again to see the last purchase, what's waiting and which targets are met. The console pauses the simulation while you make changes. Switching automation off stops new purchases. Paid work finishes, and the rally point stays active until you clear it.
5. Press **Space** when ready to declare war in Skirmish or start a wave in No Rush. The city follows your standing orders during combat too. Use **P → Save Game** to keep your orders, marked sites, queues and rally point.

**Industry** favors economic upgrades. **Defense** strengthens power plants and towers. Each preset replaces the previous upgrade and force targets and keeps your reserves, marked sites and rally point. **City** or **Army** decides who gets the first chance to spend. Manual purchases can use reserves. All factories count both deployed and paid vehicles toward the same targets. Lowering a target keeps existing units and orders intact.

## Build a city

**No Rush** opens with a working outpost, Vanguard and 850 credits. Nothing attacks until you start a wave. There is no countdown between waves. Press **C** to inspect your [city ledger](.github/ledger.png).

1. **Start production.** In the City tab, choose Vehicle Works (400 credits) and click clear ground. Leave room around the doors. Click Scout to start the line. Every factory runs its own queue of up to five vehicles.
2. **Grow the city.** Housing brings tax income and crew. Power plants expand the grid. Refineries supply credits and alloy. Build near gold ore to shorten your supply lines. Service roads appear automatically between nearby economic buildings. They do not restrict movement.
3. **Upgrade.** Select a building and hover over Upgrade to see the next tier. A level-two factory unlocks tanks, and level three unlocks siege vehicles. Upgrades speed up queued work. Orders reserve credits, alloy and crew immediately. Undo Last refunds the newest order.
4. **Command your army.** Press **G** and right-click a flank. Scouts reveal ground, tanks hold approaches and siege guns hit groups. Vehicles fire automatically. Vanguard can collect supply crates worth 100 credits and capture permanent lookouts.
5. **Save your game.** Press **P → Save Game** and choose one of [five local slots](.github/saved-games.jpg). You can save during combat in all three modes. Occupied slots ask before replacing a game. Older cities appear in slot 1. **Continue** loads the most recent save. **Load Game** opens the full list from the title screen or the pause menu. Save before leaving a mission to keep your progress.

### Watch a tank roll off the line

[Watch the 18-second gameplay clip](https://aboudzein.github.io/ironvale/workshop.mp4) or try it in your own city. Select a Vehicle Works, then press **I** to look inside. Upgrade it with **U** and queue a tank. The roof opens, the arms weld the hull and the crane lowers the turret. You can watch the [assembly line](.github/assembly.png) while the rest of the city keeps working. Press **I** again to return.

Select a trained vehicle and press **U** to refit it in place. A service rig replaces its armor in stages. Mark II takes four seconds and Mark III takes six. The vehicle stays still and cannot fire during the work. Each mark adds 30% of base damage and 10% of base range. Building upgrades take effect on purchase while construction plays out.

### Choose or import a map

Press **N** to [survey the battlefield](.github/deployment.png). Use the arrows to choose Twin Lakes or Highland Reach. The larger region has nine times the playable area and four numbered starts. Use **Import Map** to load a new [Ironvale JSON map](MAPS.md). This version is single-player. Keep the original map file installed to resume its cities.

For a broad, flat building area, download [Foundry Plains](https://aboudzein.github.io/ironvale/foundry-plains.json) and load it with **N → Import Map**. Its three starting sites share a broad plain. The outpost refinery is close to ore.

Choose a clear HQ site and **Deploy HQ** to start with Vanguard and 1,800 credits, or use **Start with Outpost**. Wave modes use eight enemy approaches. Skirmish routes attackers from the rival factory. **Classic** keeps the original wave payouts, starting defenses and single scout. All three modes support removable weapon packs.

## Play on desktop

Both desktop packages run offline and include Godot.

- **Apple silicon Mac** — Extract the locally built Mac zip and open `Ironvale.app`. You can move it to your Applications folder. The build script signs the app locally for use on your own Mac. It does not notarize it for distribution.
- **Linux x86-64** — Extract the Linux zip and launch `Ironvale.x86_64`. Run `./install.sh` inside the extracted folder to add Ironvale to Applications and install the `ironvale` command for your user.

### Run from source

Use Godot 4.8 Standard. Import [native/project.godot](native/project.godot) in the editor and press **F5**, or run these commands from the repository root.

```sh
godot --headless --path native --import
godot --path native
```

For an offline package, install the matching Godot 4.8 export templates. On a Mac, run `scripts/build-macos.sh` for `dist/Ironvale-macOS-arm64.zip`. On Linux, install the `zip` command and run `scripts/build-native.sh` for `dist/Ironvale-linux-x86_64.zip`. Set `GODOT` to your editor executable if needed.

To reduce scenery and shadow detail, launch with `-- --detail=low`. For example, run `ironvale -- --detail=low` on Linux or `open -a Ironvale --args -- --detail=low` on macOS. The game selects this setting automatically on non-Arc Intel graphics and the llvmpipe software renderer. Use `-- --detail=high` to force full detail. Both settings use the same map and game rules.

## Controls

| Action | Control |
| --- | --- |
| Standing orders | `O` opens the console. Set force and upgrade targets, reserve resources, or send new vehicles to a rally point. |
| Plan construction | `L` toggles planning. Select a card and click to mark a site. `Esc` or right-click leaves planning. |
| Save or load | Press `P` and choose **Save Game** or **Load Game**. |
| Follow a harvester | Click its yellow truck and press `I`. |
| Choose a new HQ | Press `N` or open **New Game** from the pause menu. Deploying replaces the current game. |
| Explore | Middle-drag, Alt-drag, move to a screen edge, use `WASD` or the arrow keys, or pan on a trackpad. Scroll or pinch to zoom around the pointer. |
| Rotate | Press `Q` or `R` to turn the view by 45°. Radar stays north-up. |
| Jump to a flank | Click the minimap or a threat marker. Press `0` or `Home` to return to HQ and reset the view. |
| Scout | Press `T` to select Vanguard. Right-click terrain, a lookout, a supply crate or the minimap. Vanguard fires automatically. |
| Build | Click a card or use its number key. Place on explored land. Trees and brush clear automatically. Water, rock, resources, occupied ground and access to HQ still matter. Hold `Shift` to repeat. Use `[` and `]` for other pages. |
| City economy | `C` opens or closes the ledger. |
| Production | `B` selects the next factory or places your first. Use `1`–`3` while a factory is selected to queue vehicles. |
| Select or deselect | Left-click a unit or building to select it. Click empty ground or the sole selected unit again to deselect. Existing movement orders continue. |
| Select a group | Left-drag a box. Vehicles, including Vanguard, take priority. Box buildings alone to select several. Shift-drag adds to the group, Shift-click toggles a member. |
| Command vehicles | Press `G` for all trained vehicles. Right-click terrain or radar to move your selection. |
| Inspect | Select one vehicle or building, then press `I` to move close. Press `I` again or `Esc` to return. |
| Upgrade or sell | `U` upgrades the selected buildings together or refits one trained vehicle. Improve Vanguard by upgrading HQ. Sell buildings individually. |
| Engage | Press `Space` to declare war in Skirmish or launch the next wave in No Rush and Classic. |
| Attack a base | Select vehicles and right-click the rival HQ or a scouted structure. Use **Rival HQ** to find the objective. |
| Call an airstrike | Press `Space` in combat, then click the target. Skirmish requires direct sight and recharges in 60 seconds. Other modes grant one strike per wave. |
| Cycle game speed · mute · pause | `F` · `M` · `P` |
| Cancel a selection or pause | `Esc` |
| Field manual · extensions · fullscreen | `H` · `E` · `F11` |

## Make an extension

Press **E → Open Folder**. Copy the whole [harbor](examples/harbor/) folder there. Select **Rescan**, then **Apply & Restart** and confirm. Find the Watchtower under Defense. Use the next page if the first is full. From the title screen, choose **Extensions → Rescan → Done** and start a new game. Edit its cost or range in `extension.json` and rescan to try your own balance.

Player packs provide weapons and field tips using validated JSON. Trusted GDScript modules can add custom behavior from the source project. See the [extension guide](native/EXTENSIONS.md) for the API, examples and safety boundaries. The mission also runs with every optional feature removed.

## Development

Run `scripts/test-native.sh` for automation, ore routes, economy, army, saved games, combat replay, model, simulation, map, terrain, extension, selection, controls and core-only checks. The [architecture guide](ARCHITECTURE.md) maps features to folders. See [Contributing](CONTRIBUTING.md) for the workflow.

The [earlier browser prototype](https://aboudzein.github.io/ironvale/) remains playable. It has separate browser saves and its own TypeScript runtime. With Node.js 22.18 or newer, use `npm ci` and `npm start` to run that version.

## License

Ironvale uses the [MIT license](LICENSE). The [asset notes](assets/README.md) document the original generated terrain, sprites, fonts and synthesized effects. Barlow and Barlow Condensed use the [SIL Open Font License 1.1](native/assets/fonts/OFL.txt). Desktop packages include the Godot Engine and third-party notices.
