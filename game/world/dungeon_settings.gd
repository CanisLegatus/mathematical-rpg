class_name DungeonSettings
extends Resource

@export var size: Vector2i = Vector2i(40, 48)
@export_range(4, 36) var room_count: int = 12
@export_range(0.1, 1.0) var density: float = 0.74
@export_range(0.0, 1.0) var connectivity: float = 0.32
@export_range(0, 100) var enemy_count: int = 8
