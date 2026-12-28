class_name UndoHistory
extends RefCounted
## Bounded stack of deep-copied BoardModel state snapshots for Undo and Revive.

const DEFAULT_MAX_ENTRIES := 25

var max_entries: int = DEFAULT_MAX_ENTRIES
var _stack: Array[Dictionary] = []


func _init(p_max_entries: int = DEFAULT_MAX_ENTRIES) -> void:
	max_entries = maxi(1, p_max_entries)


func push_snapshot(board_dict: Dictionary) -> void:
	_stack.append(board_dict.duplicate(true))
	while _stack.size() > max_entries:
		_stack.pop_front()


func can_undo() -> bool:
	return not _stack.is_empty()


func size() -> int:
	return _stack.size()


func peek_snapshot() -> Dictionary:
	if _stack.is_empty():
		return {}
	return _stack.back().duplicate(true)


func pop_snapshot() -> Dictionary:
	if _stack.is_empty():
		return {}
	return _stack.pop_back()


## Pops up to `steps` snapshots and returns the earliest popped snapshot.
## Useful for multi-turn Game Over Revive.
func pop_steps(steps: int) -> Dictionary:
	var count := mini(maxi(1, steps), _stack.size())
	var target: Dictionary = {}
	for _i in range(count):
		target = _stack.pop_back()
	return target


func clear() -> void:
	_stack.clear()


func to_array() -> Array:
	var out: Array = []
	for snap in _stack:
		out.append(snap.duplicate(true))
	return out


func load_from_array(entries: Array) -> void:
	_stack.clear()
	for entry in entries:
		if entry is Dictionary:
			_stack.append(entry.duplicate(true))
	while _stack.size() > max_entries:
		_stack.pop_front()
