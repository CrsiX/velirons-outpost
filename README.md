# Veliron's Outpost

Dark-fantasy isometric village simulator and tower defense game made
with Godot 4.7. It targets Web, Linux, Windows and Android and works
with mouse and keyboard or touch.

> _Explore the unknown lands around Veliron's last outpost.
> Build huts, camps and towers. Station military units on them to defend
> the village. Ensure the safety of your villagers. Find unknown treasures
> and kill many monsters. For wealth and glory!_

![Banner](banner.png)

The last outpost of the kingdom of Veliron is a small village surrounded
by walls. It sits in the middle of a procedurally generated map
of different biomes like forests, meadows, heath, steppe, swamps and
terrain features such as lakes, rivers, coastlines and mountains.
Continuous waves of monsters roam around that attack the village and
attempt to kill its inhabitants: goblins, skeletons, rats, slimes, witches,
gargoyles, vampires and many more come down the winding roads from the
map edge towards the village gates. Villagers build, farm and scout on
their own. Your military units try their best to defend the outpost, but
need to be assigned to their stations, so you decide *where* things
get built and *who* mans the towers, the units will do the rest.

## Features

* Combination of village simulation and tower defense; keep villagers alive,
  recruit and train military units, station towers and defend the castle
* Procedurally generated maps in different designs and exploration of
  the map during the game to unlock new units 
* Continuous, never-ending waves of different kinds of monsters with
  increasing strength
* 11 hand-crafted scenarios that follow the hero Brenna Hale on her hardships
  after the prince seizes the throne, which explain the backstory of
  the Kingdom of Veliron
* Many different military units with branched upgrades after reaching level 3:
  archers, shield bearers, summoners, mages, acolytes and their specialized
  variants
* Collect corpses for extra loot or train your units with the hero's
  experience in the training grounds
* Unique, strong hero unit with many different traits that can be chosen by
  the player: defending the village, exploring, gathering resources,
  building, training, resting
* Hero equipments and village relics for special buffs and new attack patterns
* Research through the town hall (advancements) for greater boni
* Markets and trade system with the outside world or other players (coop only)
* Tutorial playthrough that teaches the most important parts of the game
* LAN co-op multiplayer up to 8 players, not supported in web version (yet?)
* Statistics and in-game timelines to see how good each village operated

## Roadmap

* Completing the campaign and extending it a little, potentially with even
  harsher scenarios later
* More terrains and map types with different monsters coming in different maps
  and reworking the map generation (>2 player maps look very ugly)
* Making the game developer-accessible
* Nice background music and SFX
* Web-based multiplayer support that also works across LAN and web somehow
* Server backend for "good" online multiplayer experience (lobbies, chats,
  rankings, tournaments, ...) while also improving local LAN-only plays

## Builds & Tests & Tools

The exports from CI and its bots use stripped templates for reduced binary
size. See the `build_conf/` directory for those. They essentially disable
everything not required by the game. If a new feature needs any of the
disabled classes, do not hesitate to re-enable currently disabled classes.

`tests/` holds headless bots that play the game and check what happens.
Each is a scene that exits 0 when every check passed.
The helper `run_all.sh` can be used to run all, or some specific tests.
Notably, the `net_bot` needs two processes because it simulates LAN play.

There is a simulation script in `tools/balance` that simulates entire game
playthroughs used for balancing. It can also save games to continue playing
manually afterwards.

Use the helpers `tools/export.sh` and `tools/release.sh`, respectively.

## Use of LLMs (large lying machines)

Large parts of this game were built with gen AI, therefore the
internal project structure is quite messy and the code reeks of gen AI.
The author did not fill the role of the game developer, but rather only the
role of the game designer. The features and behavior were designed and
formally written down in `docs/` with AI used to implement that spec.
The author acknowledges that this game is not a piece of art but a piece of
trash. Still, it brings great joy to play it, since it's a cross-over design
between tower defense and economy/simulation games.
