class_name RulesRng
extends RefCounted
## Small deterministic PRNG (mulberry32), a copy of server/src/engine/rng.ts.
## It must return exactly the same numbers as the server's for the same seed:
## shared/golden/ checks that (client/tests/golden.gd).
##
## WHY the masking: GDScript ints are 64-bit and JavaScript does this math in
## 32 bits, so every step keeps only the low 32 bits.

const MASK := 0xFFFFFFFF
const TWO_32 := 4294967296.0

var _a: int


func _init(rng_seed: int) -> void:
	_a = rng_seed & MASK


## Float in [0, 1).
func next() -> float:
	_a = (_a + 0x6D2B79F5) & MASK
	var t := _a
	t = _imul(t ^ (t >> 15), t | 1)
	t = (t ^ ((t + _imul(t ^ (t >> 7), t | 61)) & MASK)) & MASK
	return float((t ^ (t >> 14)) & MASK) / TWO_32


## Integer in [0, n).
func next_int(n: int) -> int:
	return floori(next() * n)


## Fisher-Yates shuffle in place, as the server does it.
static func shuffle(items: Array, rng: RulesRng) -> Array:
	var i := items.size() - 1
	while i > 0:
		var j := rng.next_int(i + 1)
		var tmp = items[i]
		items[i] = items[j]
		items[j] = tmp
		i -= 1
	return items


## Math.imul for two unsigned 32-bit values: the low 32 bits of the product.
## WHY split: the full product of two 32-bit values overflows 64 bits.
static func _imul(a: int, b: int) -> int:
	a &= MASK
	b &= MASK
	var lo := (a & 0xFFFF) * b
	var hi := (((a >> 16) * b) & 0xFFFF) << 16
	return (lo + hi) & MASK
