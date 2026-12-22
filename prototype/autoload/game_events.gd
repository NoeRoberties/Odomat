## Signaux globaux, pour que les objets du monde ne dépendent pas de l'interface.
extends Node

@warning_ignore("unused_signal")
signal dialogue_requested(speaker: String, lines: PackedStringArray)
