class_name CliArgs
extends RefCounted
## The command line of a tool or bot scene (what follows `--`): `--name=value`
## options, `--name` flags and plain words, checked against what the tool
## declares, so a misspelt or unknown option stops the tool instead of being
## ignored. `--help` (also `--h`, `-h`) is always known.
##
## A tool parses, reads its values (which checks them too), then asks `stop`:
##   var cli := CliArgs.parse("res://tools/x.tscn -- [options]", {"--seed=N": "the map seed", "--max": "maximised"})
##   var map_seed := cli.int_value("seed", 1)
##   if cli.stop(get_tree()):
##       return
## An option's key is its usage form: `--name=WHAT` takes a value, `--name` is a flag.

## Exit code for a refused command line; 0 is a run that worked, 1 one that failed.
const EXIT_USAGE := 2

## The tool's own full help text; empty: built from the usage line and the options.
var help := ""

## The usage line, without "usage: " (printed with the errors and atop the help).
var _usage := ""
## Option name -> its usage form (`--seed=N`, `--max`), in the order declared.
var _forms: Dictionary[String, String] = {}
## Option name -> its one line of help.
var _helps: Dictionary[String, String] = {}
## How many plain words the tool takes.
var _max_words := 0
## Option name -> the value given ("true" for a flag).
var _values: Dictionary[String, String] = {}
var _words: Array[String] = []
## Why the command line is refused; empty: it is fine.
var _errors: Array[String] = []
var _wants_help := false


## Reads the user arguments against `options` (usage form -> one line of help);
## at most `max_words` plain words are allowed.
static func parse(usage: String, options: Dictionary, max_words: int = 0) -> CliArgs:
	var cli := CliArgs.new()
	cli._usage = usage
	cli._max_words = max_words
	for form: String in options:
		var name := form.trim_prefix("--").get_slice("=", 0)
		cli._forms[name] = form
		cli._helps[name] = str(options[form])
	cli._read(OS.get_cmdline_user_args())
	return cli


## Whether the option or flag was given.
func has(name: String) -> bool:
	return _values.has(name)


## The option's value as given, or `default`.
func text(name: String, default: String = "") -> String:
	return str(_values.get(name, default))


## The option's whole number, or `default`; anything else is an error.
func int_value(name: String, default: int) -> int:
	if not has(name):
		return default
	var v := text(name)
	if not v.is_valid_int():
		fail("--%s wants a whole number, not \"%s\"" % [name, v])
		return default
	return v.to_int()


## The option's number, or `default`; anything else is an error.
func float_value(name: String, default: float) -> float:
	if not has(name):
		return default
	var v := text(name)
	if not v.is_valid_float():
		fail("--%s wants a number, not \"%s\"" % [name, v])
		return default
	return v.to_float()


## The option's value, which must be one of `allowed`, or `default`.
func choice(name: String, allowed: Array, default: String) -> String:
	if not has(name):
		return default
	var v := text(name)
	if not v in allowed:
		fail("--%s must be one of %s, not \"%s\"" % [name, ", ".join(allowed.map(func(x: Variant) -> String: return str(x))), v])
		return default
	return v


## Checks the option's comma list: each entry must be one of `allowed`, or the whole value "all".
func check_list(name: String, allowed: Array) -> void:
	var v := text(name)
	if v == "all":
		return
	for entry in v.split(",", false):
		if not entry in allowed:
			fail("--%s: unknown entry \"%s\" (have: %s, or all)" % [name, entry, ", ".join(allowed)])


## The plain words (not options), in order.
func words() -> Array[String]:
	return _words.duplicate()


## Every option given, name -> value (a flag's value is "true").
func values() -> Dictionary[String, String]:
	return _values.duplicate()


## Refuses the command line with `message` (a tool's own check of a value).
func fail(message: String) -> void:
	_errors.append(message)


## Whether the tool should not run: after `--help` (printed, exit 0) or with
## a refused command line (the errors and the usage line printed, exit EXIT_USAGE).
## Call it after reading the values, so their errors count too.
func stop(tree: SceneTree) -> bool:
	if _wants_help:
		print(help_text())
		tree.quit(0)
		return true
	if _errors.is_empty():
		return false
	for e in _errors:
		printerr("error: " + e)
	printerr("usage: %s   (--help: every option)" % _usage)
	tree.quit(EXIT_USAGE)
	return true


## What `--help` prints: `help` if the tool set it, else the usage line and
## every option with its line of help.
func help_text() -> String:
	if help != "":
		return help
	var lines: Array[String] = ["usage: " + _usage]
	var width := 6
	for name: String in _forms:
		width = maxi(width, _forms[name].length())
	for name: String in _forms:
		lines.append("  %s  %s" % [_forms[name].rpad(width), _helps[name]])
	lines.append("  %s  %s" % ["--help".rpad(width), "this text"])
	return "\n".join(lines)


func _read(args: PackedStringArray) -> void:
	for a in args:
		if a in ["--help", "--h", "-h"]:
			_wants_help = true
		elif a.begins_with("--"):
			_read_option(a)
		elif _words.size() < _max_words:
			_words.append(a)
		else:
			fail("unexpected argument \"%s\"" % a)


func _read_option(a: String) -> void:
	var kv := a.substr(2).split("=", true, 1)
	var name := kv[0]
	if not _forms.has(name):
		fail("unknown option --%s" % name)
		return
	var takes_value := "=" in _forms[name]
	if takes_value and kv.size() < 2:
		fail("%s needs a value: %s" % [a, _forms[name]])
	elif not takes_value and kv.size() > 1:
		fail("--%s takes no value" % name)
	else:
		_values[name] = kv[1] if takes_value else "true"
