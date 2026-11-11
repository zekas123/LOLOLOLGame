extends StaticBody3D

@export var max_health: int = 3
var current_health: int

func _ready() -> void:
	current_health = max_health
	add_to_group("choppable_trees")

func take_damage(amount: int = 1) -> void:
	current_health -= amount
	
	# Покачивание родительской модели при ударе
	var parent_tree = get_parent()
	var tween = create_tween()
	tween.tween_property(parent_tree, "scale", parent_tree.scale * 1.05, 0.05)
	tween.tween_property(parent_tree, "scale", parent_tree.scale, 0.05)
	
	if current_health <= 0:
		chop_down()

func chop_down() -> void:
	get_parent().queue_free()
