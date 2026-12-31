# Building a defense network in Ironvale

**Design study.** Start with three decisions. Do I need earlier warning, a way to stop heavy vehicles, or protection when something gets through? A radar station, a rocket battery and an HQ shield each answer a different question. All three can matter against the ground columns Ironvale already simulates.

The comparison below uses [the 0.7 opening build](https://github.com/aboudzein/ironvale/tree/c4c0fe904ea623d4baa56dbf93116da3a35cacb5/native) as its baseline. **Five of the 20 concepts are [playable in 0.8](native/game/defenses.gd)** alongside the three original defenses. These are the Radar Station, Rocket Rack, Shield Array, Rotary Gun and Heavy Mortar. The other 15 are future options. Animation details, upgrade variations and playtests below are design recommendations. See the [live catalog](native/game/catalog.gd) for current rules.

## How to read an attack in 0.8

Scouts head for HQ. A tank can stop and aim for 1.1 seconds, then disable a nearby working defense for two seconds. Each tank has one suppression shot. If two tanks spot the same gun, the second looks for another unclaimed site. Selling the target during aim cancels the attack.

Siege vehicles stop within 360 ground units of HQ. Deployment takes 1.6 seconds, then each shot has a 1.55-second aiming window. Each hit costs one point of HQ integrity or one shield charge. After two shots the vehicle advances and can still inflict five points by breaching HQ. Destroy it during deployment or aim to prevent the next shot.

A shield built during combat comes online at the next wave. Upgrading a shield increases capacity without refilling it in combat. Radar stations detect through fog while powered and unjammed. A radar contact lets a mortar fire at that location. It gives no new building rights.

## What the original outpost offered

The baseline has a **Cannon** for rapid single-target fire, **Missiles** for delayed splash and a **Tesla Coil** for chaining and slowing. The optional [Longbow pack](native/extensions/longbow/extension.json) trades firing speed for range and impact. A second launcher needs a different targeting rule or firing pattern to earn a place beside those choices.

[Scouts, tanks and siege vehicles](native/game/waves.gd) take 1, 2 and 5 integrity points respectively when they reach HQ. Their armor value scales health. The [combat simulation](native/game/combat.gd) models friendly missile flight. In 0.7 hostile vehicles could only deal damage by [breaching HQ](https://github.com/aboudzein/ironvale/blob/c4c0fe904ea623d4baa56dbf93116da3a35cacb5/native/game/mission.gd). That makes a breach shield immediately useful. It also means that an interceptor, a repair yard for damaged buildings and an anti-air weapon each need additional game rules before they can do useful work.

## What the reference games teach

| Design observation | How to apply it in Ironvale |
| --- | --- |
| [Factorio’s developers](https://www.factorio.com/blog/post/fff-410) describe a rocket turret with a minimum range and configurable targeting priorities. Players can choose whether to ignore unlisted targets. | Let a commander reserve volleys for heavy vehicles. Distinguish **Prefer heavy** from **Heavy only**, and label a launcher that is holding fire. |
| [Beyond All Reason’s radar guide](https://www.beyondallreason.info/guide/radar) distinguishes uncertain contacts from identified units. Its [mobile jammer](https://www.beyondallreason.info/unit/corspec) can interfere with radar detection. | Show an unidentified contact until a scout gets eyes on it. Preserve the value of scouting, capturing lookouts and exploring for ore. |
| [StarCraft II’s detection guide](https://news.blizzard.com/en-us/article/4546770/game-guide-detection) gives players fixed, mobile and ability-based ways to reveal concealed units. Its [5.0.14 balance notes](https://news.blizzard.com/en-us/article/24162754/starcraft-ii-5-0-14-patch-notes) tie a shield battery’s starting charge to base proximity. | Make detection available through more than one purchase. Treat the connection between a shield and its protected building as a placement decision. |
| Beyond All Reason distinguishes a [power-hungry shield that only affects certain shots](https://www.beyondallreason.info/unit/legdeflector) from an [automatic interceptor with limited stock](https://www.beyondallreason.info/unit/legabm). | List exactly which threats each device can stop. Show how much protection is left and what must happen before it returns. |
| Ironhide’s guides for Kingdom Rush Battles explain [group damage](https://support.ironhidegames.com/support/solutions/articles/4000223644-dwarven-artillery-skills-breakdown-kingdom-rush-battles-tower-guide) and [visible armor types](https://support.ironhidegames.com/support/solutions/articles/4000223666-armor-types-breakdown-kingdom-rush-battles-guide). | Give different weapons a reason to exist. If a new enemy resists a particular attack, put that information on its inspection card and the wave preview. |
| [Age of Empires IV’s Season Two notes](https://www.ageofempires.com/news/age-of-empires-iv-update-17718/) describe slowing some projectiles and lowering artillery trajectories so players can follow them. | Check each shot at normal zoom and at triple game speed. A player should be able to connect the launcher, flight and impact even after the camera rotates. |
| [Factorio’s official roboport guide](https://wiki.factorio.com/Roboport) describes automatic repairs within a service area when supplies are available. | Give city services a visible boundary, a resource budget and a reason to wait. Let a player see the parts leave the workshop and reach their destination. |

## First three prototypes

These level-one prices use the same credits and grid capacity as the original outpost. The last column gives art direction for making each rule visible.

| Choice | Credits | Power | How it works | What the player sees |
| --- | ---: | ---: | --- | --- |
| **1. Radar Station** | 225 | 15 | Warn about incoming columns beyond normal sight and give the Heavy Mortar a contact. A radar echo alone cannot reveal ore or authorize construction. | A dish turns on a braced tower. Each sweep leaves a fading hollow mark on the minimap. A solid icon replaces it when a scout arrives. |
| **2. Rocket Rack** | 325 | 25 | Give siege vehicles priority over tanks and scouts. Fire three rockets in a salvo. The long reload leaves a window for scouts. Keep standard Missiles as the area weapon. | The pod turns, individual tubes empty in sequence and a loading carriage cycles. A row of lamps shows rounds available. |
| **3. Shield Array** | 325 | 25 | Each generator starts a wave with two charges protecting sites in reach. One charge can prevent a jam or one point of HQ damage. A five-point breach against a single fresh array still costs three HP. | A cable connects the generator to its base. Illuminated segments go dark as charge drains. A short ripple at the point of contact shows the amount absorbed. |

The outpost starts with **850 credits and 50 free power**. All three proposals together need **875 credits and 65 power**. The player can afford any pair immediately. Adding all three requires economic growth and extra grid capacity. A city with no incoming air threats can still use every purchase.

The shield test is about coverage. Place one array near HQ and a second near a group of guns. Compare that with overlapping the two at HQ. A sale, rebuild or upgrade during a wave must never refill a spent charge. Preview which buildings are covered and report **2 of 5 absorbed** after a large breach. Recharging between waves means there is no benefit to waiting at triple speed for extra protection.

## Two more prototypes and fifteen future choices

Each row describes a distinct job. Some can be upgrades or standing orders on an existing structure. This keeps the build menu manageable.

### Ground fire and movement

| Candidate | When to choose it and what limits it | What should move |
| --- | --- | --- |
| **4. Rotary Gun** · Prototype | Frequent scouts are getting past slow weapons. A short reach buys fast fire, scout priority and double damage against scouts. | The barrel cluster spins up, coasts down and vents heat. |
| **5. Heavy gun** | A single siege vehicle survives the opening volley. High impact comes with a slow traverse and poor performance against scattered scouts. | A low armored turret turns under load. Its carriage recoils and returns to battery. |
| **6. Heavy Mortar** · Prototype | Columns bunch at a bend. Delayed area fire needs a spotter or radar at long range. Vehicles inside the minimum range are safe from the mortar. | A launcher elevates and settles. A brief ground marker shows the pending impact. |
| **7. Pulse projector** | Many vehicles cross one small area at once. A periodic slowing field buys time but deals no damage. Only the strongest slow applies. | Hinged emitters spread, pulse across the ground and fold during recharge. |
| **8. Barricade and gate** | The player wants to change the route. A solid wall takes space and must leave every entrance connected to HQ. Gates require separate friendly and hostile passage rules. | Wall segments join at their ends. The gate opens for authorized traffic and displays a clear closed state. |
| **9. Reserve garage** | Two fronts need the same mobile reserve. Dispatch an available squad to a player-marked fallback point, then recall it. The squad cannot cover both fronts at once. | Bay lamps change with assignment. Actual owned vehicles travel between the garage and their post. |

### Sensors, deception and command

| Candidate | When to choose it and what limits it | What should move |
| --- | --- | --- |
| **10. Observation mast** | A remote district needs precise local sight. Cheap and short-ranged, with less coverage than a radar station. | A telescoping mast rises and the optics turn toward a confirmed contact. |
| **11. Survey drone pad** | A distant radar contact needs identification. Only one aircraft can scout at a time and must return to charge. | A drone lifts off, follows its route, lands and connects to a charging arm. |
| **12. Signal jammer** | Future hostile weapons depend on remote tracking. Interrupt their lock temporarily. Enemies with direct sight remain effective. | A bank of aerials pivots outward. Disrupted tracks briefly break into dashes. |
| **13. Decoy station** | Future enemies can choose industrial targets. Draw one attack toward a false signature. An enemy scout can expose it. | Fold-out panels imitate a working plant. A status lamp changes when the decoy is identified. |
| **14. Fire control relay** | Several guns waste shots on the same damaged unit. Coordinate target reservations within a limited radius. Keep local automatic fire available outside the network. | A selector traces participating guns and highlights the current target. Lights blink as assignments change. |

### Air defense, interception and industry

Introduce aircraft in the wave preview before offering the two air defenses. [Beyond All Reason’s flak unit](https://www.beyondallreason.info/unit/armyork) and [air-defense missile battery](https://www.beyondallreason.info/unit/cormadsam) illustrate two useful roles. One punishes a tightly grouped flight. The other can reach farther.

| Candidate | When to choose it and what limits it | What should move |
| --- | --- | --- |
| **15. Flak turret** | Multiple light aircraft cross a local district. Short-range bursts lose value when aircraft spread out. | Twin mounts elevate together. Bursts appear at the aircraft’s height and cast brief light on the ground. |
| **16. Air-defense missiles** | A few high-value aircraft approach across open terrain. Limited ready rounds make swarms expensive to stop. | A tracking head follows the aircraft. An empty pod retracts and a fresh pod locks into place. |
| **17. Point defense** | Future hostile projectiles threaten a small area. It can stop only a few incoming shots per burst and cannot stop vehicle breaches. | The head snaps to a visible incoming projectile. A brief interception flash replaces its ground impact. |
| **18. District shield** | Ranged attacks threaten several neighboring structures. A local energy pool absorbs eligible projectiles. Units already inside can bypass it. | Pylons energize in sequence. The field appears briefly around impacts, then fades to leave buildings readable. |
| **19. Repair depot** | Friendly units or buildings can take persistent damage. Spend alloy on repairs down to the commander’s reserve and pause when supplies run out. | A service vehicle leaves the workshop, works on the damaged asset and returns. |
| **20. Ammunition works** | Advanced weapons consume manufactured rounds. Automatically refill a limited magazine from factory stock. Baseline guns stay usable when the supply line stalls. | Pallets fill on a conveyor, a truck picks one up and the receiving rack visibly refills. |

## How to test the choices

1. **Use the existing ground waves first.** Replay the same outpost on wave 1 for scouts, wave 4 for the first siege vehicle and wave 5 for two fronts. Compare equal spending on a standard battery, rockets and a mixed defense. Record HQ damage, damage absorbed, wasted shots and seconds of advance warning. A weapon that wins every comparison needs a sharper trade-off.
2. **Make the three jobs legible.** Place radar beyond the HQ sight radius on Highland Reach. Verify that a contact can be seen without revealing its model or making unknown terrain buildable. Select a launcher to read its priority and reload. Let one breach exhaust the shield, then check that the next reaches HQ. Save and reload during each state.
3. **Add automation and visible upgrades.** Give the commander a choice of target priority and a reserve policy. Show the reason for inactivity, such as **No heavy targets**, **Reloading**, **No radar contact** or **Alloy reserve reached**. An upgrade should visibly add hardware and change an associated capability. Check short labels and silhouettes at normal zoom, then verify mechanisms close up.
4. **Build new threats alongside their answers.** Give point defense a clearly marked class of interceptable shots. Introduce aircraft with the two air choices, and damageable industrial buildings with repairs. Every new threat needs an affordable response available before it appears. Keep unrelated options out of modes where they have no purpose.

For contributors, [the current extension format](native/EXTENSIONS.md) supports variants of Cannon, Missiles, Tesla Coil, Rocket Rack, Rotary Gun and Heavy Mortar. A new targeting rule, radar contact or shield charge needs simulation support and save validation. Keep that state in the mission, publish events for the 3D client and let packs select tested behaviors through versioned data. The model’s animation should always follow the simulation clock.
