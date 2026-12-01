class_name TalentBook
extends RefCounted
## One Classic-style talent tree per class (4 columns x 4 tiers).
## PLACEHOLDER trees: the same shape for every class, tuned to existing
## abilities, until the real class designs are written.
##
## Shape:  tier 0  stat / stat / primary damage (5 ranks each)
##         tier 1  ability damage, crit, cooldown (3 / 3 / 2)
##         tier 2  finisher damage (needs the crit talent), healing (2 / 3)
##         tier 3  capstone: all damage (1, needs the finisher talent)


static func tree(class_id: StringName) -> Array[Talent]:
	match class_id:
		&"astronomer":
			return _build([
				_t(&"stellar_focus", "Stellar Focus", 0, 0, 5, "Increases Comet damage by {v}%.", [_dmg(0.03, [&"comet"])]),
				_t(&"sturdy_frame", "Sturdy Frame", 0, 1, 5, "Increases Stamina by {v}.", [_stat(Stats.Stat.STAMINA, 2)]),
				_t(&"clear_mind", "Clear Mind", 0, 2, 5, "Increases Psyche by {v}.", [_stat(Stats.Stat.PSYCHE, 2)]),
				_t(&"shard_storm", "Shard Storm", 1, 0, 3, "Increases Meteor Shard damage by {v}%.", [_dmg(0.05, [&"meteor_shard"])]),
				_t(&"celestial_insight", "Celestial Insight", 1, 1, 3,
					"Increases the critical strike chance of Comet, Meteor Shard and Starlight Barrage by {v}%.",
					[_crit(0.03, [&"comet", &"meteor_shard", &"starlight_barrage"])]),
				_t(&"quick_orbit", "Quick Orbit", 1, 3, 2, "Reduces the cooldown of Gravity Well by {v} sec.", [_cd(4.0, &"gravity_well")]),
				_t(&"barrage_mastery", "Barrage Mastery", 2, 1, 2, "Increases Starlight Barrage damage by {v}%.",
					[_dmg(0.10, [&"starlight_barrage"])], &"celestial_insight"),
				_t(&"moonlit_waters", "Moonlit Waters", 2, 2, 3, "Increases Moonwell healing by {v}%.", [_heal(0.10, [&"moonwell"])]),
				_t(&"cosmic_alignment", "Cosmic Alignment", 3, 1, 1, "Increases all damage you deal by {v}%.",
					[_dmg(0.05, [])], &"barrage_mastery"),
			])
		&"inquisitor":
			return _build([
				_t(&"heavy_mace", "Heavy Mace", 0, 0, 5, "Increases Mace damage by {v}%.", [_dmg(0.04, [&"mace"])]),
				_t(&"penitent_body", "Penitent Body", 0, 1, 5, "Increases Stamina by {v}.", [_stat(Stats.Stat.STAMINA, 2)]),
				_t(&"zealous_strength", "Zealous Strength", 0, 2, 5, "Increases Strength by {v}.", [_stat(Stats.Stat.STRENGTH, 2)]),
				_t(&"searing_brand", "Searing Brand", 1, 0, 3, "Increases Brand damage by {v}%.", [_dmg(0.05, [&"brand"])]),
				_t(&"righteous_fury", "Righteous Fury", 1, 1, 3,
					"Increases the critical strike chance of Judgment and Censer Strike by {v}%.",
					[_crit(0.03, [&"judgment", &"censer_strike"])]),
				_t(&"swift_censure", "Swift Censure", 1, 3, 2, "Reduces the cooldown of Censure by {v} sec.", [_cd(3.0, &"censure")]),
				_t(&"purifying_pyre", "Purifying Pyre", 2, 1, 2, "Increases Pyre damage by {v}%.",
					[_dmg(0.10, [&"pyre"])], &"righteous_fury"),
				_t(&"mortification", "Mortification", 2, 2, 3, "Increases Penance healing by {v}%.", [_heal(0.10, [&"penance"])]),
				_t(&"final_judgment", "Final Judgment", 3, 1, 1, "Increases all damage you deal by {v}%.",
					[_dmg(0.05, [])], &"purifying_pyre"),
			])
		&"clown":
			return _build([
				_t(&"big_hands", "Big Hands", 0, 0, 5, "Increases Slap damage by {v}%.", [_dmg(0.04, [&"slap"])]),
				_t(&"thick_skin", "Thick Skin", 0, 1, 5, "Increases Stamina by {v}.", [_stat(Stats.Stat.STAMINA, 2)]),
				_t(&"slapstick", "Slapstick", 0, 2, 5, "Increases Strength by {v}.", [_stat(Stats.Stat.STRENGTH, 2)]),
				_t(&"heavier_mallet", "Heavier Mallet", 1, 0, 3, "Increases Squeaky Mallet damage by {v}%.", [_dmg(0.05, [&"squeaky_mallet"])]),
				_t(&"lucky_pie", "Lucky Pie", 1, 1, 3,
					"Increases the critical strike chance of Cream Pie and Squeaky Mallet by {v}%.",
					[_crit(0.03, [&"cream_pie", &"squeaky_mallet"])]),
				_t(&"encore", "Encore", 1, 3, 2, "Reduces the cooldown of Honk by {v} sec.", [_cd(4.0, &"honk")]),
				_t(&"showmanship", "Showmanship", 2, 1, 2, "Increases Grand Finale damage by {v}%.",
					[_dmg(0.10, [&"grand_finale"])], &"lucky_pie"),
				_t(&"pratfall_practice", "Pratfall Practice", 2, 2, 3, "Increases Pratfall healing by {v}%.", [_heal(0.10, [&"pratfall"])]),
				_t(&"showstopper", "Showstopper", 3, 1, 1, "Increases all damage you deal by {v}%.",
					[_dmg(0.05, [])], &"showmanship"),
			])
		_:
			return _build([
				_t(&"iron_fists", "Iron Fists", 0, 0, 5, "Increases Fists damage by {v}%.", [_dmg(0.04, [&"fists"])]),
				_t(&"conditioning", "Conditioning", 0, 1, 5, "Increases Stamina by {v}.", [_stat(Stats.Stat.STAMINA, 2)]),
				_t(&"light_feet", "Light Feet", 0, 2, 5, "Increases Agility by {v}.", [_stat(Stats.Stat.AGILITY, 2)]),
				_t(&"heavy_hands", "Heavy Hands", 1, 0, 3, "Increases Heavy Hook damage by {v}%.", [_dmg(0.05, [&"hook"])]),
				_t(&"pressure_points", "Pressure Points", 1, 1, 3,
					"Increases the critical strike chance of Body Blow and Liver Shot by {v}%.",
					[_crit(0.03, [&"body_blow", &"liver_shot"])]),
				_t(&"unbreakable", "Unbreakable", 1, 3, 2, "Reduces the cooldown of Iron Body by {v} sec.", [_cd(5.0, &"iron_body")]),
				_t(&"crushing_finish", "Crushing Finish", 2, 1, 2,
					"Increases the damage of Overhand Smash, Flurry of Blows and Trip by {v}%.",
					[_dmg(0.10, [&"overhand_smash", &"flurry", &"trip"])], &"pressure_points"),
				_t(&"second_breath", "Second Breath", 2, 2, 3, "Increases Second Wind healing by {v}%.", [_heal(0.10, [&"second_wind"])]),
				_t(&"perfect_discipline", "Perfect Discipline", 3, 1, 1, "Increases all damage you deal by {v}%.",
					[_dmg(0.05, [])], &"crushing_finish"),
			])


