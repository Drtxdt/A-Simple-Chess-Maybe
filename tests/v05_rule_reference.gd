extends RefCounted
## Deliberately slow differential oracle. It shares the value container only.
## No calls to ChessRules, production attack helpers, policy, or outcome code.
## Ordinary movement scans every source/target pair, unlike the ray generator.

const P := 1
const N := 2
const B := 3
const R := 4
const Q := 5
const K := 6
const C := 7
const H := 8

static func _between(s: BoardState, a: int, b: int) -> int:
	var dx := b % 8 - a % 8
	var dy := b / 8 - a / 8
	if a == b or (dx != 0 and dy != 0 and absi(dx) != absi(dy)): return -1
	var step := signi(dx) + 8 * signi(dy)
	var count := 0
	var at := a + step
	while at != b:
		if s.cells[at] != 0: count += 1
		at += step
	return count

static func _can_hop(s: BoardState, a: int, b: int) -> bool:
	var x := b % 8 - a % 8
	var y := b / 8 - a / 8
	if [absi(x),absi(y)] not in [[2,1],[1,2]]: return false
	return s.cells[a + x/2 + 8*(y/2)] == 0

static func _threat(s: BoardState, a: int, b: int) -> bool:
	if a == b: return false
	var piece := s.cells[a]
	var dx := b % 8 - a % 8
	var dy := b / 8 - a / 8
	match absi(piece):
		P: return dy == signi(piece) and absi(dx) == 1
		H: return _can_hop(s,a,b)
		N: return [absi(dx), absi(dy)] in [[1, 2], [2, 1]]
		K: return absi(dx) <= 1 and absi(dy) <= 1
		B: return absi(dx) == absi(dy) and _between(s, a, b) == 0
		R: return (dx == 0 or dy == 0) and _between(s, a, b) == 0
		Q: return (dx == 0 or dy == 0 or absi(dx) == absi(dy)) and _between(s, a, b) == 0
		C: return (dx == 0 or dy == 0) and _between(s, a, b) == 1
	return false

static func checked(s: BoardState, side: int) -> bool:
	var king := s.cells.find(side * K)
	if king < 0: return true
	for a in range(64):
		if s.cells[a] * side < 0 and _threat(s, a, king): return true
	return false

static func _ordinary(s: BoardState, first: bool = false, convert: bool = false) -> Array:
	var result: Array = []
	for a in range(64):
		if s.cells[a] * s.turn <= 0: continue
		if convert and absi(s.cells[a]) not in [B,R]: continue
		for b in range(64):
			if a == b or s.cells[b] * s.turn > 0 or absi(s.cells[b]) == K: continue
			var dx := b % 8 - a % 8
			var dy := b / 8 - a / 8
			var piece := (C if absi(s.cells[a]) == R else H) if convert else absi(s.cells[a])
			var move := {"from": a, "to": b, "kind": ("cannon" if piece == C else "horse") if convert else "move", "promotion": 0}
			var possible := false
			match piece:
				P:
					if dx == 0 and s.cells[b] == 0:
						possible = dy == s.turn or (dy == 2 * s.turn and a / 8 == (1 if s.turn == 1 else 6) and s.cells[a + 8 * s.turn] == 0)
					elif absi(dx) == 1 and dy == s.turn:
						possible = s.cells[b] * s.turn < 0
						if s.cells[b] == 0 and b == s.en_passant and s.cells[b - s.turn * 8] == -s.turn * P:
							possible = true
							move.ep = true
				H: possible = _can_hop(s,a,b)
				N: possible = [absi(dx), absi(dy)] in [[1, 2], [2, 1]]
				K:
					possible = absi(dx) <= 1 and absi(dy) <= 1
					if absi(dx) == 2 and dy == 0 and a == (4 if s.turn == 1 else 60) and not checked(s, s.turn):
						var wing := 0 if dx > 0 else 1
						var bit := wing + (0 if s.turn == 1 else 2)
						var rook := a + (3 if dx > 0 else -4)
						if s.castling & (1 << bit) and s.cells[rook] == s.turn * R and _between(s, a, rook) == 0:
							var cross := s.copy()
							cross.cells[a] = 0
							cross.cells[a + signi(dx)] = s.turn * K
							if not checked(cross, s.turn):
								possible = true
								move.castle = rook
				B: possible = absi(dx) == absi(dy) and _between(s, a, b) == 0
				R: possible = (dx == 0 or dy == 0) and _between(s, a, b) == 0
				Q: possible = (dx == 0 or dy == 0 or absi(dx) == absi(dy)) and _between(s, a, b) == 0
				C: possible = (dx == 0 or dy == 0) and _between(s, a, b) == (0 if s.cells[b] == 0 else 1)
			if not possible: continue
			for promotion: int in ([N, B, R, Q] if piece == P and b / 8 in [0, 7] else [0]):
				move.promotion = promotion
				if not checked(apply(s, move), s.turn):
					result.append(move.duplicate())
					if first: return result
	return result

# For each ordinary defence inspect all actual black checking replies.
# A recursive terminal query only asks if any escape exists. On the first
# legal ordinary action we may stop; with none the box is unconditionally
# available in check. Each return has removed one ticket before this test.
static func _allows_mate(s: BoardState, m: Dictionary) -> bool:
	var t := apply(s,m,true)
	if s.halfmove >= 100 or int(s.repetition.get(key(s),0)) >= 3: return false
	if t.halfmove >= 100 or int(t.repetition.get(key(t),0)) >= 3: return false
	if outcome(t) != "": return false
	for answer: Dictionary in legal(t):
		var leaf := apply(t,answer,true)
		if checked(leaf,1) and legal(leaf,true).is_empty(): return true
	return false

