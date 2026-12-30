class_name Shell

static func is_windows() -> bool:
	return OS.get_name() == "Windows"


static func program() -> String:
	if is_windows():
		return OS.get_executable_path().get_base_dir().path_join("busybox.exe")
	return "sh"


static func _win_escape(value: String) -> String:
	var out := ""
	var slashes := 0
	for i in value.length():
		var ch := value[i]
		if ch == "\\":
			slashes += 1
		elif ch == "\"":
			out += "\\".repeat(slashes * 2 + 1) + "\""
			slashes = 0
		else:
			if slashes > 0:
				out += "\\".repeat(slashes)
				slashes = 0
			out += ch
	if slashes > 0:
		out += "\\".repeat(slashes * 2)
	return out


static func arguments(script: String, positional: Array = []) -> PackedStringArray:
	var args := PackedStringArray()
	if is_windows():
		args.append("sh")
		var folder := OS.get_executable_path().get_base_dir()
		script = RegEx.create_from_string("nice -n [0-9]+ ").sub(script, "", true)
		var setup := "export PATH='%s':\"$PATH\"; " % folder.replace("'", "'\\''")
		if not positional.is_empty():
			var values := PackedStringArray()
			for value: Variant in positional:
				values.append("'" + str(value).replace("'", "'\\''") + "'")
			setup += "set -- %s; " % " ".join(values)
		script = _win_escape(setup + script)
	args.append_array(["-c", script, "sh"])
	if not is_windows():
		for value: Variant in positional:
			args.append(str(value))
	return args


static func spawn(script: String, positional: Array = []) -> int:
	return OS.create_process(program(), arguments(script, positional))


static func run(script: String, positional: Array = [], output: Array = [], read_stderr := false) -> int:
	return OS.execute(program(), arguments(script, positional), output, read_stderr)


static func has_command(command: String) -> bool:
	return run("command -v -- \"$1\"", [command]) == 0
