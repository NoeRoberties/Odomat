class_name CoreGunnySackModule
extends Module

## Giant armored core. "core_ultimate" stores the damage taken and dealt for a few seconds,
## then releases it as a shockwave proportional to the gauge.

const BODY_SCALE: float = 2.0
const MAX_HEALTH: int = 250
const KNOCKBACK_MULTIPLIER: float = 0.3

const ULTIMATE_DURATION: float = 6.0
const ULTIMATE_COOLDOWN: float = 15.0
const ULTIMATE_TINT := Color(1.5, 0.8, 1.4)
## Gauge value at which the shockwave reaches its maximum radius. Damage has no cap.
const FULL_GAUGE: int = 60
const MIN_WAVE_RADIUS: float = 150.0
const MAX_WAVE_RADIUS: float = 750.0
const WAVE_DAMAGE_RATIO: float = 0.5
const WAVE_KNOCKBACK: float = 500.0

var _player: Player = null
var _base_max_health := 0
var _gauge := 0
var _ultimate_time_left := 0.0
var _cooldown_remaining := 0.0

@onready var _gauge_bar: TextureProgressBar = $GaugeBar


func _ready() -> void:
	super._ready()
	_gauge_bar.max_value = FULL_GAUGE
	_gauge_bar.hide()


func on_equip(player: Player) -> void:
	_player = player
	_base_max_health = player.max_health
	player.scale = Vector2.ONE * BODY_SCALE
	player.knockback_multiplier = KNOCKBACK_MULTIPLIER
	player.set_max_health(MAX_HEALTH)
	player.damage_taken.connect(_fill_gauge)
	player.damage_dealt.connect(_fill_gauge)


func on_unequip(player: Player) -> void:
	player.scale = Vector2.ONE
	player.knockback_multiplier = 1.0
	player.set_max_health(_base_max_health)
	player.damage_taken.disconnect(_fill_gauge)
	player.damage_dealt.disconnect(_fill_gauge)


func _process(delta: float) -> void:
	_cooldown_remaining = maxf(_cooldown_remaining - delta, 0.0)
	if _ultimate_time_left <= 0.0:
		return
	_ultimate_time_left -= delta
	if _ultimate_time_left <= 0.0:
		_release_gauge()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("core_ultimate") and _ultimate_time_left <= 0.0 and _cooldown_remaining <= 0.0:
		_start_ultimate()


func _start_ultimate() -> void:
	_ultimate_time_left = ULTIMATE_DURATION
	_gauge = 0
	_gauge_bar.value = 0
	_gauge_bar.show()
	_sprite.modulate = ULTIMATE_TINT


func _fill_gauge(amount: int) -> void:
	if _ultimate_time_left > 0.0:
		_gauge += amount
		_gauge_bar.value = _gauge


func _release_gauge() -> void:
	_cooldown_remaining = ULTIMATE_COOLDOWN
	_gauge_bar.hide()
	_sprite.modulate = Color.WHITE
	if _gauge == 0:
		return
	var radius := lerpf(MIN_WAVE_RADIUS, MAX_WAVE_RADIUS, minf(float(_gauge) / FULL_GAUGE, 1.0))
	var damage := ceili(_gauge * WAVE_DAMAGE_RATIO)
	PlayerShockwave.spawn(_player.get_parent(), _player.global_position, radius, damage, WAVE_KNOCKBACK)
