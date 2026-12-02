extends RefCounted

## stroke_codec.gd – Punkte eines Strichs komprimieren: Raster von 0,5 mm, Differenzen als int16
## plus die Strichstärke als uint8 in 0,25 mm (7 Byte je Punkt). Sender und Empfänger rechnen auf
## demselben Raster, es gibt keinen Drift. Ein Punkt ist ein Vector4i (x, y, z, Breite).

const UNIT := 0.0005
const WIDTH_UNIT := 0.00025
const MAX_DELTA := 32000   # größter Sprung je Achse (16 m) ohne Überlauf
const POINT_BYTES := 7


static func quantize(p: Vector3) -> Vector3i:
	return Vector3i(roundi(p.x / UNIT), roundi(p.y / UNIT), roundi(p.z / UNIT))


static func to_world(q: Vector3i) -> Vector3:
	return Vector3(q) * UNIT


static func quantize_width(w: float) -> int:
	return clampi(roundi(w / WIDTH_UNIT), 1, 255)


static func width_of(wq: int) -> float:
	return wq * WIDTH_UNIT


static func point(q: Vector3i, w: float) -> Vector4i:
	return Vector4i(q.x, q.y, q.z, quantize_width(w))


static func xyz(p: Vector4i) -> Vector3i:
	return Vector3i(p.x, p.y, p.z)


## true, wenn der Schritt von a nach b in ein int16-Differenzpaket passt.
static func fits(a: Vector3i, b: Vector3i) -> bool:
	var d := (b - a).abs()
	return d.x <= MAX_DELTA and d.y <= MAX_DELTA and d.z <= MAX_DELTA


## Differenzen zum jeweiligen Vorgänger, beginnend bei prev. points: Array von Vector4i.
static func encode(prev: Vector3i, points: Array) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(points.size() * POINT_BYTES)
	var o := 0
	var last := prev
	for p: Vector4i in points:
		var q := xyz(p)
		var d := q - last
		bytes.encode_s16(o, d.x)
		bytes.encode_s16(o + 2, d.y)
		bytes.encode_s16(o + 4, d.z)
		bytes.encode_u8(o + 6, p.w)
		o += POINT_BYTES
		last = q
	return bytes


static func decode(prev: Vector3i, bytes: PackedByteArray) -> Array:
	var out: Array = []
	var last := prev
	var o := 0
	while o + POINT_BYTES <= bytes.size():
		last += Vector3i(bytes.decode_s16(o), bytes.decode_s16(o + 2), bytes.decode_s16(o + 4))
		out.append(Vector4i(last.x, last.y, last.z, bytes.decode_u8(o + 6)))
		o += POINT_BYTES
	return out
