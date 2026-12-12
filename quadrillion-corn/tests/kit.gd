extends RefCounted
## The smallest test kit that is still strict. A test script extends SceneTree,
## builds a Kit, calls `ok`/`eq`, and ends with `quit(kit.finish())`.
##
## `finish` prints exactly one verdict line: `PASS <name> (<n> checks)` or
## `FAIL <name> (<f> failed)`. tests/run.sh also fails any file whose output
## holds a SCRIPT ERROR or ERROR: line, because Godot ends a script with exit
## code 0 even when it cut a function short (AGENTS lesson 2026-09-27).

var name: String
var checks: int = 0
var failures: int = 0


func _init(test_name: String) -> void:
	name = test_name


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		print("FAIL  ", what)


func eq(got: Variant, want: Variant, what: String) -> void:
	checks += 1
	if typeof(got) != typeof(want) or got != want:
		failures += 1
		print("FAIL  ", what, "  got=", got, " want=", want)


func near(got: float, want: float, eps: float, what: String) -> void:
	checks += 1
	if absf(got - want) > eps:
		failures += 1
		print("FAIL  ", what, "  got=", got, " want=", want, " eps=", eps)


## Returns the exit code to hand to `quit`.
func finish() -> int:
	if failures == 0 and checks > 0:
		print("PASS ", name, " (", checks, " checks)")
		return 0
	print("FAIL ", name, " (", failures, " failed, ", checks, " checks)")
	return 1
