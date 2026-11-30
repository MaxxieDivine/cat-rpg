extends Node2D
## Something the rogues can wreck (the rogue raid; base building later):
## world_view.gd puts one under "Markers/Damageables" per layout
## "damageables" entry, at its "at" point. Its looks come from the layout
## (a prop's "damage" art, "only_damaged" decals and debris: see
## scripts/core/camp_damage.gd); the state lives in GameState
## (camp_damage), so this node only shows it: damaged / intact, for the
## remote Inspector and tests.

## The damage id ("den_apprentices", "pile", "paths", "ground"...).
@export var damage_id := ""
## den / pile / paths / ground.
@export var kind := ""
## Wrecked now (read from GameState when the area loads).
@export var damaged := false


func setup(entry: Dictionary, is_damaged: bool) -> void:
	damage_id = str(entry.get("id", ""))
	kind = str(entry.get("kind", ""))
	damaged = is_damaged
	name = "Damageable_" + damage_id
	position = entry.get("at", Vector2.ZERO)
