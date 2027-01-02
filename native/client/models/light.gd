extends RefCounted
## Lets a painted shader brighten for a moment, for whatever was just selected. It works on
## the finished paint, so stains, scans and stripes all keep their place in it.
## light.gdshaderinc says how much each color gains.


## `from` is where the vertex function finds how brightly it is lit, from 0 to 1.
static func lit(code: String, from: String) -> String:
	# The fragment function closes the file.
	return code.insert(code.rfind("}"), "\n\tALBEDO = brightened(ALBEDO, lit);\n").replace("void vertex() {",
		"#include \"res://client/models/light.gdshaderinc\"\nvarying float lit;\n\nvoid vertex() {\n\tlit = %s;" % from)
