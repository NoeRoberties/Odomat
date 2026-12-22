## État de la marche à un instant donné, partagé entre le robot et ses modules.
class_name Gait
extends RefCounted

## Position dans le cycle, en radians. Un cycle = un pas de chaque jambe.
var phase := 0.0
## 0 à l'arrêt, 1 à pleine vitesse.
var amount := 0.0
## Direction du mouvement par rapport au regard : x = droite, y = avant.
var direction := Vector2.UP


## Balancement de la jambe droite, de -1 (arrière) à 1 (avant). `left` : jambe gauche.
func swing(left := false) -> float:
	return sin(phase + (PI if left else 0.0)) * amount


## Levée du pied, de 0 (au sol) à 1 (au plus haut).
func lift(left := false) -> float:
	return maxf(cos(phase + (PI if left else 0.0)), 0.0) * amount
