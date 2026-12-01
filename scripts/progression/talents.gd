class_name Talents
extends RefCounted
## A player's picks in their class tree. Classic rules: one point per level
## from 2, tier N opens after N x TIER_POINTS points, and a talent with
## `requires` needs that talent maxed. No unlearning yet (Reset only, until
## there are trainers).
##
## Effects are written straight onto the player's ability resources, from a
## snapshot of their untalented values, plus one "talents" Stats bonus. So
## tooltips, cooldown sweeps, costs and class mechanics all see talented numbers.

signal changed

const TIER_POINTS := 5
const COLUMNS := 4
const STATS_SOURCE := &"talents"
## Ability fields talents can change, restored from the snapshot before reapplying.
const ABILITY_FIELDS: Array[String] = ["min_amount", "max_amount", "per_point_amount", "cooldown", "cost", "crit_bonus"]

var tree: Array[Talent] = []
var tree_name := ""

var _player: Player
var _ranks := {}  # id -> rank
var _base := {}   # Ability -> {field: value}


func _init(player: Player) -> void:
	_player = player
	tree = TalentBook.tree(player.class_id)
	tree_name = "%s Talents" % ClassBook.display_name(player.class_id)


func rank(t: Talent) -> int:
	return _ranks.get(t.id, 0)


func find(id: StringName) -> Talent:
	for t in tree:
		if t.id == id:
			return t
	return null


func spent() -> int:
	var n := 0
	for r: int in _ranks.values():
		n += r
	return n


func unspent() -> int:
	return LevelRules.talent_points(_player.level) - spent()


## "" if `t` can take another rank, otherwise why not (for tooltips).
func blocker(t: Talent) -> String:
	if rank(t) >= t.max_rank:
		return "Maxed"
	var needed := t.row * TIER_POINTS
	if spent() < needed:
		return "Requires %d points in %s" % [needed, tree_name]
	if t.requires != &"":
		var req := find(t.requires)
		if req != null and rank(req) < req.max_rank:
			return "Requires %d points in %s" % [req.max_rank, req.display_name]
	if unspent() <= 0:
		return "No talent points"
	return ""


func learn(t: Talent) -> bool:
	if blocker(t) != "":
		return false
	_ranks[t.id] = rank(t) + 1
	apply()
	return true


func reset() -> void:
	_ranks.clear()
	apply()


## Saved form: {talent id: rank}.
func to_data() -> Dictionary:
	var out := {}
	for id: StringName in _ranks:
		out[String(id)] = _ranks[id]
	return out


## Re-learns saved ranks tier by tier through the normal rules, so a save can
## never hold more than the level allows. Unknown talents are skipped.
func load_data(data: Dictionary) -> void:
	_ranks.clear()
	var ordered := tree.duplicate()
	ordered.sort_custom(func(a: Talent, b: Talent) -> bool: return a.row < b.row)
	for t: Talent in ordered:
		for i in clampi(int(data.get(String(t.id), 0)), 0, t.max_rank):
			if blocker(t) != "":
				break
			_ranks[t.id] = rank(t) + 1
	apply()


## Rewrites the player's abilities and stat bonus from the current ranks.
func apply() -> void:
	var abilities: Array[Ability] = _player.abilities.duplicate()
	if _player.auto_attack != null:
		abilities.append(_player.auto_attack)
	for a in abilities:
		if not _base.has(a):
			var snapshot := {}
			for field in ABILITY_FIELDS:
				snapshot[field] = a.get(field)
			_base[a] = snapshot
		for field: String in _base[a]:
			a.set(field, _base[a][field])

	var stat_bonus := {}
	for t in tree:
		var r := rank(t)
		if r == 0:
			continue
		for e: Dictionary in t.effects:
			var v: float = e["value"] * r
			if e["type"] == Talent.Effect.STAT:
				stat_bonus[e["stat"]] = stat_bonus.get(e["stat"], 0.0) + v
				continue
			for a in abilities:
				if not e["abilities"].is_empty() and a.id not in e["abilities"]:
					continue
				_apply_to(a, e["type"], v)

	if stat_bonus.is_empty():
		_player.stats.remove_bonus(STATS_SOURCE)
	else:
		_player.stats.set_bonus(STATS_SOURCE, stat_bonus)
	changed.emit()


static func _apply_to(a: Ability, type: Talent.Effect, v: float) -> void:
	match type:
		Talent.Effect.DAMAGE, Talent.Effect.HEALING:
			var wanted := Ability.Effect.DAMAGE if type == Talent.Effect.DAMAGE else Ability.Effect.HEAL
			if a.effect == wanted:
				a.min_amount *= 1.0 + v
				a.max_amount *= 1.0 + v
				a.per_point_amount *= 1.0 + v
		Talent.Effect.CRIT:
			a.crit_bonus += v
		Talent.Effect.COOLDOWN:
			if not a.is_auto_attack:  # An auto-attack's cooldown is its swing time.
				a.cooldown = maxf(a.cooldown - v, 0.0)
		Talent.Effect.COST:
			a.cost *= maxf(1.0 - v, 0.0)