static func legal(s: BoardState, first: bool = false) -> Array:
	var ordinary := _defences(s,first)
	if first and not ordinary.is_empty(): return ordinary
	if s.turn == -1 and s.black_box == 1:
		ordinary.append_array(_ordinary(s,first,true))
	elif s.turn == 1 and s.white_box == 1 and checked(s,1):
		var specials := _ordinary(s,first,true)
		if not specials.is_empty():
			for evasion: Dictionary in ordinary:
				if not _allows_mate(s,evasion): return ordinary
			ordinary.append_array(specials)
	return ordinary

static func _defences(s: BoardState, first: bool) -> Array:
	var result := _ordinary(s, first)
	if first and not result.is_empty(): return result
	if (s.white_ticket if s.turn == 1 else s.black_ticket) != 1: return result
	for target in range(64):
		if target / 8 in [0, 7] or s.cells[target] != 0: continue
		var move := {"kind": "return_pawn", "to": target}
		var child := apply(s, move)
		assert(child.white_ticket + child.black_ticket < s.white_ticket + s.black_ticket)
		if checked(child, s.turn): continue
		if checked(child, child.turn) and legal(child, true).is_empty(): continue
		result.append(move)
		if first: return result
	return result

static func apply(s: BoardState, move: Dictionary, record: bool = false) -> BoardState:
	var t := s.copy()
	var b: int = move.to
	if move.get("kind", "move") == "return_pawn":
		t.cells[b] = s.turn
		if s.turn == 1: t.white_ticket = 0
		else: t.black_ticket = 0
		t.halfmove = 0
		t.en_passant = -1
	else:
		var a: int = move.from
		var original := s.cells[a]
		var capture := s.cells[b]
		var moving := original
		if move.get("kind", "move") in ["cannon","horse"]:
			moving = s.turn * (C if move.kind == "cannon" else H)
			if s.turn == 1: t.white_box = 0
			else: t.black_box = 0
		if move.get("ep", false):
			capture = s.cells[b - s.turn * 8]
			t.cells[b - s.turn * 8] = 0
		t.cells[a] = 0
		t.cells[b] = s.turn * int(move.promotion) if move.get("promotion", 0) != 0 else moving
		if move.has("castle"):
			t.cells[int(move.castle)] = 0
			t.cells[(a + b) / 2] = s.turn * R
		if absi(original) == K: t.castling &= (12 if s.turn == 1 else 3)
		for corner in [0, 7, 56, 63]:
			if a == corner or b == corner:
				t.castling &= ~{0: 2, 7: 1, 56: 8, 63: 4}[corner]
		t.en_passant = (a + b) / 2 if absi(original) == P and absi(b - a) == 16 else -1
		t.halfmove = 0 if capture != 0 or absi(original) == P or move.get("kind", "move") in ["cannon","horse"] else s.halfmove + 1
	t.turn = -s.turn
	t.fullmove = s.fullmove + int(s.turn == -1)
	t.last_move = move.duplicate()
	if record:
		var k := key(t)
		t.repetition[k] = int(t.repetition.get(k, 0)) + 1
	return t

static func key(s: BoardState) -> String:
	var ep := -1
	if s.en_passant >= 0:
		for a in range(64):
			if s.cells[a] != s.turn * P: continue
			if absi(a % 8 - s.en_passant % 8) != 1 or s.en_passant / 8 - a / 8 != s.turn: continue
			if s.cells[s.en_passant] != 0 or s.cells[s.en_passant - s.turn * 8] != -s.turn * P: continue
			if not checked(apply(s, {"from": a, "to": s.en_passant, "ep": true}), s.turn): ep = s.en_passant
	var result := str(Array(s.cells)) + ":%d:%d:%d:%d:%d" % [s.turn, s.castling, ep, s.white_relic, s.black_relic]
	if s.white_ticket or s.black_ticket: result += ":tickets:%d:%d" % [s.white_ticket, s.black_ticket]
	if s.court or s.white_box + s.black_box > 0: result += ":court:%d:%d:%d" % [int(s.court),s.white_box,s.black_box]
	return result

static func dead(s: BoardState) -> bool:
	if s.white_ticket or s.black_ticket: return false
	var material: Array = []
	var colors: Array = []
	for i in range(64):
		if absi(s.cells[i]) in [0, K]: continue
		material.append(absi(s.cells[i]))
		if absi(s.cells[i]) == B: colors.append((i % 8 + i / 8) % 2)
	if material.is_empty() or (material.size() == 1 and material[0] in [N, B, C, H]): return true
	if material.any(func(piece: int) -> bool: return piece != B): return false
	if (s.white_box and s.cells.has(B)) or (s.black_box and s.cells.has(-B)): return false
	return colors.all(func(color: int) -> bool: return color == colors[0])

static func outcome(s: BoardState) -> String:
	if legal(s, true).is_empty():
		return ("black_win" if s.turn == 1 else "white_win") if checked(s, s.turn) else "stalemate"
	if dead(s): return "dead_position"
	if s.halfmove >= 150: return "seventy_five"
	if int(s.repetition.get(key(s), 0)) >= 5: return "fivefold"
	return ""

static func notation(move: Dictionary) -> String:
	var target := "abcdefgh"[int(move.to) % 8] + str(int(move.to) / 8 + 1)
	if move.get("kind", "move") == "return_pawn": return "P@" + target
	var value := "abcdefgh"[int(move.from) % 8] + str(int(move.from) / 8 + 1) + target
	if move.get("promotion", 0): value += ".pnbrqkc"[int(move.promotion)]
	if move.get("kind","move") == "horse": return value + "h"
	return value + ("c" if move.get("kind", "move") == "cannon" else "")
