class_name ScreenMeshes
extends RefCounted


static func flat_mesh(width: float, aspect: float, tiles: int, curved: bool, curve_segments: int) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(width, width / maxf(aspect, 0.05)) * float(tiles)
	if curved and tiles == 1:
		quad.subdivide_width = curve_segments
	return quad


static func sphere_mesh(radius: float, segments: int, rings: int) -> SphereMesh:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = segments
	sphere.rings = rings
	return sphere
