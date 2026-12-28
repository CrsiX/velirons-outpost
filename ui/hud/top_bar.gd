class_name TopBar
extends PanelContainer
## The top bar (docs/ui-design.md): the village's gold, food (and its rate),
## material and villagers, the hero button; the enemies left, the wave's
## countdown and Call now; the game speed and the map, library, statistics and
## settings icons. One row in landscape (resources left, wave controls right),
## two in portrait (the wave controls on top); on a narrow screen it squeezes
## itself (fit). Player actions go to the game (commands); what opens a panel
## is signalled up to the Hud.

## The food or material button: buy that good with gold (the trade panel).
signal trade_requested(good: Economy.Res)
signal people_requested
signal hero_requested
signal map_requested
signal library_requested
signal stats_requested
signal settings_requested
## A command was refused (the Hud shows a toast).
signal failed(error: String)

## The speed button's icon for each of Game.SPEEDS.
const SPEED_ICONS: Array[String] = ["icon_play", "icon_fast", "icon_fastest", "icon_pause"]

## The rows' separation; on narrow screens tighter, then tighter still (fit).
@export var roomy_separation := 16
@export var tight_separation := 6
@export var tightest_separation := 2

## The game is over or the co-op session ended: the statistics are available.
var ended := false

var _game: Game
var _village: Village
## Seconds until the next refresh (the countdown, the food rate).
var _tick := 0.0

@onready var box: BoxContainer = %Box
## Resources, villagers and the hero.
@onready var left_row: HBoxContainer = %LeftRow
## The wave, its controls and the icons.
@onready var right_row: HBoxContainer = %RightRow
@onready var gold_label: Label = %GoldLabel
@onready var food_button: Button = %FoodButton
## "(+12/min)" next to the food.
@onready var food_rate_label: Label = %FoodRate
@onready var materials_button: Button = %MaterialsButton
## Civilians / huts; a tap opens the villager list.
@onready var people_button: Button = %PeopleButton
@onready var hero_button: HeroButton = %HeroButton
@onready var enemies_label: Label = %EnemiesLabel
@onready var wave_label: Label = %WaveLabel
## Call now (the next wave early, for a bonus).
@onready var call_button: RichButton = %CallButton
## Cycles the game speed (only the host's is on).
@onready var speed_button: Button = %SpeedButton
@onready var map_button: Button = %MapButton
@onready var book_button: Button = %BookButton
@onready var stats_button: Button = %StatsButton
@onready var settings_button: Button = %SettingsButton
@onready var _spacer_land: Control = %SpacerLand
@onready var _spacer_port: Control = %SpacerPort


func _ready() -> void:
	food_button.pressed.connect(func() -> void: trade_requested.emit(Economy.Res.FOOD))
	materials_button.pressed.connect(func() -> void: trade_requested.emit(Economy.Res.MATERIALS))
	people_button.pressed.connect(people_requested.emit)
	hero_button.pressed.connect(hero_requested.emit)
	call_button.pressed.connect(call_wave)
	speed_button.pressed.connect(_next_speed)
	map_button.pressed.connect(map_requested.emit)
	book_button.pressed.connect(library_requested.emit)
	stats_button.pressed.connect(stats_requested.emit)
	settings_button.pressed.connect(settings_requested.emit)
	# Its texts change (the countdown, Call now's bonus): squeeze it again as
	# soon as it would run off the screen.
	minimum_size_changed.connect(func() -> void:
		if get_combined_minimum_size().x > _width() + 0.5:
			fit())
	var parent := get_parent() as Control
	if parent:
		parent.resized.connect(fit)  # (the safe area may settle after a relayout)
	Layout.changed.connect(func(_p: bool) -> void: arrange())
	arrange()


func bind(game: Game) -> void:
	_game = game
	game.waves.changed.connect(refresh)
	game.speed_changed.connect(_show_speed)
	_show_speed(game.speed_index)


## Shows `v`'s resources, villagers and hero (the local player's village).
func bind_village(v: Village) -> void:
	if _village:
		for sig in [_village.economy.changed, _village.population.changed]:
			sig.disconnect(refresh)
	_village = v
	for sig in [v.economy.changed, v.population.changed]:
		sig.connect(refresh)
	hero_button.bind_village(v)
	refresh()


## Side by side in landscape; stacked in portrait, the wave controls on top.
func arrange() -> void:
	var portrait := Layout.portrait
	box.vertical = portrait
	box.move_child(right_row, 0 if portrait else 1)
	_spacer_land.visible = not portrait
	_spacer_port.visible = portrait
	fit()