static func _build(list: Array) -> Array[Talent]:
	var out: Array[Talent] = []
	out.assign(list)
	return out


static func _t(id: StringName, display_name: String, row: int, col: int, max_rank: int,
		description: String, effects: Array, requires: StringName = &"") -> Talent:
	var t := Talent.new()
	t.id = id
	t.display_name = display_name
	t.row = row
	t.col = col
	t.max_rank = max_rank
	t.description = description
	t.effects.assign(effects)
	t.requires = requires
	return t


static func _stat(stat: Stats.Stat, value: float) -> Dictionary:
	return {"type": Talent.Effect.STAT, "value": value, "stat": stat, "abilities": []}


static func _dmg(value: float, abilities: Array) -> Dictionary:
	return {"type": Talent.Effect.DAMAGE, "value": value, "abilities": abilities}


static func _heal(value: float, abilities: Array) -> Dictionary:
	return {"type": Talent.Effect.HEALING, "value": value, "abilities": abilities}


static func _crit(value: float, abilities: Array) -> Dictionary:
	return {"type": Talent.Effect.CRIT, "value": value, "abilities": abilities}


static func _cost(value: float, abilities: Array) -> Dictionary:
	return {"type": Talent.Effect.COST, "value": value, "abilities": abilities}


static func _cd(seconds: float, ability: StringName) -> Dictionary:
	return {"type": Talent.Effect.COOLDOWN, "value": seconds, "abilities": [ability]}
