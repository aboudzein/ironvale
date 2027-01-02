# Ironvale

[Play on desktop](#play-on-desktop) · [Skirmish](#play-a-skirmish) · [Buildings](#what-you-can-build) · [How a base works](#how-a-base-works) · [Hackers](#hack-and-be-hacked) · [Aircraft](#fight-in-the-air) · [Ships](#fight-at-sea) · [Strategic weapons](#strategic-weapons) · [Standing orders](#standing-orders) · [Wave modes](#no-rush-and-classic) · [Controls](#controls) · [Maps](MAPS.md) · [Roadmap](ROADMAP.md) · [Make an extension](native/EXTENSIONS.md) · [Architecture](ARCHITECTURE.md) · [Contribute](CONTRIBUTING.md)

![A Vale Command base in Skirmish. The sidebar shows the guns against ground targets, with their damage, range and price](.github/skirmish.jpg)

Ironvale is a 3D real-time strategy game built in Godot, with its source open to read, change and share. Build a base from 32 kinds of buildings, run it with standing orders, hack your rival, bomb them from the air, land behind their lines and destroy the Cinder Union before its missile is ready. It runs offline on Linux and Apple silicon Macs.

To start, choose **New Game → Skirmish → Start with Outpost**. You get a headquarters, a power plant, a refinery with its truck, two guns and your command tank, Vanguard. Nobody attacks until you declare war.

## Play a Skirmish

You lead **Vale Command**. Across the map, the **Cinder Union** has a base of its own: headquarters, power, refinery, barracks, vehicle factory and guns. It pays the same prices as you, needs the same construction crews and can only see what its units see.

1. **Choose how far the rival may grow.** New Game offers Small (8 buildings), Medium (14) and Large (22). The Union never has more than that, so you can take your time before the war.
2. **Build during the ceasefire.** A Barracks trains soldiers. A Vehicle Works builds scouts, tanks and siege vehicles. Housing brings crew and taxes. An Engineering Yard lets you build two things at once.
3. **Put guns where the roads come in.** The Union scouts, raids trucks and then sends an army. Two tanks will not beat it. Walls hold attackers in range of your guns. Once it has an Airfield, you need cover from above too.
4. **Find out what they plan.** A Signals Bureau sends hackers into buildings you have scouted. One who investigates tells you what the next attack aims at and how big it is.
5. **Declare war with Space.** During war, Space sends two armed jets to bomb ground you can see.
6. **Take their base apart.** Their buildings go dark when they lose their power plants. Siege vehicles outrange Cannons and Tesla Coils. Engineers can capture a building below 25% health. The match ends when a headquarters falls.

![Union armor and soldiers breaking into the west side of a walled base](.github/siege.jpg)

Most matches take 15 to 40 minutes. You can save at any point, including in the middle of a battle. Games from earlier versions still open. A Skirmish saved in 0.10 comes back with every building and vehicle at full health.

## What you can build

Each building has three levels. An upgrade adds a job, a bigger number or both, and 25% health. Hover over a card to see what it costs, what it needs and how long it takes.

The sidebar sorts Defense into **Ground**, **Air**, **Sea** and **Protect**, and Military into **Train** and **Support**. Three signs on every gun and every unit that shoots show what it can hit: a tank, a plane and a ship. They are lit if it can and dark if not. Maps without a sea have no ship and no Sea group.

![A line of seven Power Plants in hand. Five are green and will be built, two are red because something is in the way](.github/line.jpg)

Turn a building before you place it, or lay a whole line in one go. Places that don't fit turn red and cost nothing. See [Controls](#controls).

| City | Credits | Needs | What it does |
| --- | ---: | --- | --- |
| Power Plant | 300 | | 60 power, up to 150 |
| Refinery | 1,000 | Power Plant | Sends out a truck. Each load of ore is worth 90 credits and 3 alloy, up to 158 and 5 |
| Housing | 300 | Power Plant | Crew for your units, and taxes |
| Engineering Yard | 1,000 | Refinery | One more construction crew, up to three. Rebuilds what you lose |
| Repair Depot | 800 | Vehicle Works | Repairs 2, 4 or 6 vehicles at once. At level 3 it also repairs buildings nearby |
| Freight Terminal | 800 | Radar Station | Sells 10 alloy for 120 credits or buys 10 for 160. The goods go by road to the edge of the map |
| Fusion Reactor | 2,000 | Research Lab | 400 power, up to 700. Explodes when it is destroyed |
| Offshore Rig | 1,200 | Shipyard, a deposit in the sea | 400, 520 or 660 credits a minute, without a truck |

| Military | Credits | Needs | What it does |
| --- | ---: | --- | --- |
| Barracks | 400 | Power Plant | Rifle Squads, then Rocket and Engineer Squads, then two squads at a time |
| Vehicle Works | 1,000 | Refinery | Scouts, then tanks and Flak Tracks, then siege vehicles |
| Radar Station | 700 | Refinery | Shows movement in the fog and aims your mortars |
| Signals Bureau | 1,200 | Radar Station | Seats for two, three or four hackers. Trains Field Operators, who hack on foot |
| Research Lab | 2,200 | Radar Station, Vehicle Works | One project for each level, for the whole army |
| Airfield | 1,400 | Radar Station, Vehicle Works | Two, four or six pads for drones, jets and Gunships |
| Shipyard | 1,400 | Radar Station, Vehicle Works, a shore | Patrol Boats and Landing Craft, then submarines, then Missile Frigates. Repairs ships at its quay |
| Satellite Station | 2,000 | Research Lab | Shows any place you choose for 20 seconds, every 90 seconds, then every 60. At level 3 it shows the whole map for 10 seconds |
| Missile Silo | 5,000 | Satellite Station | Builds a missile in 5 minutes, then in 4, then in 3. It can hit any place on the map |

| Defense | Credits | Needs | Use it against |
| --- | ---: | --- | --- |
| Cannon | 300 | | Single vehicles |
| Rotary Gun | 250 | | Scouts and soldiers |
| Bunker | 350 | Barracks | Anything your squads can fight. Needs no power |
| Wall | 20 a section | Barracks | Everyone. Drag to draw a line |
| Gate | 150 | Barracks | Everyone except your own units. Goes into a finished wall |
| Flak Battery | 400 | Barracks | Aircraft nearby, several at once |
| Missiles | 500 | Radar Station | Groups on the ground at long range |
| Rocket Rack | 650 | Radar Station | Tanks and siege vehicles |
| Tesla Coil | 700 | Radar Station | Up to three targets at once, which it also slows |
| Heavy Mortar | 800 | Radar Station | Distant groups that a unit or radar has spotted. It can't hit anything close |
| Shield Array | 800 | Radar Station | Each charge absorbs one whole hit on a building it covers, but not a missile from a Silo |
| Veil Tower | 800 | Radar Station | Enemy radar and hackers. It hides what stands in its circle from radar, and breaking in there takes twice as long |
| Skyguard Battery | 900 | Radar Station | Single aircraft from far away. Has four, six or eight missiles and then reloads for 10 seconds |
| Coastal Battery | 900 | Radar Station, a shore nearby | Ships and rigs up to 900 units away, and nothing else. Hears submarines from level 2. Level 3 has a second barrel |
| Interceptor Battery | 1,500 | Research Lab | Bombs, rockets, mortar shells and missiles that would land near it. Has three, four or five rounds |
| Bastion Projector | 3,000 | Research Lab | Everything. Nothing of yours in its circle takes damage for 12, 15 or 18 seconds. Recharges for 4 minutes |

Rifles are good against soldiers and poor against armor. Rockets and shells are the other way round. Siege vehicles do two and a half times their damage to buildings but less than a third to tanks and other heavy vehicles, so send tanks along. Heavy Mortars and Frigates do one and a half times to buildings. Soldiers in a Bunker get a little more range and walk out if it falls.

## How a base works

- **Construction takes time.** A crew finishes about 30 credits of work a second. Your headquarters has one crew and each Engineering Yard adds another. A building site can be attacked. If you cancel one, you get back the part that isn't built.
- **Trucks carry the money.** A refinery earns nothing until its truck unloads. Short, safe roads earn more. A lost truck costs 250 credits to replace. [Watch a trip from the ore field to the refinery](https://aboudzein.github.io/ironvale/harvest.mp4).
- **Power can run out.** When demand is higher than supply, buildings switch off in an order you choose. By default, guns go last. Lose a plant and the base goes dark until you replace it.
- **Damage stays until you repair it.** A full repair costs half the price. Repair Depots, Engineer Squads and the slow headquarters crew all do the work. Soldiers beside a Barracks recover for free.
- **You can seal the base.** Attackers then have to break a wall. Gates open for your units only.
- **Ruins remember what stood there.** With an Engineering Yard, one click rebuilds a lost building in the same spot, facing the same way.
- **Vanguard comes back.** If you lose it, headquarters builds a new one for free in a minute. It collects supply crates and captures lookouts.

- **Research lasts.** Each level of a Lab offers two projects, and you pick one. A second Lab can take the other. What you have finished stays, even if the Lab falls.
- **Freight can be robbed.** A freight truck that is destroyed on the road pays nothing.

## Hack and be hacked

![Lines of light run from a Signals Bureau to five Union buildings](.github/hackers.jpg)

Select a **Signals Bureau**, hire a hacker for 300 credits, pick an operation and click a building you have scouted. The same works on the minimap. A Bureau reaches 2,400 units. A **Field Operator** on foot reaches 700 and has to stand still.

| Operation | Works on | While connected | Found after |
| --- | --- | --- | ---: |
| Investigate | Any building | You see what it makes, their credits and power. You hear of every attack 20 seconds before it leaves: how big it is and where it goes. Every 10 seconds another building of theirs appears on your map | 90 s |
| Siphon | Refinery, Freight Terminal, Offshore Rig | 60 credits move to you every 10 seconds | 45 s |
| Blackout | Power Plant | It gives no power | 20 s |
| Lock | Barracks, Vehicle Works, Shipyard, Signals Bureau | Nothing is made and nobody leaves | 30 s |
| Take over | A powered gun | It fires at its owner | 12 s |
| Open | A gate | It stays open, for both sides | 20 s |
| Defend | Your own base | Break-ins take twice as long and are found twice as fast | Never |

- **Breaking in takes 8 to 15 seconds.** Before war is declared, only Investigate and Defend are allowed.
- **Leave in time.** Red creeps back along the line as they trace you. When it arrives, your hacker is cut off for a minute and your Bureau appears on their map. Leave early and the trace fades.
- **They do it too.** A red outline and an alert show which building they are in. Switch it off and they are out at once, put a hacker on Defend, or find their Bureau and destroy it.

## Fight in the air

![Union jets bomb a base while Skyguards and flak fire back](.github/raid.jpg)

Build an **Airfield** and train aircraft there. They fly straight over walls, hills and water.

| Aircraft | Credits | Alloy | Crew | What it does |
| --- | ---: | ---: | ---: | --- |
| Recon Drone | 250 | 2 | | Watches a place, or the way between two |
| Strike Jet | 900 | 8 | 1 | Drops six bombs in one pass, up to 600 damage, and comes home for more |
| Gunship | 1,100 | 10 | 2 | Stays over a fight and fires rockets for 30 seconds. Needs level 2 |

- **Every aircraft needs a pad.** Ground crew arm a jet in 12 seconds and a Gunship in 15. The lights of its pad turn from red to green. An aircraft that has lost its pad circles for 60 seconds, and if no other pad comes free, it is gone.
- **The airstrike is flown by your jets.** Two of them have to stand armed on their pads. If they are shot down, you have no airstrike until you replace them.
- **Look for the aircraft in a gun sight.** It marks the guns that shoot at nothing else: the Flak Battery, the Skyguard Battery and the Flak Track, which drives along with your tanks. Rocket Squads do full damage to aircraft, and rifles, scouts and Rotary Guns half of theirs. Nothing else aims up.
- **The siren gives you about four seconds.** It names the building that enemy jets and Gunships are closest to. Radar shows you more.
- **They fly too.** The Union waits at least a minute after its first Airfield is finished before it attacks from the air. It goes for what you left uncovered, and stays away from places where it has lost aircraft.

## Fight at sea

![Frigates shell a Union port while two Landing Craft put tanks and siege vehicles ashore beside it](.github/sea.jpg)

**Kestrel Sound** has a sea through its middle. By land you have to go around it and over one of two passes, almost twice as far as straight across. Build a **Shipyard** on the shore, and it builds, launches and repairs your ships.

| Ship | Credits | Alloy | Crew | What it does |
| --- | ---: | ---: | ---: | --- |
| Patrol Boat | 450 | 5 | 1 | Fast and cheap. Finds submarines within 350 units |
| Landing Craft | 500 | 5 | 1 | Carries four squads or vehicles to any beach |
| Submarine | 900 | 10 | 2 | Sinks ships and rigs with torpedoes. Needs level 2 |
| Missile Frigate | 1,400 | 16 | 3 | Shells buildings, guns and ships from 700 units away, if something of yours sees them or has them on radar. Needs level 3 |

- **Land where they don't expect you.** Select soldiers or vehicles and right-click a Landing Craft, or press `J` and click it. They meet it at the nearest beach. Then right-click a beach on the other side. If the craft is sunk on the way, everyone on board goes down with it.
- **Nobody sees a submarine until it fires.** Then it shows for 6 seconds. Patrol Boats find it, and so do Coastal Batteries from level 2.
- **The buoys mark oil.** An Offshore Rig on a deposit earns money without a truck, but it is far from your guns. When a rig is lost, the sea burns for 40 seconds before anyone can build there again.
- **The horn gives you about five seconds.** It names the building that enemy ships are closest to, and never where they are.
- **They sail too.** The Union sends submarines after your rigs and Frigates after your guns, and lands tanks behind your base. If your Coastal Battery sinks a submarine, it comes back with Frigates.

You don't need a single ship to win there. In our tests, matches on Kestrel Sound were won by land alone and by sea.

## Strategic weapons

![A warning counts down the last seven seconds before a missile lands. A shield covers the headquarters, and both sides' next missiles have a clock](.github/warning.jpg)

Five buildings decide a long war. All of them need a **Research Lab**. To use one, select it, press `Enter` and click a place.

- **Missile Silo.** Hits any place on the map. Both sides see its clock, but not where it stands. Launching takes two separate clicks, and standing orders never do it.
- **Interceptor Battery.** Three ready rounds stop a missile, two don't. **Save 3** keeps three back.
- **Bastion Projector.** Nothing of yours under its shield takes damage. **Protect** on the warning puts it where the missile will land.
- **Satellite Station.** Shows any place you choose, and at level 3 the whole map.
- **Fusion Reactor.** As much power as seven Power Plants. It explodes when it is destroyed, so keep it away from your headquarters.

From launch to impact you have 12 seconds. A headquarters at full health survives one missile. The Union builds all five as well.

![A missile has just hit a base. Power plants burn and the headquarters still stands beside a field of glowing cracks](.github/missile.jpg)

## Standing orders

Press **O** and the base looks after itself while you fight.

![The first page of the standing orders, with army targets, building levels, rules and the order of power cuts. A second page is for aircraft, hackers, trade, scans and shields](.github/standing-orders.jpg)

- **Army targets.** Set how many of each unit you want. Losses are replaced until you have them again.
- **Building levels.** Choose the level each kind of building should reach.
- **Rules.** Rebuild losses, repair damage and fill Bunkers. Units below 40% health go home for repairs and then return to their post. You can move that limit or switch it off.
- **Reserves.** Automatic spending leaves alone the credits and alloy you hold back. Replacing a lost ore truck is the one exception.
- **Marked sites.** Press **L** to mark where future buildings go. Drag with `Shift` to mark a whole line. Crews start on them when the money arrives.
- **What goes dark first.** Put the groups in the order you can do without them.
- **Hackers.** Keep one watching the rival and one on defense, cut their power when your attack arrives, and siphon when your bank runs low.
- **Trade and research.** Keep alloy between two numbers, and list the projects you want in order.
- **Aircraft.** Keep a drone over a place you choose. Jets bomb the buildings you have marked, two at a time, and as many as you like stay home for an airstrike.
- **Ships and rigs.** On a map with a sea, set how many of each ship and how many rigs you want. Damaged ships go to the Shipyard by themselves.
- **Scans and shields.** A Satellite Station can watch the rival's headquarters or look ahead of your attacks. A Bastion Projector can cover your headquarters when a missile comes, or your army when it comes under fire.

**Industry**, **Army** and **Defense** fill in sensible targets with one click. The top of the page says what happens next and why something is waiting. Automatic orders cost the same as your own and use the same crews.

## Save and load

Press **P → Save Game** and choose one of [five slots](.github/saved-games.jpg). All modes share them, and the game asks before it replaces a save. **Continue** on the title screen opens the newest one. Save before you leave a mission.

## No Rush and Classic

These modes defend one city against 12 waves from eight directions. Nothing attacks until you press **Space**, and there is no countdown between waves. They keep the rules they had in 0.10, so older cities play on exactly as before.

- **No Rush** adds a working economy. Housing, refineries and factories run between waves, harvesters deliver ore, and standing orders can expand the city for you. [Watch a 29-second time-lapse](https://aboudzein.github.io/ironvale/command.mp4) of a four-site expansion. The middle is sped up 10 times.
- **Classic** pays at the end of each wave. It starts with fixed defenses and one scout.

Buildings and upgrades are ready at once in these modes, and your vehicles can't be damaged. Enemy vehicles behave by type, and hovering over a visible one shows what it's about to do. [Watch a battle on Twin Lakes](https://aboudzein.github.io/ironvale/defense.mp4), staged at wave 12.

- **Scouts** run for headquarters. A Rotary Gun near a tight approach deals double damage to them.
- **Tanks** stop to aim at a working defense and disable it for two seconds, once each. A Shield Array blocks the attempt while it has charge.
- **Siege vehicles** deploy, aim and fire twice before they move on. Destroy them while they deploy.

[Watch a tank roll off the line](https://aboudzein.github.io/ironvale/workshop.mp4) in 18 seconds, or select a Vehicle Works in Skirmish or No Rush and press **I** to look inside.

## Choose or import a map

Press **N** to [survey the battlefield](.github/deployment.jpg) and start anywhere on clear ground, or pick a numbered start. Highland Reach is nine times the size of Twin Lakes. Kestrel Sound has a sea and is for Skirmish only. **Import Map** loads an [Ironvale JSON map](MAPS.md). [Foundry Plains](https://aboudzein.github.io/ironvale/foundry-plains.json) is a good one for building: three starts share a broad, flat plain. Keep the map file installed to open games you saved on it.

## Play on desktop

Both desktop packages run offline and include Godot.

- **Apple silicon Mac** — Extract the locally built Mac zip and open `Ironvale.app`. You can move it to your Applications folder. The build script signs the app for use on your own Mac. It does not notarize it for distribution.
- **Linux x86-64** — Extract the Linux zip and launch `Ironvale.x86_64`. Run `./install.sh` inside the extracted folder to add Ironvale to Applications and install the `ironvale` command for your user.

### Run from source

Use Godot 4.8 Standard. Import [native/project.godot](native/project.godot) in the editor and press **F5**, or run these commands from the repository root.

```sh
godot --headless --path native --import
godot --path native
```

For an offline package, install the matching Godot 4.8 export templates. On a Mac, run `scripts/build-macos.sh` for `dist/Ironvale-macOS-arm64.zip`. On Linux, install the `zip` command and run `scripts/build-native.sh` for `dist/Ironvale-linux-x86_64.zip`. Set `GODOT` to your editor executable if needed.

To reduce scenery and shadow detail, launch with `-- --detail=low`. For example, run `ironvale -- --detail=low` on Linux or `open -a Ironvale --args -- --detail=low` on macOS. The game selects this setting automatically on non-Arc Intel graphics and the llvmpipe software renderer. Use `-- --detail=high` to force full detail. Both settings use the same map and game rules.

Ironvale draws 60 pictures a second while you play, 30 in menus and 15 behind other windows, so a laptop stays cool and quiet. On a faster screen, click **Cool / 60 FPS** on the title screen or in the pause menu to play at the full rate of your display. **Camera Shake** beside it turns off the trembling of the biggest explosions. The game remembers both.

## Controls

These work in every mode unless the table says otherwise. Press **H** in the game for the manual of the mode you're playing.

| Action | Control |
| --- | --- |
| Look around | `WASD`, arrow keys, a screen edge, middle-drag or a trackpad. Scroll or pinch to zoom. `Q` and `R` turn the view. `Home` returns to headquarters. |
| Build | Click a card or press its number, then click scouted ground. Hold `Shift` to repeat. With nothing in hand, `[` and `]` go through the groups of cards. In Skirmish, `Shift` + `1`–`7` opens one: City, Train, Support, Ground, Air, Sea or Protect. `Esc` or right-click cancels. |
| Turn a building | With a card in hand, `[` and `]` turn it by 45°. Or hold the left button and drag to point its front at the pointer. It stays that way for the next building. An arrow shows where units come out. It is amber when the front is blocked and they have to use another side. Before you deploy, the same turns your headquarters on the map. Skirmish only. |
| Lay a line | Hold `Shift` and drag. One crew builds the whole line, and you pay for it up front. `Alt` + `Z` and `Alt` + `X` change the gap for that kind of building. Skirmish only. |
| Draw a wall | Pick **Wall** and drag. Place a **Gate** on a finished stretch. Skirmish only. |
| Select | Click, or drag a box. `Shift` adds and removes. `T` selects Vanguard and `G` the army. In Skirmish, double-click picks every unit of that kind in view. What you select lights up for a moment and shows its health bar. Point at an enemy or hold `Alt` to see how far a selected unit shoots. |
| Groups | `Ctrl` + `1`–`9` saves the selection and `Alt` + the number recalls it. Press it twice to go there. Skirmish only. |
| Move and attack | Right-click ground, a target or the minimap. |
| Fight along the way | `V`, then click. Skirmish only. |
| Fly and sail | `Z` and two clicks patrol between them, for aircraft and ships. `,` sends aircraft home. `.` marks a building for your jets. Skirmish only. |
| Hold, enter, repair, capture | `X`, `J`, `K`, `Y`. Any squad can enter a Bunker, and any ground unit a Landing Craft. With Landing Craft selected, `J` unloads them. Repairs and captures need Engineers. Skirmish only. |
| Train | `B` picks the next building that trains units. Click a unit card. In Skirmish, right-click ground to set where its new units gather. |
| Upgrade | `U` upgrades the selected buildings or refits the selected unit. |
| Hack | With a Signals Bureau or a Field Operator selected, `1`–`7` pick an operation and `8` leaves. Then click a target. `Shift` keeps the operation for the next free hacker. Skirmish only. |
| Look inside | `I` moves close to the selection and back. |
| Scan, launch, protect | `Enter`, then click. A missile needs a second click on its mark. With units selected, `Enter` puts a shield over them. Skirmish only. |
| War | `Space` declares war, then sends two armed jets where you click. In No Rush and Classic it starts the next wave and calls one airstrike in each. |
| Alerts | Click one to go there, or press `Backspace` for the newest. Skirmish only. |
| Standing orders · ledger · mark sites | `O` · `C` · `L` |
| New game · speed · mute · pause | `N` · `F` · `M` · `P` |
| Music and effects | **Sound** on the title screen or in the pause menu sets how loud each is and names the musicians. `M` turns everything off and on. |
| Manual · extensions · fullscreen | `H` · `E` · `F11` |

## Make an extension

With a text editor you can add a building of your own. A pack is one JSON file that gives it a price, its looks and any job in this game, from healing squads to launching missiles. The [guide](native/EXTENSIONS.md) takes you from an empty folder to a Field Hospital in your base.

To try a finished pack, choose **Extensions → Open Folder** and copy the whole [relief](examples/relief/) folder there. Then choose **Rescan → Done** and start a Skirmish. The Field Hospital is under City.

Packs hold data and never run code. Your packs are yours, and you may sell them.

To add a building to the game itself, write one rules file and one model file. See [Contributing](CONTRIBUTING.md#add-a-building).

## Development

Run `scripts/test-native.sh` for every suite, or `scripts/test-changed.sh` for only those that your change can affect. The complete list covers the rules of all three modes, saves from earlier versions, the Union's decisions, full matches, models, the sidebar at six window heights and a clean copy of the game without extensions. The [architecture guide](ARCHITECTURE.md) maps features to folders. See [Contributing](CONTRIBUTING.md) for the workflow.

The [earlier browser prototype](https://aboudzein.github.io/ironvale/) remains playable. It has separate browser saves and its own TypeScript runtime. With Node.js 22.18 or newer, use `npm ci` and `npm start` to run that version.

## License

Ironvale is free to play, change and share, but not to sell, under the [PolyForm Noncommercial license](LICENSE). **Your extensions are yours.** Do whatever you want with them, including selling them. Version 0.13.0 and earlier stay under the MIT license. The [asset notes](assets/README.md) document the original generated terrain, sprites, fonts and synthesized effects, and name the source of every piece of [music](assets/README.md#music), with one song that was written for the game. Barlow and Barlow Condensed use the [SIL Open Font License 1.1](native/assets/fonts/OFL.txt). Desktop packages include the Godot Engine and third-party notices.
