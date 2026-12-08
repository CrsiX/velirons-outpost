class_name BerserkerData
extends MilitaryData
## A kind with rage and lifesteal (the berserker). Rage: his strike interval
## x (1 - rage x share of HP missing). Lifesteal: while below lifesteal_below
## of his max HP, he gets back `lifesteal` x the HP his blows really take
## (never above his max). Values in data/military/<id>.tres (see MilitaryData).

@export var lifesteal_below := 0.0
## The exponent of lifesteal's curve (its own; the other stats use `curve`).
@export var lifesteal_curve := 1.0

@export_group("Stats")
@export var rage := Vector2.ZERO
@export var lifesteal := Vector2.ZERO


func range_of(s: Stat) -> Vector2:
	match s:
		Stat.RAGE:
			return rage
		Stat.LIFESTEAL:
			return lifesteal
	return super(s)


func curve_of(s: Stat) -> float:
	return lifesteal_curve if s == Stat.LIFESTEAL else curve
