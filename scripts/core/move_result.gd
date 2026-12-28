class_name MoveResult
extends RefCounted
## Structured output from a single board slide move.
## Used by the UI layer to animate slides, merges, and spawns without
## duplicating any game rules.

var moved: bool = false
var score_gained: int = 0
## Each entry: { "tile_id": int, "from": Vector2i, "to": Vector2i, "value": int }
## Vector2i coordinates use (col, row) i.e. (x, y).
var movements: Array[Dictionary] = []
## Each entry: { "consumed_ids": Array[int], "result_tile": BoardTile, "at": Vector2i, "value": int }
var merges: Array[Dictionary] = []
var spawned_tile: BoardTile = null
var is_game_over: bool = false
var reached_2048: bool = false
