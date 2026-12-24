extends RefCounted
## A script object a scene holds; one that needs an argument to be made.
signal spent
var name_of := ""
var amount := 0.1
var owner_of: WeakRef = null
var next: RefCounted = null
func _init(p_name: String) -> void:
	name_of = p_name
