class_name TooltipText
extends RefCounted
## Builds tooltip BBCode for abilities and auras.
## Ability tooltips: an auto-generated header (cost, range, cast, cooldown),
## then either the hand-written description from DESCRIPTIONS (placeholders
## filled from live data) or, if none is written yet, an auto summary.

## Hand-written ability text, by class section and ability id. Re-read on
## every tooltip, so edits show up on the next hover without restarting.
const DESCRIPTIONS := "res://data/tooltips.cfg"

const MUTED := "#a8a39a"
const NOTE := "#d9b46c"


static func ability(a: Ability, caster: Unit) -> String:
	var lines: Array[String] = []
	lines.append("[b][color=%s]%s[/color][/b]" % [a.color.to_html(false), a.display_name])
	lines.append("[color=%s]%s[/color]" % [MUTED, "   ".join(_header(a, caster))])
	var written := _description(a, caster)
	if written != "":
		lines.append(written)
	else:
		lines.append_array(summary(a, caster))
	return "\n".join(lines)


## What the ability does, generated from its data (and the caster's class mechanic).
static func summary(a: Ability, caster: Unit) -> Array[String]:
	var out: Array[String] = []
	var p := placeholders(a, caster)
	var area := " to all enemies within %s m" % p["radius"] if a.target_type == Ability.TargetType.AREA_AROUND_SELF else ""
	match a.effect:
		Ability.Effect.DAMAGE:
			if a.kind == Ability.Kind.CHANNEL:
				out.append("Hits %s times over %s s for %s %s damage each%s." % [p["ticks"], p["cast"], p["damage"], p["type"], area])
			else:
				out.append("Deals %s %s damage%s." % [p["damage"], p["type"], area])
		Ability.Effect.HEAL:
			out.append("Heals you for %s." % p["heal"])
		Ability.Effect.INTERRUPT:
			out.append("Interrupts spellcasting; the target can't cast for %s s." % p["lockout"])
		Ability.Effect.TAUNT:
			out.append("Forces the target to attack you.")
	if a.applies_aura:
		var who := "You are" if a.target_type == Ability.TargetType.SELF else ("Enemies hit are" if area != "" else "The target is")
		out.append("%s %s for %s s." % [who, aura_effect(a.aura_type, a.aura_magnitude).to_lower(), p["duration"]])
	if a.combo_cost > 0:
		out.append("Costs %d Perfect Form." % a.combo_cost)
	if a.finisher:
		var per: Array[String] = []
		if a.per_point_amount > 0.0:
			per.append("+%s %s" % [p["per_point"], "healing" if a.effect == Ability.Effect.HEAL else "damage"])
		if a.per_point_aura_duration > 0.0:
			per.append("+%s s duration" % p["per_point_duration"])
		if a.per_point_cast_time > 0.0:
			per.append("+%s s and +%s hits" % [num(a.per_point_cast_time), p["per_point_ticks"]])
		var spend := "Spends any Perfect Form you have" if a.combo_optional else "Finisher: spends all Perfect Form"
		out.append("%s. Per point: %s." % [spend, ", ".join(per)] if not per.is_empty() else "%s." % spend)
	if a.combo_gain > 0:
		out.append("Grants %d Perfect Form." % a.combo_gain)
	var meter := caster.mechanic.meter() if caster != null else {}
	if a.momentum_gain > 0.0 and not meter.is_empty():
		out.append("+%s %s per hit." % [p["momentum"], meter["label"]])
	if a.power_gain > 0.0 and caster != null:
		out.append("Generates %s %s." % [p["power_gain"], caster.power_name])
	if caster != null:
		for note in caster.mechanic.describe(a):
			out.append("[color=%s]%s[/color]" % [NOTE, note])
	if a.scaling != Stats.Stat.NONE and a.effect in [Ability.Effect.DAMAGE, Ability.Effect.HEAL]:
		out.append("[color=%s]Scales with %s.[/color]" % [MUTED, Stats.NAMES[a.scaling]])
	return out


## Values usable as {name} in hand-written descriptions. Damage and healing
## include the caster's level and stat scaling, so they match what actually lands.
static func placeholders(a: Ability, caster: Unit) -> Dictionary:
	var k := StatRules.scaling(caster.stats, a) * LevelRules.power(caster.level) if caster != null else 1.0
	return {
		"damage": _range(a.min_amount * k, a.max_amount * k),
		"heal": _range(a.min_amount * k, a.max_amount * k),
		"type": Stats.DAMAGE_NAMES[a.damage_type],
		"scaling": Stats.NAMES.get(a.scaling, ""),
		"duration": num(a.aura_duration),
		"percent": "%d%%" % roundi(a.aura_magnitude * 100.0),
		"cooldown": num(a.cooldown),
		"cast": num(a.cast_time),
		"ticks": str(a.tick_count),
		"range": num(a.max_range),
		"radius": num(a.area_radius),
		"lockout": num(a.lockout),
		"cost": num(a.cost),
		"power": caster.power_name if caster != null else "",
		"power_gain": num(a.power_gain),
		"combo_cost": str(a.combo_cost),
		"combo_gain": str(a.combo_gain),
		"per_point": num(a.per_point_amount * k),
		"per_point_duration": num(a.per_point_aura_duration),
		"per_point_ticks": str(a.per_point_ticks),
		"momentum": num(a.momentum_gain),
	}


