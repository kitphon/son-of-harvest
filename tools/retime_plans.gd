extends SceneTree
## Retimes the villagers' day plans for a slower walk (the user, 2026-12-10: the villagers walked too
## fast for their size, so every walking speed was cut to 0.6 of what it was; Ren's, Kota's and Nana's to 0.8:
## the postman's round is one long walk, and the children run about). The speeds in the files
## are the new ones; --factor is new / old (0.6), so the old speed is the file's / factor. They leave
## when they did and get there later; only an entry whose route (not its loop) now ends after the next
## entry starts begins that many minutes earlier (rounded up) (not the day's first walk out of the
## morning's entry: that one leaves when it did, and the next ones follow later). Keeping the old
## arrivals instead took Hachiro off the river an hour early on Sundays. Where the walk runs into an
## entry on another map that has time to spare (home, a shop), that entry starts later instead; the entry before it must then have finished
## its own route by the new start, so it may move up in turn. Entries that then start somewhere else
## than before (after a loop the place depends on the loop's timing) are printed as "moved".
## Prints one JSON line a change for tools/retime_plans.py: {file, path, index, from, to}.
## Usage: --headless --path . --script res://tools/retime_plans.gd -- --factor=0.6 > build/retime_raw.txt

var factor := 0.6
var goal := []   # each entry's route end to keep (INF: free to arrive later)


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--factor="):
			factor = a.substr(9).to_float()
	var out := []
	var common: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/villagers/_common.json"))
	for f in DirAccess.get_files_at("res://data/villagers"):
		if f.begins_with("_") or not f.ends_with(".json"):
			continue
		var v: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/villagers/" + f))
		var speed := float(v.get("speed", common.get("walk_speed", 0.9)))
		var was := factor
		if f in ["ren.json", "kota.json", "nana.json"]:
			factor = 0.8
		for name in v.get("plans", {}):
			_fix("data/villagers/" + f, ["plans", name], v.plans[name], speed, out)
		factor = was
	var c: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/child.json"))
	for st in ["toddler", "child"]:
		var p: Dictionary = c.days[st]
		for name in p.plans:
			_fix("data/child.json", ["days", st, "plans", name], p.plans[name], float(p.speed), out)
	for o in out:
		print(JSON.stringify(o))
	quit()


## [the plan (null when it does not build), each entry's route end, the plan read so far].
func _ends(data: Array, speed: float) -> Array:
	var p := DayPlan.new()
	p.speed = speed
	var err := p._read(data)
	var ends := []
	for i in p.entries.size():
		var e: Dictionary = p.entries[i]
		var at := [e.pos, e.facing, float(e.start)]
		p._steps(data[i].get("route", []) if e.map != DayPlan.AWAY else [], at, [])
		ends.append(at[2])
	return [p if err == "" else null, ends, p]


