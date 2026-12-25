# Changelog

## Version v0.2.4

- Last stable release before the new map format implementation (v9)
- Fixed many small bugs spread over the entire code base
- Performance improvements in path finding and scanning across all map objects
- Unify the kill gold payments
- Share one DataTable per data folder for better reporting
- Fixed the map JSON reader/writer
- Tidy enemy behaviour style
- Save device settings crash-safely and report failures
- Changes to the network client behavior

## Version v0.2.3

- Host answers every co-op command, using command seq no, bumped network format
- Bumped the network protocol format, clients are incompatible now
- Fixed bug that hero was in multiple collections, then counted twice
- Fixed a large number of bugs in various subsystems
- Fixed non-atomic save file writes
- Fix raiders erroring every frame when their raid target building is torn down
- Give every command a category and make scenario 7's trust rule an allow list of categories

## Version v0.2.2

- Added the military unit Death Priest
- Complete the new map model design
- Fixed various bugs across the entire code base
- Ice mage now does AoE splash effects
- Large enemy refactoring
- Bumped the save format, so old saves won't load anymore

## Version v0.2.1

- Added new advancements
- Fixed behavioral bugs in various enemies
- Improve hero's pathfinding
- Added weapon animations and weapon-specific movement for the hero equipments
- Reworked the scenario portraits with the new face generator
- Reworked the research dialog to present a tech "tree"
- Completely redo the market UI with a new dialog for trading
- Scenes refactoring to get rid of code-built UI
- Data refactoring to reduce the bloat in the config file
- Bumped map & save file formats

## Version v0.2.0

- Added townhall as hero's base and 7x7 base layout for villages
- Added equipments for the hero and map-wide or village-wide relics
- Added extended market, trade caravans, trading, trade carts and coop trading
- Added new enemy kind: ghoul
- Reworked upgrade dialog with fancy cards for all units kinds
- Removed the Spatial Archmage
- Show banners of all buildings in the colors of the player (coop), including library
- Upgraded map version and save game version: old saves will not load anymore

## Version v0.1.2

- Using custom export mode to avoid random asset ordering from filters
- Ignore fastlane for .pck export, strip tests and tools as well
- Enforce stable UIDs and object IDs in scenes and bots

## Version v0.1.1

- Give co-op heroes each a different color based on village color
- Fixed a few minor bugs in exploration, visuals and statistics
- Relic effect "All units heal" includes the hero now
- Improved scenario 3, 4 and 5
- Improved build CI for reproducible builds, fixed flaky CI jobs
- Track which enemy type destroyed a hut

## Version v0.1.0

Initial release of the tower defense strategy game Veliron's Outpost

This is an early release. Please report bugs to the issue tracker.
