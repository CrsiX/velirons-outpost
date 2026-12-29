class_name KillRewards
## The gold a kill pays, shared by every death that pays it (Waves: a wave's
## enemies and a fallen mount; Wrathwoods; MonsterCamp: camp and lair guards):
## who is paid, the kill-gold advancements and relics on top
## (Village.kill_gold), the economy's "kills" income, the floating text and the
## coin sound. A change to kill rewards belongs here, so every kind of kill
## gets it.

## How high above the enemy the gold text rises, by default.
const TEXT_RISE := 50.0


## Pays the gold for killing `enemy` (worth `base` before the kill-gold
## bonuses) to the village of `by`, who killed it (a tower, an elemental, the
## hero); a kill no village made pays nobody. `by` is a Variant: the killer may
## be freed already, which counts as no village. The gold is shown `rise` above
## `enemy`. `what` starts the debug log line, in the paid village's log, else
## in that of the village `enemy` marched on; an empty `what` writes none, for
## a caller that logs the kill itself (Wrathwoods). Returns the gold paid.
static func pay(game: Game, enemy: Enemy, base: int, by: Variant, what := "", rise := TEXT_RISE) -> int:
	var v := game.village_of(by)
	if v == null:
		if what != "":
			enemy.log_event(EventLog.Level.DEBUG, "%s (by %s)" % [what, game.who(by)])
		return 0
	var gold := v.kill_gold(base)  # (Skilled looting, a Tithe box)
	v.economy.add("gold", gold, "kills")
	if what != "":
		v.events.debug("%s (by %s, +%d gold)" % [what, game.who(by), gold])
	if gold > 0:
		game.world.float_text("+%d {gold}" % gold, enemy.position + Vector2(0, -rise), UiTheme.GOLD)
		v.sound("coin")
	return gold
