extends RefCounted
## The same kind of thing is drawn in one go: first every plate, then every picture,
## then every sign and every word. Card by card it would cost the graphics card twice
## as much. Whoever draws puts what goes over the plates in here and ends with paint().
var light := []
var art := []
var marks := []
var signs := []
var words := []


func paint() -> void:
	for layer in [light, art, marks, signs, words]:
		for each: Callable in layer:
			each.call()
