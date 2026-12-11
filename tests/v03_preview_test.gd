extends SceneTree
## Hypothetical consequences share the rules, preserve the source, and explain real enemies.
var checks := 0
var failures: Array[String] = []

func check(ok: bool,why: String) -> void:
	checks += 1
	if not ok:
		failures.append(why)
		printerr("FAIL: ",why)

func step(state: BoardState,code: String) -> BoardState:
	var result := ChessRules.apply_action(state,ChessRules.find_action(state,code))
	check(result.ok,"fixture legal "+code)
	return result.state

func _initialize() -> void:
	var start := Prologue.checkpoint()
	var stable := MovePreview.signature(start)
	for action: Dictionary in ChessRules.legal_actions(start):
		var preview := MovePreview.inspect(start,action)
		check(preview.legal and MovePreview.signature(start) == stable,"preview cannot alter source "+ChessRules.uci(action))
		for ray: Dictionary in preview.rays:
			check(signi(preview.state.cells[ray.from]) == -signi(preview.state.cells[ray.to]),"cannon threat points only at the enemy king")
	var king_move := MovePreview.inspect(start,ChessRules.find_action(start,"h2g1"))
	check(king_move.rays.is_empty(),"white cannon does not threaten its own white king")
	var interpose := MovePreview.inspect(start,ChessRules.find_action(start,"f7h6"))
	check(interpose.rays.size() == 1 and interpose.rays[0].screens.size() == 2,"knight visibly creates a second screen")
	check(not interpose.rays[0].can_attack,"two screens stop cannon attack")
	var state := step(step(step(start,"h2g1"),"e6d7"),"a2h2")
	var reply := OpponentPolicy.new().choose(state,{"mode":"guided","variant":"first","seed":0})
	check(ChessRules.uci(reply) == "h7h2","preview uses the actual production capture")
	var after: BoardState = ChessRules.apply_action(state,reply).state
	var loss := MovePreview.explain_loss(state,after,reply)
	check(loss.text.contains("白王") and loss.text.contains("白炮") and loss.text.contains("车"),"loss describes the actual king screen and captured rook")
	check(loss.screens == [ChessRules.square("h5")],"loss highlights the actual intervening piece")
	var ep := LessonModel.state_for(LessonModel.get_exercise(3))
	var ep_before := MovePreview.signature(ep)
	var shadow := MovePreview.inspect(ep,ChessRules.find_action(ep,"e4d3"))
	check(shadow.captured_square == ChessRules.square("d4") and shadow.state.cells[ChessRules.square("d4")] == 0,"preview captures the passed pawn at its real square")
	check(shadow.state.cells[ChessRules.square("e4")] == 0 and shadow.state.en_passant == -1,"en passant clears both old cells and consumes the temporary right")
	check(MovePreview.signature(ep) == ep_before and ep.en_passant == ChessRules.square("d3"),"source keeps its en-passant right")
	var castle := LessonModel.state_for(LessonModel.get_exercise(2))
	var castle_before := MovePreview.signature(castle)
	var coordinated := MovePreview.inspect(castle,ChessRules.find_action(castle,"e8g8"))
	check(coordinated.state.cells[ChessRules.square("f8")] == -ChessRules.ROOK and coordinated.state.cells[ChessRules.square("g8")] == -ChessRules.KING,"castling preview moves both pieces")
	check(MovePreview.signature(castle) == castle_before,"castling preview does not consume source rights")
	var pawn := LessonModel.state_for(LessonModel.get_exercise(1))
	var crowned := MovePreview.inspect(pawn,ChessRules.find_action(pawn,"e2e1n"))
	check(crowned.final_piece == -ChessRules.KNIGHT and pawn.cells[ChessRules.square("e2")] == -ChessRules.PAWN,"promotion preview shows chosen shape without committing")
	var report := {"checks":checks,"failures":failures}
	var file := FileAccess.open("res://tests/output/v03_preview.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
