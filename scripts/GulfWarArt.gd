class_name GulfWarArt
extends RefCounted

## Authentic 1991 Operation Desert Storm color palette and procedural 2D art helpers.

const DBDU_BASE := Color("#D4B483")       # 6-color desert tan base
const DBDU_LIGHT := Color("#E8D5B5")      # Light sand patch
const DBDU_TAN := Color("#B88B58")        # Medium tan patch
const DBDU_BROWN := Color("#6A472B")      # Chocolate brown patch
const DBDU_DARK := Color("#231C16")       # Black pebble speck
const DBDU_WHITE := Color("#F2ECE1")      # White pebble speck

const ALICE_OLIVE := Color("#5A5D42")     # ALICE web gear / canteen / mag pouch
const BOOT_TAN := Color("#9E8059")        # Desert combat boot
const SKIN_TONE := Color("#D9A882")
const GUN_METAL := Color("#2A2D32")       # M9 Beretta parkerized steel
const GUN_GRIP := Color("#17191C")

const HMMWV_TAN := Color("#C9B282")       # CARC Desert Tan
const HMMWV_DARK := Color("#8D7A54")
const HMMWV_TIRE := Color("#222426")
const HMMWV_GLASS := Color("#6E8894")

const SAND_LIGHT := Color("#DFC293")
const SAND_MID := Color("#C49F68")
const SAND_DARK := Color("#9A7544")
const MUDBRICK := Color("#B48D64")
const MUDBRICK_DARK := Color("#7D5D3F")

## Deterministic chocolate-chip camo spots inside a rectangle.
static func draw_dbdu_rect(canvas: CanvasItem, rect: Rect2, seed_val: int = 1) -> void:
	canvas.draw_rect(rect, DBDU_BASE)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var patch_count := maxi(2, int(rect.size.x * rect.size.y / 65.0))
	for i in patch_count:
		var px := rect.position.x + rng.randf_range(0.0, maxf(1.0, rect.size.x - 5.0))
		var py := rect.position.y + rng.randf_range(0.0, maxf(1.0, rect.size.y - 4.0))
		var pw := rng.randf_range(3.0, minf(7.0, rect.size.x * 0.6))
		var ph := rng.randf_range(2.0, minf(5.0, rect.size.y * 0.5))
		var col := DBDU_BROWN if i % 3 == 0 else (DBDU_TAN if i % 3 == 1 else DBDU_LIGHT)
		canvas.draw_rect(Rect2(px, py, pw, ph), col)
	# Chocolate-chip black/white pebble flecks
	var chip_count := maxi(2, int(rect.size.x * rect.size.y / 90.0))
	for i in chip_count:
		var cx := rect.position.x + rng.randf_range(1.0, maxf(2.0, rect.size.x - 2.0))
		var cy := rect.position.y + rng.randf_range(1.0, maxf(2.0, rect.size.y - 2.0))
		canvas.draw_rect(Rect2(cx, cy, 2.0, 1.5), DBDU_DARK)
		canvas.draw_rect(Rect2(cx + 1.0, cy + 1.0, 1.5, 1.2), DBDU_WHITE)

static func draw_sandbag(canvas: CanvasItem, pos: Vector2, size: Vector2 = Vector2(36, 16)) -> void:
	var r := Rect2(pos, size)
	canvas.draw_rect(r, Color("#B99E74"))
	canvas.draw_rect(r, Color("#7A6342"), false, 1.5)
	canvas.draw_line(pos + Vector2(4, size.y * 0.5), pos + Vector2(size.x - 4, size.y * 0.5), Color("#9B8059"), 1.0)
