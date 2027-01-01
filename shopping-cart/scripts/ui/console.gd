class_name DebugConsole
extends CanvasLayer
## In-game debug console, loaded as the `Console` autoload so it works in every level.
## The ` / ~ key opens and closes it; type `help` for the commands. While it is open the game is
## paused (not in multiplayer) and the mouse is free. Up / Down step through earlier commands, Esc closes it.
##
## Layout lives in scenes/ui/console.tscn. The fast-travel destinations are the `destinations`
## export on its root node: each key is a command, each value the level scene it loads.

@export var destinations: Dictionary[String, String] = {}
@export var toggle_key: Key = KEY_QUOTELEFT   ## physical key that opens the console (` / ~)
## The `race` command's level: a destinations key whose scene has a Race node (scenes/race/race.tscn). `race <key>` picks another.
@export var race_level := "garage"
## The `sweep` command's level: a destinations key whose scene has a Sweep node (scenes/sweep/sweep.tscn).
@export var sweep_level := "market"
## The `lotgen` command's level: a destinations key whose scene has a LotGenerator (scenes/lot_gen/lot_generator.tscn).
@export var lot_gen_level := "lotgen"

@onready var _output: RichTextLabel = %Output
@onready var _entry: LineEdit = %Input

var _commands := {}          ## name -> {"run": Callable(args: PackedStringArray), "help": String}
var _history: PackedStringArray = []
var _history_pos := 0
var _was_paused := false
var _mouse_mode := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	add_command("help", _cmd_help, "list the commands")
	add_command("clear", func(_a): _output.clear(), "clear this window")
	add_command("where", _cmd_where, "show which level is loaded")
	add_command("sweep", _cmd_sweep, "supermarket sweep: fill your cart before time's up (sweep nobots: no bots; sweep 60: a 60 s round)")
	add_command("race", _cmd_race, "race to the bottom of the parking garage: 3, 2, 1, go! (race nobots: just players; race downhill: the downhill highway)")
	for place in destinations:
		add_command(place, _travel.bind(place), "fast travel to %s" % destinations[place].get_file())
	add_command(lot_gen_level, _cmd_lotgen, "a freshly generated parking lot (lotgen 45: 45 degree stalls; lotgen 60 7: seed 7; add oneway for one-way aisles)")
	log_line("[color=#8a93a6]Console ready. Type [b]help[/b] for commands.[/color]")


## Adds a console command (other autoloads add theirs, e.g. Net's host/join).
func add_command(name: String, run: Callable, help: String) -> void:
	_commands[name] = {"run": run, "help": help}


## Every command name, in the order they were added (the pause menu makes a button per command).
func command_names() -> Array:
	return _commands.keys()


func command_help(name: String) -> String:
	return _commands[name].help if _commands.has(name) else ""


func is_open() -> bool:
	return visible


func open() -> void:
	if visible:
		return
	visible = true
	_was_paused = get_tree().paused
	var net := get_node_or_null("/root/Net") as NetSession
	if net == null or net.role == NetSession.Role.OFFLINE:   # others are playing: the game goes on
		get_tree().paused = true
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_entry.clear()
	_entry.grab_focus()


func close() -> void:
	if not visible:
		return
	visible = false
	_entry.release_focus()
	get_tree().paused = _was_paused
	Input.mouse_mode = _mouse_mode


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	if key.physical_keycode == toggle_key:
		if not key.echo:
			toggle()
		get_viewport().set_input_as_handled()   # keeps the ` out of the text box
	elif visible and key.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
	elif visible and key.keycode in [KEY_UP, KEY_DOWN] and not _history.is_empty():
		_history_pos = clampi(_history_pos + (-1 if key.keycode == KEY_UP else 1), 0, _history.size())
		_entry.text = _history[_history_pos] if _history_pos < _history.size() else ""
		_entry.caret_column = _entry.text.length()
		get_viewport().set_input_as_handled()


## Connected in the scene to the text box's `text_submitted`.
func _on_input_submitted(text: String) -> void:
	_entry.clear()
	run_command(text)


