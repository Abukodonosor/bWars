## 32-bit FNV-1a accumulator for hashing sim state.
##
## Kept to 32 bits so every multiply fits in a 64-bit int without overflow,
## which keeps the hash portable.
extends RefCounted

const _PRIME := 16777619
const _MASK := 0xFFFFFFFF

var value: int = 2166136261


func add_int(v: int) -> void:
	# Hash all 8 bytes so large and negative values contribute fully.
	for i in 8:
		value = ((value ^ ((v >> (i * 8)) & 0xFF)) * _PRIME) & _MASK


func add_str(s: String) -> void:
	for b in s.to_utf8_buffer():
		value = ((value ^ b) * _PRIME) & _MASK
	add_int(s.length())


func add_vec(v: Vector2i) -> void:
	add_int(v.x)
	add_int(v.y)
