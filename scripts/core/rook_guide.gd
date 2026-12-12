class_name RookGuide
extends RefCounted
## Exact KR/K distance in plies. Both colours, both turns, with or without
## castling. Only ChessRules decides the actual result, including saved draws.

const TABLE_PATH := "res://assets/data/krk.bin"
const BASE := 1 << 19
const SIZE := BASE + 256
const DRAW := -1
const UNSUPPORTED := -2
const RAW_SHA256 := "2212c2e9059f60f9be7a7f9f296a287f43e11dcca608884f0a49b714ae22f7d5"
static var _table: PackedByteArray = _load_table()

static func _load_table() -> PackedByteArray:
	if not FileAccess.file_exists(TABLE_PATH):
		return PackedByteArray()
	var raw := FileAccess.get_file_as_bytes(TABLE_PATH).decompress(SIZE, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() != SIZE: return PackedByteArray()
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(raw)
	if digest.finish().hex_encode() != RAW_SHA256: return PackedByteArray()
	return raw

static func _owner(s: BoardState) -> int:
	if s.white_box != 0 or s.black_box != 0: return 0
	if not s.seat.is_empty() or s.white_ticket != 0 or s.black_ticket != 0: return 0
	if _table.is_empty() or s.cells.count(0) != 61: return 0
	if s.cells.has(-ChessRules.ROOK): return -1
	if s.cells.has(ChessRules.ROOK): return 1
	return 0

static func distance(s: BoardState) -> int:
	var owner := _owner(s)
	if owner == 0: return UNSUPPORTED
	var king := s.cells.find(owner*ChessRules.KING)
	var bare := s.cells.find(-owner*ChessRules.KING)
	if king < 0 or bare < 0: return UNSUPPORTED
	var rook := s.cells.find(owner*ChessRules.ROOK)
	var rights := s.castling
	if owner < 0:
		king ^= 56
		bare ^= 56
		rook ^= 56
		rights >>= 2
	var defence := int(owner != s.turn)
	var index := (defence << 18) | (king << 12) | (rook << 6) | bare
	if king == 4 and ((rook == 7 and (rights & 1)) or (rook == 0 and (rights & 2))):
		index = BASE | (defence << 7) | (int(rook == 7) << 6) | bare
	var d := int(_table[index])
	return UNSUPPORTED if d == 255 else (DRAW if d == 254 else d)

static func can_finish(s: BoardState) -> bool:
	return s.turn == -1 and s.cells.has(-ChessRules.ROOK) and distance(s) > 0

static func choose(s: BoardState, legal: Array = []) -> Dictionary:
	var owner := _owner(s)
	if not owner or distance(s) == UNSUPPORTED: return {}
	if legal.is_empty(): legal = ChessRules.legal_actions(s)
	if not ChessRules.evaluate_outcome(s,legal).is_empty(): return {}
	var attack := s.turn == owner
	var best_score := -100000
	var best: Dictionary = {}
	for move: Dictionary in legal:
		# Converting the lone rook leads to a dead position. Leave it legal for
		# the player, but never offer it as an attacking suggestion.
		if move.get("kind","") == "cannon": continue
		var after := ChessRules.apply_unchecked(s,move)
		var d := distance(after)
		if d == 0: return move # Checkmate also at halfmove 150 or visit five.
		var visits := int(s.repetition.get(ChessRules.position_key(after),0))+1
		var draws := d < 0 or after.halfmove >= 150 or visits >= 5
		if draws and not attack: return move
		var score := (-d if attack else d)*10 - visits
		if draws:
			score = -5000
		elif attack and visits >= 3:
			# Avoid offering a draw claim to the defender when a win is possible.
			score -= 1000
		if score > best_score:
			best_score = score
			best = move
	return best

static func explain(s: BoardState, move: Dictionary) -> String:
	if move.is_empty() or _owner(s) != s.turn or distance(s) <= 0: return ""
	var after := ChessRules.apply_unchecked(s,move,true)
	var d := distance(after)
	if d < 0: return ""
	if d == 0: return CourtText.line("guide.explain_21")
	if not ChessRules.evaluate_outcome(after).is_empty(): return ""
	if move.has("castle"): return CourtText.line("guide.explain_22")
	var target := ChessRules.coord(move.to)
	if absi(s.cells[move.from]) == ChessRules.KING:
		return CourtText.line("guide.explain_23") % target
	if ChessRules.in_check(after,after.turn):
		return CourtText.line("guide.explain_24") % target
	var king := after.cells.find(-s.turn*ChessRules.KING)
	var src := int(move.from)
	var dst := int(move.to)
	var own := after.cells.find(s.turn*ChessRules.KING)
	var block := own + 8*signi(king/8-own/8)
	if block >= 0 and block < 64 and after.cells[block] == 0 and ChessRules.attacks_from(after,own,block) and ChessRules.attacks_from(after,king,block):
		if src%8 == dst%8 and absi(dst%8-king%8) == 1 and absi(dst/8-king/8) > absi(src/8-king/8):
			return CourtText.line("guide.explain_25") % [target,ChessRules.coord(block)]
	if src%8 == dst%8 and absi(dst%8-king%8) == 1 and ChessRules.attacks_from(after,dst,king/8*8+dst%8):
		return CourtText.line("guide.explain_26") % target
	if src/8 == dst/8 and absi(dst/8-king/8) == 1 and ChessRules.attacks_from(after,dst,dst/8*8+king%8):
		return CourtText.line("guide.explain_27") % target
	return CourtText.line("guide.explain_28") % target
