extends RefCounted
## Letters printed on the console. Input lives elsewhere, so a shortcut that
## moves has to change here as well.
const LETTERS := {
	"works": "B", "tank": "T", "army": "G", "economy": "C", "directives": "O", "upgrade": "U", "refit": "U",
	"inspect": "I", "primary": "Space", "speed": "F", "alert": "Backspace",
	"hold": "X", "guard": "V", "enter": "J", "mend": "K", "capture": "Y",
	"patrol": "Z", "land": ",", "mark": ".", "unload": "J",
	"scan": "Enter", "fire_silo": "Enter", "protect": "Enter",
}
## Keys that are hard to read as the sign they print, for sentences and headings.
const SPOKEN := {",": "COMMA", ".": "PERIOD"}
