class_name SeatPositions
extends RefCounted
## Historical callers default to the 0.6 rules. A new table must explicitly
## choose EncounterRevision.current(), and a resumed one uses its recorded key.
const V06 = EncounterRevision.Baseline
const HISTORY := V06.HISTORY
const OLD := V06.OLD
const NEW := V06.NEW
const INK := V06.INK
const WITNESS := V06.WITNESS
const STARTS := V06.STARTS
const TRAPS := V06.TRAPS
const HISTORY_BEGIN := V06.HISTORY_BEGIN
const EVIDENCE := V06.EVIDENCE
const EXTRA := V06.EXTRA

static func page(old: bool, plies: int = 6) -> BoardState:
	return V06.page(old,plies)

static func expansion(node: int, choice: Dictionary, revision: String = EncounterRevision.LEGACY) -> String:
	if not EncounterRevision.supports(node,"audience",revision): return ""
	# All registered content keeps the same entitlement and card vocabulary.
	return V06.expansion(node,choice)

static func prelude(node: int, choice: Dictionary = {}, revision: String = EncounterRevision.LEGACY) -> Array:
	if not EncounterRevision.supports(node,"audience",revision): return []
	return EncounterRevision.CATALOG[revision].positions.prelude(node,choice)

static func illustration(node: int, choice: Dictionary, plies: int = 64, revision: String = EncounterRevision.LEGACY) -> BoardState:
	if not EncounterRevision.supports(node,"audience",revision): return null
	return EncounterRevision.CATALOG[revision].positions.illustration(node,choice,plies)

static func start(node: int, choice: Dictionary = {}, kind: String = "audience", revision: String = EncounterRevision.LEGACY) -> BoardState:
	if choice.has("revision") or not EncounterRevision.supports(node,kind,revision): return null
	var table := "audience" if kind == "loss" else kind
	return EncounterRevision.CATALOG[revision].positions.start(node,choice,table)

static func verify_origin(node: int, origin: BoardState, choice: Dictionary, kind: String, revision: String = EncounterRevision.LEGACY) -> bool:
	if origin == null or (kind != "witness" and (node >= 18) != (kind == "final")): return false
	var expected := start(node,choice,kind,revision)
	return expected != null and SaveStore.same_state(expected,origin)
