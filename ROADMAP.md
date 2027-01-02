# Ironvale roadmap

The player commands a base that keeps working while they scout, plan and fight. Every recurring task gets a clear goal, spending limits, a reason when it stops and a manual override.

## From 12 buildings to 32

Skirmish grew from 12 placeable buildings to 32 over five releases. Each release added a way to attack and its answer at the same time. Both sides got every building.

| Release | What the player gets |
| --- | --- |
| **0.11 · A base worth defending** · done | Buildings that rise, burn, fall and get rebuilt. Soldiers, Bunkers, walls and gates, an Engineering Yard, a Repair Depot, and a rival with a real base under the same rules |
| **0.12 · Hackers** · done | A Signals Bureau whose hackers investigate, steal, black out, lock and take over. A Veil Tower that hides your base. A Research Lab and a Freight Terminal. The Union uses all of them |
| **0.13 · Air** · done | An Airfield with drones, jets and Gunships. Flak Batteries, Skyguard missiles and a flak vehicle that can keep up with your tanks. An airstrike flown by your own jets, and a rival that flies as well |
| **0.14 · Sea** · done | Kestrel Sound, a map with a sea. A Shipyard with Patrol Boats, Landing Craft, submarines and Missile Frigates, a Coastal Battery and an Offshore Rig. A rival that hunts rigs, shells coasts and lands behind your base |
| **0.15 · Strategic weapons** · done | A Fusion Reactor, a Satellite Station, a Missile Silo and the two buildings that stop it, an Interceptor Battery and a Bastion Projector. Extensions can add buildings with the jobs of the game's own |

From 0.14 on, Ironvale is free to play, change and share, but not to sell. Your extensions are yours. Versions up to 0.13.0 stay under the MIT license.

A release is finished when two computer commanders play full matches with it on every map, saves from every earlier version still open, and a game saved in the middle of any job continues exactly as if it had never been saved.

## After that

- [ ] Support several opponents and factions with their own strengths. Test allied targeting and ownership before networked multiplayer.
- [ ] Add a separate Living World mode. Return to a named empire after a fresh skirmish with its territories, industry and relationships intact.
- [ ] Choose a preferred deposit for each refinery and set a minimum stockpile.
- [ ] Draw distant squads and effects more cheaply, and check that camera movement leaves battles unchanged.
- [ ] Isolate terrain per match, so that one process can run several.

100,000 moving units is a long-term research target. We have no measured capacity claim for it. See [the architecture](ARCHITECTURE.md) for the current boundaries and [contributing](CONTRIBUTING.md) for the test commands.

## Done so far

**Skirmish**

- [x] Build under a ceasefire with no timer, declare war and win by destroying the rival headquarters.
- [x] Face a rival that pays the same prices, sees only what its units see, scouts, raids, attacks in groups, retreats and rebuilds. Choose how large its base may grow before war.
- [x] Lose and repair things. Every building and unit has health. Damage shows as soot, fire and smoke, and buildings fall into ruins you can rebuild.
- [x] Run low on power. Buildings switch off in the order you choose and come back when supply does.
- [x] Turn buildings in steps of 45 degrees before you place them, and lay several in one line.
- [x] Seal the base with walls and gates, put squads in Bunkers and capture weakened buildings with Engineers.
- [x] [Hack](README.md#hack-and-be-hacked) what you have scouted: read the next attack, take credits, cut power, lock factories, turn guns and open gates. Get traced if you stay too long, and defend against the same.
- [x] Research upgrades for the whole army and trade alloy by road.
- [x] [Fly](README.md#fight-in-the-air) drones, jets and Gunships from pads that arm and repair them, and shoot theirs down.
- [x] [Sail](README.md#fight-at-sea) on maps with a sea: land troops, hide submarines, shell coasts and pump oil.
- [x] Race for [a missile](README.md#strategic-weapons) whose clock both sides can see, shoot it down or sit it out under a shield, and scan any place from orbit.
- [x] Give [standing orders](README.md#standing-orders) for army targets, building levels, repairs, rebuilding, retreat, reserves, hackers, trade, research, aircraft, ships, scans and shields.
- [x] Save and load at any moment, and open Skirmish games from every version since 0.10.

**No Rush and Classic**

- [x] Defend a city against 12 waves of [scouts, tanks and siege vehicles](native/game/behavior.gd) that decide for themselves.
- [x] Follow a harvester, see it fill and tip its bed, and collect payment on delivery.
- [x] Watch [vehicle assembly](.github/assembly.png), inspect models and pay for field refits.
- [x] Use [five of the 20 defense concepts](DEFENSES.md) with three visible levels each.
- [x] Keep older saves replaying exactly as they did.

**Everywhere**

- [x] Choose a site on Twin Lakes, Highland Reach or Kestrel Sound, or load [local maps](MAPS.md) from JSON.
- [x] Mix saved games from all modes in five slots.
- [x] Add buildings and weapons with [JSON packs](native/EXTENSIONS.md) and behavior with trusted modules, and run without either.
- [x] Hear music that follows the match, with a volume of its own.
- [x] Run on Linux and Apple silicon from a clean build.
