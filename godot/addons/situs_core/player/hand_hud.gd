extends Label3D

## hand_hud.gd – Kleines HUD an einem Controller, nur für den eigenen Spieler.
##
## Das Schild ist eine Node in xr_player.tscn (LeftHand/Hud und RightHand/Hud, je mit dem Kind
## "Warning" für die rote Zeile). Lage, Drehung und Größe stellt man dort im 3D-Editor ein, der
## Blindtext zeigt, wie es aussieht. Zur Laufzeit ersetzt das Skript den Text durch die Einträge.
## Einträge: set_entry("schluessel", "Text"), rote Warnzeile: set_warning("Text").

## Schlüssel → Text, in der Reihenfolge des ersten Setzens angezeigt
var _entries: Dictionary = {}
var _warning: Label3D = null


func _ready() -> void:
	text = ""
	_warning = get_node_or_null("Warning") as Label3D
	if _warning != null:
		_warning.text = ""
		_warning.visible = false


## Setzt oder ändert einen Eintrag; ein leerer Text entfernt ihn.
func set_entry(key: String, value: String) -> void:
	if value.is_empty():
		_entries.erase(key)
	else:
		_entries[key] = value
	text = "\n\n".join(PackedStringArray(_entries.values()))
	_place_warning()


## Rote Warnzeile unter den Einträgen; ein leerer Text blendet sie aus.
func set_warning(value: String) -> void:
	if _warning == null:
		return
	_warning.text = value
	_warning.visible = not value.is_empty()
	_place_warning()


## Die Warnzeile hängt direkt unter dem letzten Eintrag (in der Richtung der Zeilen).
func _place_warning() -> void:
	if _warning == null or not _warning.visible:
		return
	_warning.position = Vector3(0.0, -get_aabb().size.y - 0.012, 0.0)
