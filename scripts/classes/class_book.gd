class_name ClassBook
extends RefCounted
## Playable classes: display info for character creation, and the stats,
## power rules, kit and mechanic each one gives the player.
## Numbers are placeholders.

const DEFAULT := &"disciple"
const IDS: Array[StringName] = [&"disciple", &"astronomer", &"inquisitor", &"clown"]
const INFO := {
	&"disciple": {
		"name": "Disciple", "role": "Melee  |  Momentum + Perfect Form",
		"blurb": "An unarmed martial artist. Chain strikes to build Momentum, bank Perfect Form, then spend it on devastating finishers.",
	},
	&"astronomer": {
		"name": "Astronomer", "role": "Ranged caster  |  Mana",
		"blurb": "Reads the heavens and drops them on people. Comets, starlight and gravity, at the cost of a fragile body.",
	},
	&"inquisitor": {
		"name": "Inquisitor", "role": "Melee / mid range  |  Zeal",
		"blurb": "A torch-bearing zealot. Zeal builds from striking and suffering, and pays for judgment, fire and penance.",
	},
	&"clown": {
		"name": "Clown", "role": "Melee  |  Laughter",
		"blurb": "It's a Clown. Laughter only comes from pain, and the gags don't always work. The class you play when you want to suffer.",
	},
}

## Shared by every class: a WoW-style out-of-combat recovery.
const HEALTH_REGEN_OOC := 0.03
## Health before Stamina (StatRules adds 10 per point), and its growth per level.
const BASE_HEALTH := 100.0
const HEALTH_PER_LEVEL := 10.0

## Starting attributes per class. Totals match the pre-stats health/mana values.
const BASE_STATS := {
	&"disciple":   {Stats.Stat.STAMINA: 20, Stats.Stat.STRENGTH: 10, Stats.Stat.AGILITY: 20,
		Stats.Stat.PSYCHE: 5, Stats.Stat.SOUL: 10, Stats.Stat.PERCEPTION: 8},
	&"astronomer": {Stats.Stat.STAMINA: 12, Stats.Stat.STRENGTH: 4, Stats.Stat.AGILITY: 6,
		Stats.Stat.PSYCHE: 22, Stats.Stat.SOUL: 12, Stats.Stat.PERCEPTION: 10},
	&"inquisitor": {Stats.Stat.STAMINA: 18, Stats.Stat.STRENGTH: 18, Stats.Stat.AGILITY: 8,
		Stats.Stat.PSYCHE: 6, Stats.Stat.SOUL: 15, Stats.Stat.PERCEPTION: 6, Stats.Stat.FIRE_RESISTANCE: 10},
	&"clown":      {Stats.Stat.STAMINA: 10, Stats.Stat.STRENGTH: 12, Stats.Stat.AGILITY: 14,
		Stats.Stat.PSYCHE: 8, Stats.Stat.SOUL: 8, Stats.Stat.PERCEPTION: 8},
}
## The stat a class's attacks scale with unless an ability says otherwise.
## Heals always scale with Soul.
const PRIMARY := {
	&"disciple": Stats.Stat.AGILITY, &"astronomer": Stats.Stat.PSYCHE,
	&"inquisitor": Stats.Stat.STRENGTH, &"clown": Stats.Stat.STRENGTH,
}


## Attributes at `level`: each level after 1 adds 2 Stamina and 2 of the
## class's primary stat, and 1 of every other attribute.
static func stats_at(id: StringName, level: int) -> Dictionary:
	var out: Dictionary = BASE_STATS.get(id, BASE_STATS[DEFAULT]).duplicate()
	var primary: Stats.Stat = PRIMARY.get(id, PRIMARY[DEFAULT])
	for stat in Stats.ATTRIBUTES:
		var gain := 2 if stat == primary or stat == Stats.Stat.STAMINA else 1
		out[stat] = out.get(stat, 0) + gain * (level - 1)
	return out


static func base_health_at(level: int) -> float:
	return BASE_HEALTH + HEALTH_PER_LEVEL * (level - 1)


static func display_name(id: StringName) -> String:
	return INFO.get(id, INFO[DEFAULT])["name"]


## Configures a not-yet-added player as the given class.
static func apply(p: Player, id: StringName) -> void:
	if id not in IDS:
		id = DEFAULT
	p.health_regen_ooc = HEALTH_REGEN_OOC
	p.max_health = BASE_HEALTH
	p.stats.set_base(BASE_STATS[id])
	match id:
		&"astronomer":
			_power(p, "Mana", Color(0.2, 0.35, 0.9), 110.0, true)  # +5 per Psyche.
			p.power_is_mana = true
			p.power_regen = 4.0
			p.power_regen_ooc = 8.0
			p.abilities.assign(AstronomerKit.abilities())
		&"inquisitor":
			_power(p, "Zeal", Color(0.95, 0.5, 0.1), 100.0, false)
			p.power_decay_ooc = 5.0
			p.power_per_damage_taken = 0.3
			p.auto_attack = InquisitorKit.mace()
			p.abilities.assign(InquisitorKit.abilities())
		&"clown":
			_power(p, "Laughter", Color(1.0, 0.45, 0.75), 100.0, false)
			p.power_decay_ooc = 4.0
			p.power_per_damage_taken = 0.6
			p.auto_attack = ClownKit.slap()
			p.footstep_sound = &"clown_step"
			p.hurt_sound = &"clown_hurt"
			p.abilities.assign(ClownKit.abilities())
			p.mechanic = ClownMechanic.new()
		_:
			p.max_power = 0.0  # Momentum and Perfect Form live in the mechanic.
			p.auto_attack = DiscipleKit.fists()
			p.abilities.assign(DiscipleKit.abilities())
			p.mechanic = DiscipleMechanic.new()
	_assign_scaling(p, PRIMARY[id])


## Fills in each ability's scaling stat where the kit didn't set one.
static func _assign_scaling(p: Player, primary: Stats.Stat) -> void:
	var all: Array[Ability] = p.abilities.duplicate()
	if p.auto_attack != null:
		all.append(p.auto_attack)
	for a in all:
		if a.scaling == Stats.Stat.NONE:
			a.scaling = Stats.Stat.SOUL if a.effect == Ability.Effect.HEAL else primary


static func _power(p: Player, power_name: String, color: Color, maximum: float, starts_full: bool) -> void:
	p.power_name = power_name
	p.power_color = color
	p.max_power = maximum
	p.power_starts_full = starts_full
