class_name NetworkGameButton
extends Button
## A game in the join page's "Games on your network" list
## (docs/multiplayer-design.md §8.2). A lobby can be joined until it is full;
## a running game (a player dropped out) only by a missing player, under their
## village name (Net.join_decision); a game of another version not at all.


## Shows game `g` (LanDiscovery.games()) to a player whose village is `my_name`.
func set_data(g: Dictionary, my_name: String) -> void:
	text = "%s   %d/%d   %s" % [g["name"], g["players"], g["max"], g["difficulty"]]
	disabled = g["players"] >= g["max"]
	if g.get("running", false):
		var missing: Array = g.get("missing", [])
		text = "%s   running, %s   rejoin as %s" % [g["name"], SaveGame.wave_text(int(g.get("wave", 0))).to_lower(), " or ".join(PackedStringArray(missing))]
		var me := my_name.strip_edges().to_lower()
		disabled = not missing.any(func(n: String) -> bool: return n.to_lower() == me)
		tooltip_text = "This game has started. Only a player who left it can come back, under their village name."
	if g["proto"] != Net.PROTOCOL:
		disabled = true
		text += "   (other version)"
