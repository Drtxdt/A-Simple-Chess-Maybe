extends SceneTree
const Content = preload("res://scripts/core/lost_found_content.gd")
var failures: Array = []
var checks := 0
func verify(ok: bool, title: String) -> void:
	checks += 1
	if not ok: failures.append(title)
func after(state: BoardState,code: String) -> BoardState:
	return ChessRules.apply_action(state,ChessRules.find_action(state,code)).state
func _initialize() -> void:
	var ticket := after(Content.state("theirs"),"a6h6")
	var report := DefenceReport.inspect(ticket)
	verify(report.escapes.is_empty() and report.special.size()==1 and ChessRules.uci(report.special[0])=="P@h7","ticket")
	var first := ChessRules.court_opening()
	for move in ["e4b7","h5g4","b7g2","g4f5","a2f2"]: first=after(first,move)
	report=DefenceReport.inspect(first)
	verify(not report.hidden.is_empty() and report.outcome=="","secret")
	verify(DefenceReport.summary(report).contains(CourtText.line("tactics.secret")) and not DefenceReport.summary(report).contains("e6f4h"),"no leak before reveal")
	verify(DefenceReport.pages(report)[0].text.contains("e6f4h"),"explicit reveal")
	var known := DefenceReport.inspect(first,["horse"])
	verify(known.hidden.is_empty() and DefenceReport.summary(known).contains("e6f4h"),"learned")
	var final := SeatPositions.page(false)
	verify(DefenceReport.inspect(after(final,"a8d8")).escapes==[ChessRules.square("c7")],"one escape")
	verify(DefenceReport.inspect(after(final,"e8c8")).outcome=="black_win","king closes")
	var printed := SeatRules.setup(ChessRules.from_fen(SeatPositions.INK),14,{"black":["bun"]})
	report = DefenceReport.inspect(after(printed,"+bun@e5"))
	verify(report.special.size()==2 and report.escapes.size()==6 and report.total==8,"2 carbon + 6 king")
	var kitchen := SeatPositions.start(6)
	verify(kitchen!=null and SaveStore.valid_board(kitchen.to_dict()),"valid kitchen")
	print(JSON.stringify({"checks":checks,"failures":failures}))
	quit(int(not failures.is_empty()))