## One-line effect of an aura type at a magnitude (e.g. "Takes 10% more damage").
static func aura_effect(type: Aura.Type, magnitude: float) -> String:
	var pct := roundi(magnitude * 100.0)
	match type:
		Aura.Type.STUN: return "Stunned: can't move, turn or act"
		Aura.Type.ROOT: return "Rooted: can't move"
		Aura.Type.SLOW: return "Slowed: %d%% less movement speed" % pct
		Aura.Type.SLUGGISH: return "Sluggish: attacks %d%% slower" % pct
		Aura.Type.EXPOSED: return "Exposed: takes %d%% more damage" % pct
		Aura.Type.DAZED: return "Dazed: deals %d%% less damage" % pct
		Aura.Type.GUARD: return "Guarded: takes %d%% less damage" % pct
		Aura.Type.PARRY: return "Parrying: melee attacks are parried"
	return ""


## WoW-style: quality-coloured name, slot, armor, then green stat bonuses.
## `hint`: a grey usage line at the bottom (e.g. "Right-click to equip").
static func item(it: Item, hint := "") -> String:
	var lines: Array[String] = []
	lines.append("[b][color=%s]%s[/color][/b]" % [Item.QUALITY_COLORS[it.quality].to_html(false), it.display_name])
	match it.kind:
		Item.Kind.EQUIPMENT:
			lines.append(Item.SLOT_NAMES[it.slot])
		Item.Kind.BAG:
			lines.append("%d Slot Bag" % it.bag_size)
	var armor: float = it.stats.get(Stats.Stat.ARMOR, 0.0)
	if armor > 0.0:
		lines.append("%d Armor" % roundi(armor))
	for stat: Stats.Stat in it.stats:
		if stat != Stats.Stat.ARMOR:
			lines.append("[color=#1eff00]+%d %s[/color]" % [roundi(it.stats[stat]), Stats.NAMES[stat]])
	if it.flavor != "":
		lines.append("[i][color=%s]\"%s\"[/color][/i]" % [NOTE, it.flavor])
	if hint != "":
		lines.append("[color=%s]%s[/color]" % [MUTED, hint])
	return "\n".join(lines)


static func aura(a: Aura) -> String:
	return "[b]%s[/b]\n%s.\n[color=%s]%.1f s remaining[/color]" % [
		a.display_name, aura_effect(a.type, a.magnitude), MUTED, a.remaining]


static func hazard(h: WorldGenerator.Hazard) -> String:
	if h == WorldGenerator.Hazard.TAR:
		return "[b]Tar[/b]\n%d%% movement speed, %d damage every second." % [roundi(Unit.TAR_SPEED * 100.0), roundi(Unit.TAR_DAMAGE)]
	return "[b]Wading[/b]\n%d%% movement speed." % roundi(Unit.WADING_SPEED * 100.0)


static func _header(a: Ability, caster: Unit) -> Array[String]:
	var parts: Array[String] = []
	if a.cost > 0.0 and caster != null:
		parts.append("%s %s" % [num(a.cost), caster.power_name])
	match a.target_type:
		Ability.TargetType.SELF:
			parts.append("Self")
		Ability.TargetType.AREA_AROUND_SELF:
			parts.append("%s m around you" % num(a.area_radius))
		_:
			parts.append("Melee range" if a.is_melee() else "%s m range" % num(a.max_range))
	match a.kind:
		Ability.Kind.INSTANT: parts.append("Instant")
		Ability.Kind.CAST: parts.append("%s s cast" % num(a.cast_time))
		Ability.Kind.CHANNEL: parts.append("Channeled (%s s)" % num(a.cast_time))
	if a.cooldown > 0.0:
		parts.append("%s s cooldown" % num(a.cooldown))
	if not a.triggers_gcd:
		parts.append("Off the global cooldown")
	return parts


static func _description(a: Ability, caster: Unit) -> String:
	var cfg := ConfigFile.new()
	if cfg.load(DESCRIPTIONS) != OK:
		return ""
	for section in cfg.get_sections():
		if cfg.has_section_key(section, a.id):
			var text := str(cfg.get_value(section, a.id, "")).strip_edges()
			return text.format(placeholders(a, caster)) if text != "" else ""
	return ""


## Whole numbers: amounts are rolled, so decimals here are just noise.
static func _range(lo: float, hi: float) -> String:
	return str(roundi(lo)) if roundi(lo) == roundi(hi) else "%d–%d" % [roundi(lo), roundi(hi)]


static func num(x: float) -> String:
	return str(roundi(x)) if is_equal_approx(x, roundf(x)) else "%.1f" % x
