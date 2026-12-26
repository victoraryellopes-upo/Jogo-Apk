class_name Geo
## Projeção das coordenadas reais (escala 0,3) e pontos de interesse.
const SCALE := 0.3
const MIN := Vector2(-2450, -2350)
const MAX := Vector2(2300, 2350)

static var pois: Dictionary = {}
static var bairros: Array = []

static func ll(lat: float, lon: float) -> Vector2:
	return Vector2((lon + 42.782) * 110900.0 * SCALE, -(lat + 5.09) * 110570.0 * SCALE)

static func setup() -> void:
	pois.clear()
	bairros.clear()
	for p in Data.POIS:
		pois[p[0]] = {"id": p[0], "kind": p[1], "name": p[2], "pos": ll(p[3], p[4]), "price": p[5], "income": p[6]}
	for b in Data.BAIRROS:
		bairros.append({"name": b[0], "style": b[1], "pos": ll(b[2], b[3])})

static func bairro(p: Vector2) -> Dictionary:
	var best: Dictionary = bairros[0]
	var d := INF
	for b in bairros:
		var e: float = p.distance_squared_to(b.pos)
		if e < d:
			d = e
			best = b
	return best
