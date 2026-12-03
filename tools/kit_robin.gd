extends SceneTree
## Kit balance: AI vs AI round robin at Normal, Balanced personality, every kit pair from both
## sides. Prints wins, supers per match and head to head. 25 seeds gives 150 matches per kit.
## godot --headless --path . --script res://tools/kit_robin.gd -- <seeds>

const KITS := ["Ren", "Mei", "Goro", "Sora"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := int(args[0]) if args.size() > 0 else 25
	var wins := [0, 0, 0, 0]
	var played := [0, 0, 0, 0]
	var supers := [0, 0, 0, 0]
	var ticks := 0
	var matches := 0
	var grid := {}
	for a in 4:
		for b in 4:
			if a == b:
				continue
			for seed in seeds:
				var s := GameState.create(seed * 7 + a * 31 + b * 131 + 1, [a, b])
				var ais := [AIController.new(), AIController.new()]
				for i in 2:
					ais[i].fighter_index = i
					ais[i].difficulty = AIController.Difficulty.NORMAL
					ais[i].rng = seed * 53 + a * 7 + b * 3 + i + 1
				for t in 60 * 400:
					var f: Array[InputFrame] = [ais[0].decide(s), ais[1].decide(s)]
					s = Sim.step(s, f)
					for e in s.events:
						if e.type == &"super":
							supers[[a, b][e.who]] += 1
					if s.phase == GameState.Phase.MATCH_END:
						break
				matches += 1
				ticks += s.tick
				played[a] += 1
				played[b] += 1
				var w := s.match_winner
				if w >= 0:
					var kit: int = [a, b][w]
					wins[kit] += 1
					var key := "%d>%d" % [kit, [a, b][1 - w]]
					grid[key] = grid.get(key, 0) + 1
	for k in 4:
		print("  %-5s wins %2d of %2d (%3d%%)  supers per match %.2f" % [KITS[k], wins[k], played[k],
			100 * wins[k] / played[k], supers[k] / float(played[k])])
	print("  avg match %.1f s" % (ticks / 60.0 / matches))
	var rows: Array[String] = []
	for a in 4:
		var cells: Array[String] = []
		for b in 4:
			cells.append("  -" if a == b else "%3d" % grid.get("%d>%d" % [a, b], 0))
		rows.append("  %-5s %s" % [KITS[a], " ".join(cells)])
	print("  head to head (row beat column):\n" + "\n".join(rows))
	quit()