## Runs one line as if it had been typed. Returns false for an empty or unknown command.
func run_command(line: String) -> bool:
	var words := line.strip_edges().split(" ", false)
	if words.is_empty():
		return false
	if _history.is_empty() or _history[-1] != line.strip_edges():
		_history.append(line.strip_edges())
	_history_pos = _history.size()
	log_line("[color=#6fd08c]>[/color] " + line.strip_edges())
	var name := words[0].to_lower()
	if not _commands.has(name):
		log_line("[color=#ff8a7a]Unknown command '%s'. Type help for the list.[/color]" % name)
		return false
	_commands[name].run.call(words.slice(1))
	return true


func log_line(bbcode: String) -> void:
	_output.append_text(bbcode + "\n")
	print_rich(bbcode)


func _cmd_help(_args: PackedStringArray) -> void:
	var names := _commands.keys()
	var width := 0
	for n in names:
		width = maxi(width, n.length())
	log_line("Commands:")
	for n in names:
		log_line("  [b]%s[/b]%s  %s" % [n, " ".repeat(width - n.length()), _commands[n].help])


func _cmd_where(_args: PackedStringArray) -> void:
	var scene := get_tree().current_scene
	log_line("Loaded: %s" % (scene.scene_file_path if scene else "nothing"))


func _cmd_race(args: PackedStringArray) -> void:
	var net := get_node_or_null("/root/Net")
	if net and net.is_guest():
		log_line("[color=#ffc66d]The host starts races. Type leave to race on your own.[/color]")
		return
	var with_bots := not ("nobots" in args or "solo" in args)
	var place := race_level
	for a in args:
		if destinations.has(a.to_lower()):
			place = a.to_lower()
	var race := get_tree().get_first_node_in_group("race") as Race
	var scene := get_tree().current_scene
	if race and scene and scene.scene_file_path == destinations.get(place, ""):
		log_line("Lining up for the race...")
		close()
		race.start(with_bots)
		return
	Race.start_on_load = true
	Race.bots_on_load = with_bots
	_travel(PackedStringArray(), place)


func _cmd_sweep(args: PackedStringArray) -> void:
	var net := get_node_or_null("/root/Net")
	if net and net.is_guest():
		log_line("[color=#ffc66d]The host starts sweeps. Type leave to shop on your own.[/color]")
		return
	var with_bots := not ("nobots" in args or "solo" in args)
	var seconds := 0.0
	for a in args:
		if a.is_valid_float() and float(a) > 0.0:
			seconds = float(a)
	var sweep := get_tree().get_first_node_in_group("sweep") as Sweep
	var scene := get_tree().current_scene
	if sweep and scene and scene.scene_file_path == destinations.get(sweep_level, ""):
		log_line("Lining up for the sweep...")
		close()
		sweep.start(with_bots, seconds)
		return
	Sweep.start_on_load = true
	Sweep.bots_on_load = with_bots
	Sweep.duration_on_load = seconds
	_travel(PackedStringArray(), sweep_level)


func _cmd_lotgen(args: PackedStringArray) -> void:
	var options := {}
	for a in args:
		if a == "oneway":
			options.two_way = false
		elif a in ["90", "60", "45", "30"] and not options.has("stall_angle"):
			options.stall_angle = int(a)
		elif a.is_valid_int():
			options.seed = int(a)
	LotGenerator.next_options = options
	_travel(PackedStringArray(), lot_gen_level)


func _travel(_args: PackedStringArray, place: String) -> void:
	var path: String = destinations[place]
	var net := get_node_or_null("/root/Net")
	if net and net.is_guest():
		log_line("[color=#ffc66d]The host picks the level. Type leave to play on your own.[/color]")
		return
	if not ResourceLoader.exists(path):
		log_line("[color=#ffc66d]Can't travel to %s yet: %s isn't in the project.[/color]" % [place, path])
		return
	log_line("Travelling to %s..." % place)
	close()
	get_tree().paused = false
	var err := get_tree().change_scene_to_file(path)
	if err != OK:
		log_line("[color=#ff8a7a]Couldn't load %s (error %d).[/color]" % [path, err])
