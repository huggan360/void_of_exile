class_name BossRushWard
extends Node3D
## A compact rolling blue body plus the Battle pack's moving plasma ribbons.
## Replaces the normal boss model during the five-second rolling attack.

static func make(parent: Node3D, radius: float) -> BossRushWard:
	var ward := BossRushWard.new()
	parent.add_child(ward)
	ward.position.y = radius
	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius * 0.95
	sphere.height = radius * 1.9
	sphere.radial_segments = 48
	sphere.rings = 24
	core.mesh = sphere
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/boss_spin_ball.gdshader")
	core.material_override = material
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ward.add_child(core)
	var ball := BinbunFX.make("BattleFX/effects/shield/vfx_plasma_shield_02.tscn")
	if ball:
		ward.add_child(ball)
		BinbunFX.tint(ball, Color(0.3, 0.85, 1.0), Color(0.01, 0.1, 0.65), Color(0.005, 0.01, 0.06))
		ball.scale = Vector3.ONE * radius / 2.0
		ball.set("emission", 1.8)
		ball.set("noise_scroll", Vector2(-1.5, 0.8))
		var shell := ball.get_node_or_null("Shell") as MeshInstance3D
		if shell: shell.hide()
		ball.set("emitting", true)
	return ward


func _process(delta: float) -> void:
	rotate_x(delta * 22.0)
	rotate_z(delta * 4.0)
