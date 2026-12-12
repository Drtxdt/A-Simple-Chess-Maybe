class_name EncounterRevision
extends RefCounted
## A signed revision names one immutable combination of opening, interpretation
## of choices, and chess rules. Visuals are deliberately not part of this key.
const Baseline = preload("res://scripts/core/seat_positions_v06.gd")
const Stagecraft = preload("res://scripts/core/stagecraft_positions.gd")
const LEGACY := "v06"
const KITCHEN := "v07-kitchen"
const STAGE := "v07-stage"
const RELEASE := 3
const RULES := "last-seat-06"
const CATALOG := {
	LEGACY: {"positions":Baseline,"choices":"court-06","rules":RULES},
	KITCHEN: {"positions":Stagecraft,"choices":"court-06","rules":RULES},
	STAGE: {"positions":Stagecraft,"choices":"court-06","rules":RULES}
}

## For a *new* table only. Once opened it keeps this key for its whole life,
## including setbacks, witness suspensions, checkpoint copies, and signing.
static func current(node: int,kind: String = "audience") -> String:
	if kind == "witness" or node not in Stagecraft.NODES: return LEGACY
	if node == 6 and RELEASE >= 1: return KITCHEN
	if node >= 7 and node <= 18 and RELEASE >= 3: return STAGE
	return LEGACY

## Missing and invalid are distinct. Never normalize a sealed historical proof.
static func of(record: Dictionary) -> String:
	var revision: Variant = record.get("revision",LEGACY)
	if not revision is String or not CATALOG.has(revision): return ""
	return revision

## Registration, not the current release switch, determines readability.
## Both stages can verify the kitchen even if their default differs.
static func supports(node: int,kind: String,revision: String) -> bool:
	if not CATALOG.has(revision) or CATALOG[revision].rules != RULES: return false
	if kind == "witness": return revision == LEGACY and node in range(1,18)
	if kind not in ["audience","loss","final"]: return false
	if kind == "final" and node not in range(18,21): return false
	if kind == "loss" and node != 1 and (node not in range(6,18) or node == 15): return false
	if revision == LEGACY: return node in range(1,21)
	if node not in Stagecraft.NODES: return false
	if revision == KITCHEN: return node == 6
	return revision == STAGE and node >= 7 and node <= 18
