class_name BoardState
extends RefCounted
## Value-like chess state. A=0, H=7, a1=0; white positive, black negative.

var cells := PackedInt32Array()
var turn: int = 1
var castling: int = 0
var en_passant: int = -1
var halfmove: int = 0
var fullmove: int = 1
var white_relic: int = 0
var black_relic: int = 0
## One fixed, previously captured pawn per enabled side; captures never refill it.
var white_ticket: int = 0
var black_ticket: int = 0
var repetition: Dictionary = {}
var last_move: Dictionary = {}

func _init() -> void:
	cells.resize(64)
	cells.fill(0)

func copy() -> BoardState:
	var other := BoardState.new()
	other.cells = cells.duplicate()
	other.turn = turn
	other.castling = castling
	other.en_passant = en_passant
	other.halfmove = halfmove
	other.fullmove = fullmove
	other.white_relic = white_relic
	other.black_relic = black_relic
	other.white_ticket = white_ticket
	other.black_ticket = black_ticket
	other.repetition = repetition.duplicate()
	other.last_move = last_move.duplicate()
	return other

func to_dict() -> Dictionary:
	var result := {"cells": Array(cells), "turn": turn, "castling": castling,
		"en_passant": en_passant, "halfmove": halfmove, "fullmove": fullmove,
		"white_relic": white_relic, "black_relic": black_relic,
		"repetition": repetition.duplicate(), "last_move": last_move.duplicate()}
	# Preserve the exact legacy serialization when no reserve remains.
	if white_ticket != 0: result.white_ticket = white_ticket
	if black_ticket != 0: result.black_ticket = black_ticket
	return result

static func from_dict(data: Dictionary) -> BoardState:
	var result := BoardState.new()
	var raw: Variant = data.get("cells", [])
	if not raw is Array or raw.size() != 64:
		return null
	for i in range(64):
		if not (raw[i] is int or raw[i] is float) or raw[i] != int(raw[i]) or absi(int(raw[i])) > 7:
			return null
		result.cells[i] = int(raw[i])
	if result.cells.count(6) != 1 or result.cells.count(-6) != 1:
		return null
	result.turn = int(data.get("turn", 1))
	if result.turn != 1 and result.turn != -1:
		return null
	result.castling = clampi(int(data.get("castling", 0)), 0, 15)
	result.en_passant = int(data.get("en_passant", -1))
	if result.en_passant != -1 and (result.en_passant < 16 or result.en_passant > 47):
		return null
	result.halfmove = maxi(0, int(data.get("halfmove", 0)))
	result.fullmove = maxi(1, int(data.get("fullmove", 1)))
	result.white_relic = clampi(int(data.get("white_relic", 0)), 0, 1)
	result.black_relic = clampi(int(data.get("black_relic", 0)), 0, 1)
	for key in ["white_ticket", "black_ticket"]:
		var value: Variant = data.get(key, 0)
		if not (value is int or value is float) or not is_finite(float(value)) or value < 0 or value > 1 or value != int(value):
			return null
	result.white_ticket = int(data.get("white_ticket", 0))
	result.black_ticket = int(data.get("black_ticket", 0))
	if data.get("repetition", {}) is Dictionary:
		result.repetition = data.get("repetition", {}).duplicate()
	if data.get("last_move", {}) is Dictionary:
		result.last_move = data.get("last_move", {}).duplicate()
	return result
