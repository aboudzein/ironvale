extends RefCounted
## Keep replacements in cover until they can travel as a column. An
## engineer can patch a stationary gun without a trip back to the Depot.
const Terrain = preload("res://game/terrain.gd")
const Siege = preload("siege.gd")
const Base = preload("base.gd")


static func mend(s, state: Dictionary, engineer: Dictionary) -> bool:
	if not Siege.long_road(state) or engineer.inside or engineer.refitting:
		return false
	var gun := {}
	for u in s.units:
		if u.kind != "siege" or u.moving or u.hp == u.max_hp or u.inside or u.refitting or u.retreating or u.mending:
			continue
		# A depot can handle work near home. Keep the field crew
		# free for a vehicle stranded on the far side of the pass.
		if Terrain.distance(u.pos, state.plan.apron) < 850 or Terrain.distance(engineer.pos, u.pos) > 520 or (gun and gun.hp <= u.hp):
			continue
		if Base.ground_guns(s).any(func(b): return Terrain.distance(u.pos, b.pos) <= b.stats.range + 80):
			continue
		gun = u
	return not gun.is_empty() and not s.mend([engineer.id], gun.id)


# Follow a breakthrough on a short road while the leading guns still
# have sight of headquarters. A longer road needs a group in reserve.
static func reinforce(s, state: Dictionary, siege: Array, forward: bool, reserve: bool, send: Callable) -> void:
	if not (forward or reserve) or state.target != state.goal or state.forming or state.commit or state.wave.size() > 3:
		return
	var target: Dictionary = s.scouted[state.goal]
	if target.hp * 3 >= target.max_hp * 2:
		return
	var elapsed: int = s.game.tick - state.launched
	var breach: bool = forward and not Siege.long_road(state) and target.hp * 2 < target.max_hp
	if s.game.time < (Siege.clock(state, Siege.MOBILIZE) if breach else Siege.clock(state, Siege.REINFORCE)) or elapsed < (1800 if breach else 2700):
		return
	var fresh := siege.filter(func(id): return id not in state.wave)
	if fresh.size() < 2:
		return
	state.wave.append_array(fresh)
	if breach or (reserve and state.style == "armor"):
		# A blocked firing position should not stop the rest of the guns.
		for id in fresh:
			send.call([id], state.goal, target.pos)
	else:
		var post: Vector2 = state.approach
		for pos in state.last_positions.values():
			if Terrain.distance(pos, target.pos) < Terrain.distance(post, target.pos):
				post = pos
		send.call(fresh, 0, post)
