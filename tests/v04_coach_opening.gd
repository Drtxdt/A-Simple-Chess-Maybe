extends SceneTree
## Measure the production candidate path at each ordinary first decision.
## Sampling happens after first loading scripts. This is CPU latency, not FPS.
const INTENT := {"mode":"guided","variant":"first","seed":0}
var errors := []
var results := []
var times := {"index":[],"cold":[],"warm":[],"policy_first":[],"policy_repeat":[]}

func _initialize() -> void:
	var start := OpeningFreedom.plain_opening()
	var policy := OpponentPolicy.new()
	var solver := CoachSolver.new(policy)
	for first: Dictionary in ChessRules.legal_actions(start):
		var code := ChessRules.uci(first)
		if code == "e4h7": continue
		var after := ChessRules.apply_unchecked(start,first,true)
		var t := Time.get_ticks_usec()
		var reply := policy.choose(after,INTENT)
		times.policy_first.append(Time.get_ticks_usec()-t)
		t = Time.get_ticks_usec()
		var repeated := policy.choose(after,INTENT)
		times.policy_repeat.append(Time.get_ticks_usec()-t)
		if repeated != reply or not ChessRules.legal_actions(after).has(reply):
			errors.append(code+" nondeterministic or illegal reply")
			continue
		var board := ChessRules.apply_unchecked(after,reply,true)
		var before := JSON.stringify(board.to_dict())
		t = Time.get_ticks_usec()
		var candidates := OpeningFreedom.candidates(board)
		times.index.append(Time.get_ticks_usec()-t)
		t = Time.get_ticks_usec()
		var proof := solver._mapped(board,INTENT)
		times.cold.append(Time.get_ticks_usec()-t)
		var cached := policy.answer_cache.size()
		t = Time.get_ticks_usec()
		var repeated_proof := solver._mapped(board,INTENT)
		times.warm.append(Time.get_ticks_usec()-t)
		if proof.is_empty() or proof != repeated_proof or not solver.verify_line(board,INTENT,proof):
			errors.append(code+" missing repeatable witnessed mate")
		if policy.answer_cache.size() != cached:
			errors.append(code+" repeated white evaluation")
		if before != JSON.stringify(board.to_dict()): errors.append(code+" candidate search changed board")
		results.append({"first":code,"reply":ChessRules.uci(reply),"candidate_count":candidates.size(),"verified":proof,
			"index_us":times.index.back(),"cold_us":times.cold.back(),"warm_us":times.warm.back(),
			"policy_first_us":times.policy_first.back(),"policy_repeat_us":times.policy_repeat.back()})
	if results.size() != 55: errors.append("ordinary opening count")
	var summary := {}
	for metric: String in times:
		var data: Array = times[metric]
		data.sort()
		if data.is_empty(): continue
		summary[metric] = {"median_us":data[data.size()/2],"p95_us":data[ceili(0.95*data.size())-1],"worst_us":data.back()}
	var report := {"cases":results.size(),"failures":errors,"timings":summary,"white_cache_entries":policy.answer_cache.size(),
		"scope":"All 55 ordinary openings. First/repeated reply, indexed candidates, first/repeated mapped proof against same opponent. Headless wall time in microseconds."}
	print(JSON.stringify(report))
	report["results"] = results
	var target := FileAccess.open("res://tests/output/v04_coach_opening.json",FileAccess.WRITE)
	target.store_string(JSON.stringify(report,"  "))
	target.close()
	quit(0 if errors.is_empty() else 1)
