extends RefCounted

# Atlas order: SpaceX/Starlink, Tesla, Optimus/Loop, xAI and other labs.
# Rooms common around the surface entrance give way to infrastructure and labs.
const ROOMS = [
	["Ангар возвращения", "chamfer", 12, 11, "landing", [24, 16, 11], [2, 2, 1], 29],
	["Зал захвата", "cross", 12, 10, "axis", [14, 21, 17], [1, 2, 2], 28],
	["Склад теплозащиты", "alcove", 9, 8, "honeycomb", [25, 16, 10], [2, 2, 1], 35],
	["Узел Starlink", "ring", 11, 10, "ring", [12, 18, 19], [1, 2, 2], 21],
	["Ночная Gigafactory", "rect", 13, 9, "rails", [28, 22, 14], [2, 2, 1], 25],
	["Зал Megapack", "L", 11, 10, "conduit", [17, 26, 19], [1, 2, 2], 29],
	["Последний Supercharger", "alcove", 11, 8, "parking", [30, 13, 5], [2, 1, 1], 21],
	["Депо Optimus", "rect", 10, 9, "parking", [19, 24, 20], [1, 2, 2], 26],
	["Полигон Optimus", "chamfer", 12, 10, "slalom", [9, 22, 25], [1, 2, 2], 29],
	["Станция Loop", "narrow", 14, 8, "transit", [23, 24, 18], [2, 2, 1], 34],
	["Камера проходки", "ring", 11, 11, "ring", [8, 21, 27], [1, 2, 2], 30],
	["Колоссус", "rect", 13, 10, "library", [0, 15, 30], [0, 1, 2], 36],
	["Комната Grok", "alcove", 9, 8, "center", [0, 11, 25], [0, 1, 1], 25],
	["Пульт вещания", "L", 10, 8, "edge", [17, 17, 17], [1, 1, 1], 22],
	["Лаборатория Neuralink", "cross", 10, 10, "ring", [0, 10, 25], [0, 1, 1], 25],
	["Кремниевая чистая комната", "chamfer", 12, 10, "center", [0, 9, 30], [0, 1, 2], 22],
]