## Keeps it inside the screen on narrow windows by dropping spacing, then the
## (redundant) wave text, then the food rate, then tighter still, rather than
## running off the edge.
func fit() -> void:
	var width := _width()
	_separate(roomy_separation)
	wave_label.visible = true
	food_rate_label.visible = true
	if get_combined_minimum_size().x > width:
		_separate(tight_separation)
	if get_combined_minimum_size().x > width:
		wave_label.visible = false
	if get_combined_minimum_size().x > width:
		food_rate_label.visible = false
	if get_combined_minimum_size().x > width:
		_separate(tightest_separation)


## How tall it is now (the Hud lays out below it).
func height() -> float:
	return get_combined_minimum_size().y


## The statistics can be opened (from Config.STATS_FROM_WAVE, and after the game).
func stats_available() -> bool:
	return _game != null and (_game.waves.wave >= Config.STATS_FROM_WAVE or _game.game_over or ended)


## Call now (and the . key): the next wave now, only while the button is on.
func call_wave() -> void:
	if call_button.disabled:
		return
	var r := _game.command("call_wave")
	if not r["ok"]:
		failed.emit(r["error"])


func refresh() -> void:
	if _game == null or _village == null:
		return
	_refresh_resources()
	_refresh_wave()


func _process(delta: float) -> void:
	if size.x > _width() + 0.5 or right_row.get_rect().end.x > box.size.x + 0.5:
		_shrink()
	_tick -= delta
	if _tick <= 0.0:
		_tick = Config.UI_REFRESH
		refresh()


func _width() -> float:
	return get_parent_area_size().x


func _separate(px: int) -> void:
	for r: HBoxContainer in [left_row, right_row]:
		r.add_theme_constant_override("separation", px)


## Back to the screen's width, its rows sorted again: grown past its anchors
## while its minimum size was wider for a moment, it doesn't shrink back by
## itself, nor do its rows.
func _shrink() -> void:
	size = Vector2(_width(), get_combined_minimum_size().y)
	queue_sort()
	box.queue_sort()


func _next_speed() -> void:
	var r := _game.command("set_speed", {"index": (_game.speed_index + 1) % Game.SPEEDS.size()})
	if not r["ok"]:
		failed.emit(r["error"])


## The button follows the game speed, whoever set it.
func _show_speed(i: int) -> void:
	speed_button.disabled = not _game.is_host_player()
	speed_button.icon = Art.tex(SPEED_ICONS[i])
	var next := Game.SPEEDS[(i + 1) % Game.SPEEDS.size()]
	speed_button.tooltip_text = "Speed: %s  (click for %s)" % [Game.speed_name(Game.SPEEDS[i]), Game.speed_name(next)]


func _refresh_resources() -> void:
	var e := _village.economy
	var p := _village.population
	gold_label.text = str(int(e.amount("gold")))
	food_button.text = str(int(e.amount("food")))
	food_rate_label.text = "(%+d/min)" % roundi(p.food_per_second() * 60.0)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		food_button.add_theme_color_override(c, UiTheme.BAD if p.starving else UiTheme.TEXT)
	materials_button.text = str(int(e.amount("materials")))
	people_button.text = "%d / %d" % [p.count(), p.cap()]


func _refresh_wave() -> void:
	var on := stats_available()
	stats_button.modulate.a = 1.0 if on else 0.45
	stats_button.tooltip_text = "Statistics (T)" if on else "Available in wave %d" % Config.STATS_FROM_WAVE
	var w := _game.waves
	enemies_label.text = str(w.enemies_left())
	if w.in_progress():
		wave_label.text = "Wave %d attacking" % w.wave
		call_button.rich_text = "Fighting..."
		call_button.disabled = true
	elif w.all_done():
		wave_label.text = "All %d waves survived" % w.wave  # (a scenario's last wave)
		call_button.rich_text = "No more waves"
		call_button.disabled = true
	elif w.call_locked:
		wave_label.text = "Wave %d: not yet" % (w.wave + 1)  # (the tutorial starts it)
		call_button.rich_text = "Not yet"
		call_button.disabled = true
	else:
		var s := int(ceil(maxf(w.countdown, 0.0)))
		wave_label.text = "Wave %d waits" % (w.wave + 1) if w.hold and (_game.tutorial_mode or _game.scenario) else "Wave %d in %d:%02d" % [w.wave + 1, s / 60, s % 60]
		call_button.rich_text = "Call now +%d {gold}" % w.early_call_bonus()
		call_button.disabled = false