func _fix(file: String, path: Array, plan: Array, speed: float, out: Array) -> void:
	var old := _ends(plan, speed / factor)
	if old[0] == null:
		push_error("%s %s: the old plan does not build" % [file, path])
		return
	goal = []   # each walk need only end before the next entry starts: they leave when they did
	for e in old[2].entries:
		goal.append(float(e.end))
	var data: Array = plan.duplicate(true)
	for _round in 400:
		var now := _ends(data, speed)
		var ends: Array = now[1]
		var late := -1
		for i in ends.size():
			if ends[i] > goal[i] + 0.001:
				late = i
				break
		if late < 0 and ends.size() < data.size():
			push_error("%s %s: stops reading at entry %d" % [file, path, ends.size()])
			return
		if late < 0:
			if now[0] == null:
				if _later(data, now[2], speed):
					continue
				push_error("%s %s: does not build: %s" % [file, path, _err(data, speed)])
				return
			var p: DayPlan = now[0]
			var fixed := false
			for i in range(1, data.size()):
				if data[i].has("from") or data[i].map != data[i - 1].map:
					continue
				var was: Vector2 = old[2].entries[i].pos
				if (p.entries[i].pos as Vector2).distance_to(was) <= 0.01:
					continue
				# after a loop the place depends on the time: start when they stand where they did
				# (within half an hour back; failing that, when they stand still anywhere in the loop)
				var top := DayPlan.minute_of(data[i].at)
				var lo := maxi(DayPlan.minute_of(data[i - 1].at) + 1, top - 30)
				var m := -1
				for want_place in [true, false]:
					for c in range(top, lo - 1, -1):
						var w := p.where(float(c) - 0.01)
						if not w.moving and (not want_place or (w.pos as Vector2).distance_to(was) <= 0.01):
							m = c
							break
					if m >= 0:
						break
				if m >= 0 and m != top:
					data[i].at = _hm(m)
					goal[i - 1] = minf(goal[i - 1], float(m))
					fixed = true
					break
			if fixed:
				continue
			for i in data.size():
				if str(data[i].at) != str(plan[i].at):
					out.append({"file": file, "path": path, "index": i, "from": str(plan[i].at), "to": str(data[i].at)})
				if not data[i].has("from") and (p.entries[i].pos as Vector2).distance_to(old[2].entries[i].pos) > 0.01:
					out.append({"moved": true, "file": file, "path": path, "index": i, "at": str(data[i].at), "was": str(old[2].entries[i].pos), "now": str(p.entries[i].pos)})
			return
		# arriving on another map with time to spare there: that entry starts later instead
		var n := late + 1
		if n < data.size() and data[n].has("from") and data[n].map != DayPlan.AWAY:
			var t_n := ceili(float(ends[late])) + 1
			var dur := float(_ends(data, speed)[1][n]) - DayPlan.minute_of(data[n].at) if n < ends.size() else 0.0
			if n + 1 >= data.size() or t_n + dur + 1.0 <= DayPlan.minute_of(data[n + 1].at):
				data[n].at = _hm(t_n)
				goal[late] = float(t_n)
				continue
		var t := DayPlan.minute_of(data[late].at) - ceili(float(ends[late]) - float(goal[late]) - 0.001)
		if late == 0:
			push_error("%s %s: the first entry walks late" % [file, path])
			return
		if late == 1 or t <= DayPlan.DAY_START + late:
			# the day's first walk out (or no room before it): it leaves when it did, or as early as it
			# can, and arrives later; the entries after it that it now runs into start later (_later).
			# Leaving home at 6:01 instead of 6:25 would take the spouse out before the farmer is up.
			t = maxi(t, DayPlan.minute_of(plan[late].at)) if late == 1 else DayPlan.DAY_START + late
			data[late].at = _hm(t)
			goal[late] = INF
			continue
		if late >= 2 and plan.size() > 1 and t <= DayPlan.minute_of(plan[1].at) + late - 1:
			goal[late] = INF   # it would have to leave before the day's first walk out: it arrives later
			continue
		data[late].at = _hm(t)
		goal[late - 1] = minf(goal[late - 1], float(t))   # the one before has finished its route by then
		var k := late
		while k > 0 and DayPlan.minute_of(data[k - 1].at) >= DayPlan.minute_of(data[k].at):
			data[k - 1].at = _hm(DayPlan.minute_of(data[k].at) - 1)
			k -= 1
	push_error("%s %s: no fit after 400 rounds" % [file, path])


## An entry whose walk (route and the loop's first round) ends after the next entry starts: the next
## one starts when it is done, a minute on, and the ones after it that it runs into follow. True when
## something moved.
func _later(data: Array, p: DayPlan, speed: float) -> bool:
	for i in p.entries.size() - 1:
		var e: Dictionary = p.entries[i]
		if e.cycle.is_empty() and not e.legs.is_empty() and e.legs[-1].t1 > DayPlan.minute_of(data[i + 1].at):
			var t := ceili(float(e.legs[-1].t1)) + 1
			var k := i + 1
			while k < data.size() and DayPlan.minute_of(data[k].at) < t:
				data[k].at = _hm(t)
				goal[k] = INF
				t += 1
				k += 1
			return true
	return false


func _err(data: Array, speed: float) -> String:
	var p := DayPlan.new()
	p.speed = speed
	return p._read(data)


static func _hm(m: int) -> String:
	return "%02d:%02d" % [(m / 60) % 24, m % 60]
