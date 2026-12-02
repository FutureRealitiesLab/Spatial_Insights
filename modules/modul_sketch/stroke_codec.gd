extends RefCounted

## stroke_codec.gd – Punkte eines Strichs komprimieren: Raster von 0,5 mm, Differenzen als int16
## (6 Byte je Punkt). Sender und Empfänger rechnen auf demselben Raster, es gibt keinen Drift.

const UNIT := 0.0005
const MAX_DELTA := 32000   # größter Sprung je Achse (16 m) ohne Überlauf


static func quantize(p: Vector3) -> Vector3i:
	return Vector3i(roundi(p.x / UNIT), roundi(p.y / UNIT), roundi(p.z / UNIT))


static func to_world(q: Vector3i) -> Vector3:
	return Vector3(q) * UNIT


## true, wenn der Schritt von a nach b in ein int16-Differenzpaket passt.
static func fits(a: Vector3i, b: Vector3i) -> bool:
	var d := (b - a).abs()
	return d.x <= MAX_DELTA and d.y <= MAX_DELTA and d.z <= MAX_DELTA


## Differenzen zum jeweiligen Vorgänger, beginnend bei prev.
static func encode(prev: Vector3i, points: Array) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(points.size() * 6)
	var o := 0
	var last := prev
	for q: Vector3i in points:
		var d := q - last
		bytes.encode_s16(o, d.x)
		bytes.encode_s16(o + 2, d.y)
		bytes.encode_s16(o + 4, d.z)
		o += 6
		last = q
	return bytes


static func decode(prev: Vector3i, bytes: PackedByteArray) -> Array:
	var out: Array = []
	var last := prev
	var o := 0
	while o + 6 <= bytes.size():
		last += Vector3i(bytes.decode_s16(o), bytes.decode_s16(o + 2), bytes.decode_s16(o + 4))
		out.append(last)
		o += 6
	return out
