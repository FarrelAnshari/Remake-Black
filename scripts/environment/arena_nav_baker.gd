class_name ArenaNavBaker
extends NavigationRegion3D

## Ensures the NavigationMesh is baked at runtime if not yet baked in the editor.


func _ready() -> void:
	if navigation_mesh != null and navigation_mesh.get_polygon_count() == 0:
		bake_navigation_mesh(false)
