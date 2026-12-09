extends RefCounted
## Фабрика мобов: создаёт настроенный экземпляр `MobBase` по id (`copper_slime`, `goleling`, `wolf`, `mushnub`).

const MobBaseScript := preload("res://src/mobs/mob_base.gd")


static func spawn(mob_id: StringName) -> MobBase:
	var m := MobBaseScript.new()
	m.mob_id = mob_id
	match mob_id:
		&"copper_slime":
			m.display_name_key = "mobs.copper_slime"
			m.model_scene_path = "res://assets/mobs/copper_slime.glb"
			m.model_scale = 38.0
			m.collider_radius = 52.0
			m.collider_height = 90.0
			m.hp_bar_height = 120.0
			m.max_hp = 36
			m.attack_damage = 8
			m.attack_cooldown = 1.4
			m.attack_range = 165.0
			m.aggro_range = 750.0
			m.aggressive = true
			m.walk_speed = 115.0
			m.chase_speed = 215.0
			m.anim_idle = "Armature|Slime_Idle"
			m.anim_walk = "Armature|Slime_Walk"
			m.anim_chase = "Armature|Slime_Walk"
			m.anim_attack = "Armature|Slime_Attack"
			m.anim_hit = ""
			m.anim_death = "Armature|Slime_Death"
			m.drops = [
				{"id": &"copper", "min": 1, "max": 2, "chance": 1.0},
				{"id": &"pebble", "min": 1, "max": 2, "chance": 0.60},
			]
		&"goleling":
			m.display_name_key = "mobs.goleling"
			m.model_scene_path = "res://assets/mobs/goleling.glb"
			m.model_scale = 42.0
			m.collider_radius = 60.0
			m.collider_height = 135.0
			m.hp_bar_height = 170.0
			m.max_hp = 68
			m.attack_damage = 14
			m.attack_cooldown = 1.6
			m.attack_range = 195.0
			m.aggro_range = 920.0
			m.aggressive = true
			m.walk_speed = 140.0
			m.chase_speed = 260.0
			m.anim_idle = "Flying_Idle"
			m.anim_walk = "Flying_Idle"
			m.anim_chase = "Fast_Flying"
			m.anim_attack = "Punch"
			m.anim_hit = "HitReact"
			m.anim_death = "Death"
			m.drops = [
				{"id": &"stone", "min": 1, "max": 3, "chance": 1.0},
				{"id": &"copper", "min": 1, "max": 2, "chance": 0.80},
				{"id": &"coal", "min": 1, "max": 2, "chance": 0.65},
			]
		&"wolf":
			m.display_name_key = "mobs.wolf"
			m.model_scene_path = "res://assets/mobs/wolf.glb"
			m.model_scale = 45.0
			m.collider_radius = 58.0
			m.collider_height = 125.0
			m.hp_bar_height = 155.0
			m.max_hp = 54
			m.attack_damage = 12
			m.attack_cooldown = 1.25
			m.attack_range = 190.0
			m.aggro_range = 1050.0
			m.aggressive = true
			m.walk_speed = 155.0
			m.chase_speed = 365.0
			m.anim_idle = "Idle"
			m.anim_walk = "Walk"
			m.anim_chase = "Gallop"
			m.anim_attack = "Attack"
			m.anim_hit = "Idle_HitReact_Left"
			m.anim_death = "Death"
			m.drops = [
				{"id": &"stick", "min": 1, "max": 3, "chance": 0.85},
				{"id": &"pebble", "min": 1, "max": 2, "chance": 0.50},
			]
		&"mushnub":
			m.display_name_key = "mobs.mushnub"
			m.model_scene_path = "res://assets/mobs/mushnub.glb"
			m.model_scale = 34.0
			m.collider_radius = 46.0
			m.collider_height = 105.0
			m.hp_bar_height = 135.0
			m.max_hp = 28
			m.attack_damage = 5
			m.attack_cooldown = 1.5
			m.attack_range = 155.0
			m.aggro_range = 550.0
			m.aggressive = false  # Мирный, пока не ударишь
			m.walk_speed = 110.0
			m.chase_speed = 210.0
			m.anim_idle = "Idle"
			m.anim_walk = "Walk"
			m.anim_chase = "Walk"
			m.anim_attack = "Bite_Front"
			m.anim_hit = "HitRecieve"
			m.anim_death = "Death"
			m.drops = [
				{"id": &"stick", "min": 1, "max": 2, "chance": 0.85},
			]
	return m
