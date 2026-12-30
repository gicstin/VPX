extends RefCounted

const HISTORY_LIMIT := 10000

var items := PackedStringArray()
var items_hash := 0
var remaining: Array[String] = []
var slots := {}
var members := {}
var history: Array[String] = []
var cursor := -1
var upcoming := ""
var upcoming_queue: Array[String] = []
var round_complete := false
var rng := RandomNumberGenerator.new()


func _init() -> void:
	rng.randomize()


func sync(list: PackedStringArray, current: String) -> void:
	var list_hash := hash(list)
	if list_hash != items_hash or list.size() != items.size():
		items = list
		items_hash = list_hash
		members.clear()
		for path in items:
			members[path] = true
		history.clear()
		cursor = -1
		upcoming = ""
		upcoming_queue.clear()
		round_complete = false
		_refill("")
	if members.has(current):
		visit(current)


func rekey(mapping: Dictionary) -> void:
	for i in items.size():
		items[i] = mapping.get(items[i], items[i])
	for i in remaining.size():
		remaining[i] = mapping.get(remaining[i], remaining[i])
	for i in history.size():
		history[i] = mapping.get(history[i], history[i])
	upcoming = mapping.get(upcoming, upcoming)
	for i in upcoming_queue.size():
		upcoming_queue[i] = mapping.get(upcoming_queue[i], upcoming_queue[i])
	members.clear()
	for path: String in items:
		members[path] = true
	slots.clear()
	for i in remaining.size():
		slots[remaining[i]] = i
	items_hash = hash(items)


func visit(path: String) -> void:
	if cursor >= 0 and history[cursor] == path:
		return
	if cursor + 1 < history.size() and history[cursor + 1] == path:
		cursor += 1
		return
	history.resize(cursor + 1)
	history.append(path)
	if history.size() > HISTORY_LIMIT + HISTORY_LIMIT / 4:
		history = history.slice(history.size() - HISTORY_LIMIT)
	cursor = history.size() - 1
	round_complete = false
	_take(path)
	upcoming_queue.erase(path)
	upcoming = upcoming_queue[0] if not upcoming_queue.is_empty() else ""


func next() -> String:
	if cursor + 1 < history.size():
		cursor += 1
		return history[cursor]
	var path := peek_next()
	if path.is_empty():
		return ""
	upcoming_queue.erase(path)
	upcoming = upcoming_queue[0] if not upcoming_queue.is_empty() else ""
	visit(path)
	return path


func previous() -> String:
	if cursor <= 0:
		return ""
	cursor -= 1
	return history[cursor]


func peek_next() -> String:
	var ahead := peek_ahead(1)
	return ahead[0] if not ahead.is_empty() else ""


func peek_ahead(count: int) -> Array[String]:
	var result: Array[String] = []
	if count <= 0:
		return result
	var pos := cursor + 1
	while pos < history.size() and result.size() < count:
		result.append(history[pos])
		pos += 1
	var kept: Array[String] = []
	for path in upcoming_queue:
		if slots.has(path) and path not in kept:
			kept.append(path)
	upcoming_queue = kept
	var q := 0
	while q < upcoming_queue.size() and result.size() < count:
		if upcoming_queue[q] not in result:
			result.append(upcoming_queue[q])
		q += 1
	if result.size() < count and (items.size() >= 2 or cursor < 0):
		if remaining.is_empty():
			_refill(history[cursor] if cursor >= 0 else "")
		var pool: Array[String] = []
		for path in remaining:
			if path not in upcoming_queue and path not in result:
				pool.append(path)
		while result.size() < count and not pool.is_empty():
			var idx := rng.randi_range(0, pool.size() - 1)
			var pick := pool[idx]
			pool[idx] = pool[-1]
			pool.pop_back()
			upcoming_queue.append(pick)
			result.append(pick)
	upcoming = upcoming_queue[0] if not upcoming_queue.is_empty() else ""
	return result


func peek_previous() -> String:
	return history[cursor - 1] if cursor > 0 else ""


func peek_behind(count: int) -> Array[String]:
	var result: Array[String] = []
	var pos := cursor - 1
	while pos >= 0 and result.size() < count:
		result.append(history[pos])
		pos -= 1
	return result


func seen_count() -> int:
	return items.size() if round_complete else items.size() - remaining.size()


func _refill(skip: String) -> void:
	remaining.clear()
	slots.clear()
	for path in items:
		if path != skip:
			slots[path] = remaining.size()
			remaining.append(path)


func _take(path: String) -> void:
	var slot: int = slots.get(path, -1)
	if slot < 0:
		return
	var last: String = remaining[-1]
	remaining[slot] = last
	slots[last] = slot
	remaining.pop_back()
	slots.erase(path)
	if remaining.is_empty():
		round_complete = true
