# Contributing to Ironvale

Start with [desktop setup and controls](README.md#play-on-desktop). A useful bug report includes the game version, operating system, active packs, mode, match time or wave number, buildings and upgrades, steps to reproduce and what you expected to happen. A saved game helps most.

## Choose a home for your feature

Use a [JSON pack](native/EXTENSIONS.md) or [trusted source module](native/MODULES.md) for removable features. If your building only needs jobs the game already has, a pack is enough. The [architecture guide](ARCHITECTURE.md) covers the game rules, client, extension kernel and launch sequence. Keep presentation out of the simulation. Put tests alongside the relevant suite under `native/tests/`.

## Test a change

With Godot 4.8 on your path, run these from the repository root.

```sh
scripts/test-changed.sh
godot --path native
```

**[test-changed.sh](scripts/test-changed.sh) runs only the suites that your change can affect.** It looks at everything since your branch left `main`, committed or not. `test-changed.sh COMMIT` looks only at what came after that commit, for example the last one you tested, and `--list` says which suites it would run and why. A change to a sound needs about 12 suites, one to the sidebar 10, one to a model 35. A rule of the game reaches about 75 of the 105, because nearly every battle uses it.

| When | What to run |
| --- | --- |
| While you work, and whenever you hand your work over | `scripts/test-changed.sh` |
| Once, on the exact commit that gets published | `TRACE=1 scripts/test-native.sh` on Linux, which needs `strace` |
| On the Mac, before the install | `scripts/test-native.sh` |

[test-native.sh](scripts/test-native.sh) is the complete list. It checks dependency direction, runs the gameplay and client suites, runs a campaign with only rules, contracts and maps present, imports a clean desktop copy without packs or source modules, and then adds one building to that copy.

Both run several suites at once, by default half as many as your computer has processors, and each one gets its own folder for saves and settings. `JOBS=1` runs one at a time and `LOGS=folder` keeps the log of every suite. Set `GODOT` to an alternate editor executable if needed. For packaging changes, run `scripts/build-macos.sh` on Apple silicon or `scripts/build-native.sh` on Linux and test the extracted game.

**How the choice is made.** [affected.gd](scripts/affected.gd) follows the text from each suite to every file it names, and on from there. A path with a gap such as `"res://client/models/units/%s.gd"`, or a whole folder, stands for everything that fits, so a new model or rule is found as well. When in doubt a suite runs: a file that nobody names, the project settings and the test scripts run them all. If your code builds a path from pieces, keep the folder in one string. `TRACE=1` records which files each suite really opens, and fails if the text didn't say so.

Try an extension with a new skirmish, disable it, then start another. Check that changes never rewrite a battle in progress. For a balance change, describe the trade-off and give a reproducible build order or automated test. For a layout change, check a windowed game and fullscreen. Try a custom HQ, rotate the camera and check selection, construction, radar and fog alignment.

For the earlier browser prototype or shared artwork, also run `npm ci`, `npm run check`, `npm test`, `npm run build` and `npm run build:core`. Open the standalone files in `dist/` offline and play the affected scenario.

## Measure simulation cost

Use the same editor, machine and power settings across revisions. Run the test script first to import native resources.

```sh
godot --headless --path native --script "$PWD/scripts/benchmark-native.gd"
```

For Skirmish, run [benchmark-skirmish.gd](scripts/benchmark-skirmish.gd) the same way. It times every tick of a battle between two sides with 60 buildings and 300 units each.

For the wave modes, the first line of results covers up to 3,600 ticks of wave 12 on Highland Reach with no extra orders. The CSV rows give median microseconds for 15 timed samples after two warmups. At each size, the march moves one mixed hostile column. The sight tests update one scout or every friendly vehicle by one cell, then time a full visibility rebuild separately. The two combat tests run an equal number of friendly and hostile vehicles on distant fronts or in close combat with weapons ready. Setup and resetting the close fight happen outside the timers.

To see what a player feels, run [benchmark-frames.gd](scripts/benchmark-frames.gd) in a real window. It draws two bases of 60 buildings with 150 units each, at peace and at war, and prints how long whole frames take. [benchmark-field.gd](scripts/benchmark-field.gd) and [benchmark-console.gd](scripts/benchmark-console.gd) split the battlefield and the sidebar into their parts without a display.

Treat each column as a separate workload. The headless timings exclude rendering, input and route planning. Use the correctness suites to compare results. Machine-specific timing thresholds do not gate a change.

## Add a building

A Skirmish building is two files with the same name. Nothing else changes. The card, its hint, the selection panel, standing orders, saves and the Union's paint all come from them. The Union's commander only builds what its [growth plan](native/game/skirmish/commander/base.gd) lists, so add the name there if the rival should use it.

1. **Write the rules** in [native/game/structures](native/game/structures/). The [Engineering Yard](native/game/structures/yard.gd) is a short one to copy. `price` sets the build time too, at 30 credits of work a second. `needs` lists the buildings that must stand first. `adds` is one line of text for each level. `jobs` says what it does, with one number or a list of three, one for each level.
2. **Pick its jobs.** `power`, `income`, `crew`, `truck`, `produce`, `builders`, `mend`, `garrison`, `weapon`, `shield`, `radar`, `recover`, `hack`, `research`, `veil`, `trade`, `pads`, `dock`, `rig`, `scan`, `silo`, `bastion`, `intercept`, `wall` and `gate` are ready to use, and a building can have several. Most are a small file in [native/game/skirmish/jobs](native/game/skirmish/jobs/). The [building schema](native/contracts/building_schema.gd) lists the parameters of each job and how large they may be. A building that does something new needs a new job there and its limits in the schema.
3. **Build the model** in [native/client/models/structures](native/client/models/structures/), with its front along positive Z. The player can turn it. `parts(level, team)` returns its meshes and `animate(model, time, state)` moves them. The result must depend only on `time` and `state`, so that a paused or loaded game shows the same picture. The model library paints the Union's version.
4. **Look at it** with the gallery below, then run `scripts/test-native.sh`. The [catalog suite](native/tests/skirmish_catalogs_test.gd) checks the rules file and the [library suite](native/tests/library_test.gd) checks the model. The [last step](native/tests/skirmish_addition_test.gd) of the script adds a building to a copy of the game in just this way and plays with it.

Units work the same way in [native/game/units](native/game/units/) and [native/client/models/units](native/client/models/units/).

## Preview a model

A building's model is one file in [structures](native/client/models/structures/), and a squad's is one file in [units](native/client/models/units/). The [model library](native/client/models/library.gd) finds them by name, paints the Union's version and animates both. Photograph any model in the game's own light without starting a match.

```sh
godot --path native --script "$PWD/scripts/gallery.gd" -- show=factory styles=vale,cinder state=working:1,progress:0.6,busy:tank out=/tmp/factory.png
```

The options are listed at the top of [the script](scripts/gallery.gd). On a machine without a display, run it under Xvfb. The [library suite](native/tests/library_test.gd) checks every file in both folders for sound geometry, size limits and motion that stops with the clock.

## Preview a battle

[field.gd](scripts/field.gd) stages a real Skirmish in situations that take a while to reach, such as a siege, a power cut or a scouted Union base, and photographs them. Each situation is a short function at the end of the script.

```sh
godot --path native --script "$PWD/scripts/field.gd" -- scene=siege zoom=0.97,2.4 at=-420,20 out=/tmp/siege.png
```

[benchmark-field.gd](scripts/benchmark-field.gd) times what drawing 120 buildings and 300 units costs in script, without a display, and shows each part's median and worst frame. Pass `zoom=0.3` to see both bases at once. [benchmark-marks.gd](scripts/benchmark-marks.gd) counts the 2D draw calls of the selection, bars and signs over it, and needs a display. The [field suite](native/tests/field_test.gd) checks that the picture keeps to the fog, the clock and the simulation's ticks.

## Preview the sidebar

The Skirmish [console](native/client/skirmish/console/) reads cards, hints, panels and both pages from the rules files, so a new building or unit appears on all of them without a change here. [rulebook.gd](native/client/skirmish/console/rulebook.gd) deals the cards into groups by their jobs and by what they aim at, never by name. The table at the top of [console.gd](native/client/skirmish/console/console.gd) lists every click area and what it does. [console.gd](scripts/console.gd) photographs any tab, group, selection or page over a real match, or over a stand-in that also knows the buildings planned for later releases. `scene=wires` is a real match in which both sides hack each other.

```sh
godot --path native --script "$PWD/scripts/console.gd" -- scene=match tab=ground placing=tesla out=/tmp/defense.png
```

The [console suite](native/tests/console_test.gd) draws every state at six window heights and fails on text that is cut off or crowded and on click areas that overlap.

Each part of the console is a canvas that keeps its picture until [stack.gd](native/client/skirmish/console/stack.gd) asks for a new one. Something new on a part has to appear in its `face`, if it has one, or it will look out of date. The graphics card keeps the part as a [picture](native/client/skirmish/console/picture.gd) in the window's own pixels and paints it again only then. Bars and countdowns that move all the time don't belong in it. A part hands them to `below` or `above`, and they are painted apart, a few calls for all of them. The [pace suite](native/tests/console_pace_test.gd) changes one thing at a time and compares what is on the screen with a full drawing. It also counts how often each part is drawn and each picture is painted. [benchmark-console.gd](scripts/benchmark-console.gd) says what that costs over a large battle.

## Sharing work

- Keep each commit focused, independently meaningful and runnable. Explain why a gameplay change helps the player.
- Maintainers push directly to `main` after testing. Outside contributors can submit a pull request from a fork. Preserve individual commits. Squash merging is disabled. Never force-push to `main`.
- Keep credentials, tokens, generated builds, Godot's local cache and dependency directories out of version control. Commit the source assets, their import settings and script UIDs.
- Include the origin and license of new assets in the [asset notes](assets/README.md). Use original material, or material whose license lets others redistribute, modify and sell it. Ironvale itself may be sold by its owner, so assets limited to noncommercial use can't be included.
- You keep the copyright to what you contribute. By sending a change to the game, you confirm you have the right to do so, and you allow the owner of Ironvale to use, change, sell and relicense it as part of the game, permanently and without payment. This doesn't apply to extensions you publish yourself.
