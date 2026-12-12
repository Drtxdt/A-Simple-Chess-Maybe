extends RefCounted
## Immutable by convention. Build after a legal action, before replacing the
## board. Both snapshots are separate copies, never the active session.
var scene := ""
var side := 0
var origin := -1
var target := -1
var item := ""
var effect := ""
var action := {}
var card := ""
var surrendered := ""
var continuing := false
var before: BoardState
var after: BoardState
var route: Array[int] = []
var move := ""
var impact := .837
var seconds := 5.8
var short := false

func capture(board: BoardState, result: Dictionary, identity: String) -> void:
	before = board.copy()
	after = result.state.copy()
	side = board.turn
	origin = result.action.get("from",-1)
	target = result.action.to
	item = identity
	action = result.action.duplicate(true)
	move = ChessRules.uci(action)

func bread() -> void:
	scene = "bread"
	effect = "bun"
	# Choose a real attack which crossed the new obstruction. Prefer a check,
	# then the first square lost beyond the obstruction. No solution search.
	var rank := -1000
	for a in 64:
		if before.cells[a]*side>=0 or absi(before.cells[a]) not in [ChessRules.ROOK,ChessRules.QUEEN,ChessRules.BISHOP]: continue
		for b in 64:
			if a==b or b==target: continue
			var path := ChessRules.attack_path(before,a,b)
			if target not in path or ChessRules.attacks_from(after,a,b): continue
			var score := (100 if before.cells[b]==side*ChessRules.KING else 0)-path.size()
			if score>rank:
				rank = score
				route = path

func printing() -> void:
	scene = "print"
	surrendered = before.seat.get("carbon","")
	effect = ("use" if action.copy else "issue") if action.kind=="card" else "expire"
	card = after.seat.carbon if effect=="issue" else surrendered
	impact = .716 if effect=="issue" else .763
	seconds = 4.92 if effect=="issue" else 2.68

func guest(board: BoardState, identity: String) -> void:
	scene = "guest"
	item = identity
	side = 1
	before = board.copy()
	after = board.copy()
	effect = "death"
	impact = .693
	seconds = 6.44
