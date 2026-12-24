extends SceneTree
## Surfs many days of challenge waves with the casual bot: is every wave catchable, are goals fair?
##   godot --headless --script tools/daily_check.gd -- 90 [verbose]
const Bot := preload("res://tools/bot.gd")
func _initialize() -> void:
	var a := OS.get_cmdline_user_args(); var days := int(a[0]) if a.size() > 0 else 90; var talk := a.size() > 1
	var by := {}; var ends := {}; var styles := {}; var wx := {}; var dead := []; var easy := []
	for k in days:
		var d := Daily.make(Daily.FIRST_DAY + k); var got := [0, 0, 0]; var tries := 8; var sc := []; var caught := 0
		for r in tries:
			var l := Lineup.new(); l.start_daily(d)
			var o := Bot.ride(l, k * 100 + r, -1.0 if r % 4 == 3 else 0.35); ends[o.end] = ends.get(o.end, 0) + 1; caught += int(o.end != "missed"); sc.append(o.score.total())
			for i in 3: got[i] += int(Daily.met(d.goals[i], o.sim, o.score))
			var q0: Array = wx.get(d.weather, [0.0, 0.0, 0.0, 0]); wx[d.weather] = [q0[0] + o.score.total(), q0[1] + float(o.score.finished), q0[2] + float(range(3).any(func(z): return Daily.met(d.goals[z], o.sim, o.score))), q0[3] + 1]
			var st: Array = styles.get(d.style, []); st.append([o.score.total(), o.sim.distance / d.length, o.sim.turns / d.length * 100, o.sim.tube_best, o.sim.clean_airs, o.sim.top_speed * 3.6 / sqrt(d.height / 5.4), float(o.score.finished), o.score.parts]); styles[d.style] = st
		for i in 3:
			var key := "%s %s" % [d.goals[i].kind, ["easy", "medium", "score"][i]]; var v: Array = by.get(key, [0, 0]); by[key] = [v[0] + got[i], v[1] + tries]
		if got[0] + got[1] + got[2] == 0 or caught < tries / 2: dead.append(k + 1)
		if got[0] == tries and got[1] == tries and got[2] == tries: easy.append(k + 1)
		if talk: sc.sort(); print("#%d %-20s %-10s %.1f m %.0f m long  caught %d/%d  goals %s  score %d..%d of %d  %s" % [d.number, d.name, d.style, d.height, d.length, caught, tries, got, sc[0], sc[-1], d.goals[2].need, d.goals.map(func(g): return Daily.goal_text(g))])
	for k in by: print("%-16s met %d%% of rides" % [k, 100 * by[k][0] / by[k][1]])
	for s in styles:
		var v: Array = styles[s]; var p := {}
		var m := func(i): return v.reduce(func(x, y): return x + y[i], 0.0) / v.size()
		for q in v:
			for x in q[7]: p[x] = p.get(x, 0.0) + q[7][x] / v.size()
		print("%-10s score %.0f  dist %.2f  turns/100m %.1f  tube %.2f  airs %.1f  speed %.0f  finish %.2f  %s" % [s, m.call(0), m.call(1), m.call(2), m.call(3), m.call(4), m.call(5), m.call(6), p])
	for s in wx: print("%-6s score %.0f  finish %.2f  any goal %.2f" % [s, wx[s][0] / wx[s][3], wx[s][1] / wx[s][3], wx[s][2] / wx[s][3]])
	print("ends ", ends, "\nno goal in 8 tries: ", dead, "\nall goals every time: ", easy)
	quit()
