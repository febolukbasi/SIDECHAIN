extends Node
## Starts the game: hands over to the menu, or straight to a screen for tests and demos.


func _ready() -> void:
	Game.menu()
