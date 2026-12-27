class_name KillRewards
## The gold a kill pays, shared by every death that pays it (Waves: a wave's
## enemies and a fallen mount; Wrathwoods; MonsterCamp: camp and lair guards):
## who is paid, the kill-gold advancements and relics on top
## (Village.kill_gold), the economy's "kills" income, the floating text and the
## coin sound. A change to kill rewards belongs here, so every kind of kill
## gets it.

## How high above the enemy the gold text rises, by default.
const TEXT_RISE := 50.0


## The village a kill of a wave's `enemy`, or of its mount, by `by` pays:
## whoever made it (tower, elemental, hero); else the village `enemy` attacked
## (the first village if that one is gone). A wrathwood and a camp's guard have
## no such fallback: they pay only the killer's village (Wrathwoods,
## MonsterCamp). `by` is a Variant: the killer may be freed already.
static func payee(game: Game, enemy: Enemy, by: Variant) -> Village:
	var v := game.village_of(by)
	if v == null:
		v = enemy.target_village if is_instance_valid(enemy.target_village) else game.villages[0]
	return v


## Pays village `v` the gold for killing `enemy` (worth `base` before the
## kill-gold bonuses) by `by` (a Variant: the killer may be freed already),
## shown `rise` above `enemy`. `what` starts the debug log line; an empty
## `what` writes none, for a caller that logs the kill itself (Wrathwoods).
## Returns the gold paid.
static func pay(game: Game, enemy: Enemy, v: Village, base: int, by: Variant, what := "", rise := TEXT_RISE) -> int:
	var gold := v.kill_gold(base)  # (Skilled looting, a Tithe box)
	v.economy.add("gold", gold, "kills")
	if what != "":
		v.events.debug("%s (by %s, +%d gold)" % [what, game.who(by), gold])
	if gold > 0:
		game.world.float_text("+%d {gold}" % gold, enemy.position + Vector2(0, -rise), UiTheme.GOLD)
		v.sound("coin")
	return gold
