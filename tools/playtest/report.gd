extends RefCounted
## Turns what the observer saw into findings and writes report.md (short,
## findings first, details folded) and report.json (everything).

const NAMES := {"camp": "camp", "hunting_grounds": "the Hunting Grounds", "hunting_grounds_2": "Hunting Grounds 2"}


static func clock(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]


static func area_name(id: String) -> String:
	return NAMES.get(id, id.replace("_", " "))


static func cat(id: String) -> String:
	if id == "" or id == "fern":
		return GameState.get_cat_name("fern") if GameState.has_method("get_cat_name") else "Fern"
	var n := GameState.get_cat_name(id) if GameState.has_method("get_cat_name") else ""
	return n if n != "" else id.capitalize()


## Plain data from an observer (for report.json and findings).
static func collect(o) -> Dictionary:
	var follow := {}
	for a in o.follow:
		var per := {}
		for id in o.follow[a]:
			var s: Dictionary = o.follow[a][id]
			per[id] = {"max_lag": snappedf(s["max_lag"], 0.1), "lag_s": snappedf(s["lag_s"], 0.1), "worst_s": snappedf(s["worst_s"], 0.1), "worst_at": snappedf(s["worst_at"], 0.1), "offscreen_s": snappedf(s["offscreen_s"], 0.1), "avg_dist": snappedf(s["dist_sum"] / maxi(1, s["n"]), 0.1), "max_dist": snappedf(s["max_dist"], 0.1)}
		follow[a] = per
	return {
		"t": snappedf(o.t, 0.1), "free_s": snappedf(o.free_s, 0.1), "walked_body": snappedf(o.walked_px / o.body(), 1.0),
		"areas": o.areas_seen, "events": o.events, "locks": o.locks, "scenes": o.scenes, "bubbles": o.bubbles,
		"follow": follow, "heaps": _heaps(o.heaps), "transitions": o.transitions, "talks_missed": o.talks_missed,
		"needs_start": [o.needs_start.x, o.needs_start.y], "needs_end": [o.needs_end.x, o.needs_end.y],
		"logic_ms_avg": snappedf(o.logic_ms_avg(), 0.01), "logic_ms_max": snappedf(o.logic_ms_max, 0.01),
	}


static func _heaps(h: Dictionary) -> Dictionary:
	var out := {}
	for a in h:
		out[a] = {"max_cats": h[a]["max_cats"], "s": snappedf(h[a]["s"], 0.1), "worst_s": snappedf(h[a]["worst_s"], 0.1)}
	return out


## [{level: fail|warn|info|ok, text}] for one run.
static func findings(r: Dictionary, cfg: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if r.get("status", "") == "skipped":
		return out
	var o: Dictionary = r.get("obs", {})
	if o.is_empty():
		return out
	for ev: Dictionary in o["events"]:
		if ev["kind"] == "finding":
			var txt: String = ev["text"]
			out.append({"level": ev.get("level", "warn"), "text": "%s%s (%s)." % [txt.left(1).to_upper(), txt.substr(1), clock(ev["t"])]})
	# Followers keeping their place in line.
	var lag_min := float(cfg.get("lag_min_s", 1.0))
	var any_follow := false
	var lag_bad := false
	for a in o["follow"]:
		any_follow = true
		var bad: Array[String] = []
		var worst := 0.0
		var longest := 0.0
		for id in o["follow"][a]:
			var s: Dictionary = o["follow"][a][id]
			if s["worst_s"] >= lag_min:
				bad.append(cat(id))
				worst = maxf(worst, s["max_lag"])
				longest = maxf(longest, s["worst_s"])
		if not bad.is_empty():
			lag_bad = true
			out.append({"level": "warn", "text": "In %s, %s fell behind their place in line: up to %.1f body lengths, for up to %.1f s at a time." % [area_name(a), _list(bad), worst, longest]})
	if any_follow and not lag_bad:
		var mx := 0.0
		for a in o["follow"]:
			for id in o["follow"][a]:
				mx = maxf(mx, o["follow"][a][id]["max_lag"])
		out.append({"level": "ok", "text": "Followers kept their places in line (never more than %.1f body lengths off)." % mx})
	for a in o.get("heaps", {}):
		var h: Dictionary = o["heaps"][a]
		if h["worst_s"] >= float(cfg.get("heap_min_s", 1.5)):
			out.append({"level": "warn", "text": "In %s, %d cats (Fern counted) stood on top of each other in a heap for %.1f s at a time." % [area_name(a), h["max_cats"], h["worst_s"]]})
	var lost := false
	for tr: Dictionary in o["transitions"]:
		if tr["from"] != tr["to"] and tr["followers_after"] < tr["followers_before"]:
			lost = true
	if any_follow and not lost:
		out.append({"level": "ok", "text": "Every follower arrived with Fern in each new area."})
	# Speech bubbles.
	var bubbles: Array = o["bubbles"]
	var bubble_bad := false
	for b: Dictionary in bubbles:
		var who := cat(b["speaker"])
		var line := "\"%s\"" % b["text"]
		if b["cut"]:
			bubble_bad = true
			var more := ""
			if int(b.get("unheard", 0)) > 0:
				more = " The %d line%s after it never showed." % [b["unheard"], "" if int(b["unheard"]) == 1 else "s"]
			out.append({"level": "warn", "text": "%s's line %s was cut off after %.1f of %.1f s because %s.%s" % [who, line, b["shown_s"], b.get("meant_s", 0.0), b.get("why", "it ended early"), more]})
		elif b["offscreen_s"] > float(cfg.get("bubble_offscreen_s", 0.5)):
			bubble_bad = true
			out.append({"level": "warn", "text": "%s was off screen for %.1f s while saying %s." % [who, b["offscreen_s"], line]})
		elif b["shown_s"] > 0.0 and b["visible_s"] / b["shown_s"] < 0.8:
			bubble_bad = true
			out.append({"level": "warn", "text": "%s's bubble %s was hidden for %.1f of %.1f s." % [who, line, b["shown_s"] - b["visible_s"], b["shown_s"]]})
		elif b["far_s"] > 0.5:
			out.append({"level": "info", "text": "%s was %.0f body lengths from Fern while saying %s." % [who, b["max_dist"], line]})
	if not bubbles.is_empty() and not bubble_bad:
		out.append({"level": "ok", "text": "All %d speech bubbles showed in full over a cat on screen." % bubbles.size()})
	# Control taken.
	for sc: Dictionary in o["scenes"]:
		var lines: Array = sc["lines"]
		var held := 0.0
		var slow := 0.0
		for l: Dictionary in lines:
			held += float(l["held_s"])
			slow = maxf(slow, float(l["typed_s"]))
		var silent: float = sc["s"] - held
		var what := "\"%s\"" % str(sc.get("first", "")).left(40) if str(sc.get("first", "")) != "" else "a scene with no lines"
		if sc["s"] >= float(cfg.get("long_lock_s", 20.0)):
			out.append({"level": "info", "text": "The scene starting %s took %.0f s to read through (%d lines, typing plus the bot's reading time)." % [what, sc["s"], lines.size()]})
		if silent >= float(cfg.get("silent_lock_s", 3.0)) and not lines.is_empty():
			out.append({"level": "info", "text": "During %s, control was taken for %.1f s with no line on screen (cats moving into place)." % [what, silent]})
		if slow >= float(cfg.get("typing_slow_s", 4.0)):
			out.append({"level": "warn", "text": "A line in %s took %.1f s to type out." % [what, slow]})
	for l: Dictionary in o["locks"]:
		if not l["had_text"] and l["s"] >= float(cfg.get("silent_lock_s", 3.0)):
			out.append({"level": "info", "text": "Control was taken for %.1f s with nothing to read (%s, %s)." % [l["s"], area_name(l["area"]), clock(l["t"])]})
	for tr: Dictionary in o["transitions"]:
		if tr["fade_s"] >= float(cfg.get("fade_long_s", 3.5)):
			if tr["from"] == tr["to"]:
				out.append({"level": "info", "text": "A fade in %s (no area change) took %.1f s." % [area_name(tr["from"]), tr["fade_s"]]})
			else:
				out.append({"level": "info", "text": "The fade from %s to %s took %.1f s." % [area_name(tr["from"]), area_name(tr["to"]), tr["fade_s"]]})
	if int(o["needs_end"][0]) <= 0 or int(o["needs_end"][1]) <= 0:
		out.append({"level": "warn", "text": "Hunger or thirst hit zero during the run (%s -> %s)." % [o["needs_start"], o["needs_end"]]})
	if o["logic_ms_max"] >= float(cfg.get("logic_ms_warn", 4.0)):
		out.append({"level": "warn", "text": "Script time per frame reached %.1f ms (average %.2f)." % [o["logic_ms_max"], o["logic_ms_avg"]]})
	if r.get("status", "") == "done":
		out.append({"level": "ok", "text": "Every step finished; Fern never needed a teleport."})
	return out


static func _list(names: Array[String]) -> String:
	if names.size() <= 1:
		return "".join(names)
	return ", ".join(names.slice(0, names.size() - 1)) + " and " + names[names.size() - 1]


const MARK := {"fail": "❌", "warn": "⚠️", "info": "•", "ok": "✅"}


static func write(dir: String, results: Array[Dictionary], cfg: Dictionary, meta: Dictionary) -> void:
	var md: Array[String] = []
	md.append("# Playtest report")
	md.append("")
	md.append("Build %s. The bot played each scenario with a gamepad stick and the interact button at %s size, reading every line before pressing on. %s" % [meta.get("build", ""), meta.get("screen", ""), "Screenshots are in each run's folder (contact_sheet.png shows them all)." if meta.get("shots", false) else "No display, so no screenshots (run under xvfb-run for them)."])
	md.append("")
	md.append("A body length is %d px (Fern's walk frame, nose to tail). This checks that things work and how long they take; it can't tell whether the game is fun." % int(cfg.get("body_px", 23)))
	md.append("")
	md.append("| Scenario | Style | Result | Play time | Control taken | Warnings |")
	md.append("|---|---|---|---|---|---|")
	for r in results:
		var o: Dictionary = r.get("obs", {})
		var f := findings(r, cfg)
		var warns := f.filter(func(x): return x["level"] == "warn" or x["level"] == "fail").size()
		if o.is_empty():
			md.append("| %s | %s | %s | | | |" % [r["label"], r["style"], r.get("status", "")])
		else:
			md.append("| %s | %s | %s | %s | %s | %d |" % [r["label"], r["style"], r["status"], clock(o["t"]), clock(o["t"] - o["free_s"]), warns])
	for r in results:
		md.append("")
		md.append("## %s (%s)" % [r["label"], "trotting" if r["style"] == "trot" else "walking"])
		md.append("")
		if r.get("status", "") == "skipped":
			md.append(r.get("summary", "skipped"))
			continue
		var o: Dictionary = r["obs"]
		var areas: Array = o["areas"].map(func(a): return area_name(a))
		md.append("**%s** in %s of play: %s free, %s with control taken. Route: %s. Walked %d body lengths." % ["Finished" if r["status"] == "done" else "Stopped", clock(o["t"]), clock(o["free_s"]), clock(o["t"] - o["free_s"]), " -> ".join(areas), int(o["walked_body"])])
		md.append("")
		for f in findings(r, cfg):
			md.append("- %s %s" % [MARK.get(f["level"], "•"), f["text"]])
		md.append("")
		md.append("<details><summary>Details</summary>")
		md.append("")
		md.append("Steps:")
		for s: Dictionary in r["steps"]:
			md.append("- %s %s (%s, took %.1f s)%s" % ["✓" if s.get("ok", false) else "✗", s["what"], clock(s["t"]), s["s"], "" if s.get("ok", false) else ": " + str(s.get("why", ""))])
		if not o["bubbles"].is_empty():
			md.append("")
			md.append("| Bubble | Speaker | Shown | Off screen | Distance from Fern |")
			md.append("|---|---|---|---|---|")
			for b: Dictionary in o["bubbles"]:
				md.append("| %s%s | %s | %.1f s | %.1f s | up to %.1f |" % [b["text"], (" (cut off: %s)" % b.get("why", "")) if b["cut"] else "", cat(b["speaker"]), b["shown_s"], b["offscreen_s"], b["max_dist"]])
		if not o["scenes"].is_empty():
			md.append("")
			md.append("| Scene | Area | Lines | Held Fern | Longest typing |")
			md.append("|---|---|---|---|---|")
			for sc: Dictionary in o["scenes"]:
				var slow := 0.0
				for l: Dictionary in sc["lines"]:
					slow = maxf(slow, float(l["typed_s"]))
				md.append("| %s | %s | %d | %.1f s | %.1f s |" % [str(sc.get("first", "")).left(50), area_name(sc["area"]), sc["lines"].size(), sc["s"], slow])
		if not o["follow"].is_empty():
			md.append("")
			md.append("| Area | Cat | Most behind | Longest stretch behind | Average distance from Fern | Off screen |")
			md.append("|---|---|---|---|---|---|")
			for a in o["follow"]:
				for id in o["follow"][a]:
					var s: Dictionary = o["follow"][a][id]
					md.append("| %s | %s | %.1f | %.1f s | %.1f | %.1f s |" % [area_name(a), cat(id), s["max_lag"], s["worst_s"], s["avg_dist"], s["offscreen_s"]])
		md.append("")
		md.append("Hunger / thirst: %s -> %s. Script time per frame: %.2f ms average, %.2f ms worst." % [o["needs_start"], o["needs_end"], o["logic_ms_avg"], o["logic_ms_max"]])
		if not r["shots"].is_empty():
			md.append("")
			md.append("Screenshots (%s-%s/): %s" % [r["id"], r["style"], ", ".join(r["shots"].map(func(s): return "%s (%s)" % [s["file"], clock(s["t"])]))])
		md.append("")
		md.append("</details>")
	var f := FileAccess.open(dir.path_join("report.md"), FileAccess.WRITE)
	f.store_string("\n".join(md) + "\n")
	f.close()
	var j := FileAccess.open(dir.path_join("report.json"), FileAccess.WRITE)
	j.store_string(JSON.stringify(results, "\t"))
	j.close()
