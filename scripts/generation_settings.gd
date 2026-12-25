extends TabContainer

const Draw = preload("res://scripts/piece_draw.gd")
var options: Dictionary


func page(title: String, columns: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.name = title
	grid.columns = columns
	grid.add_theme_constant_override("h_separation",12)
	grid.add_theme_constant_override("v_separation",8)
	add_child(grid)
	return grid


func caption(grid: GridContainer, title: String) -> void:
	var label := Label.new()
	label.text = title
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(label)


func number(grid: GridContainer, row, key, low: float, high: float, step_size := 1.0) -> void:
	var field := SpinBox.new()
	field.min_value = low
	field.max_value = high
	field.step = step_size
	field.value = row[key]
	field.custom_minimum_size.x = 112
	field.value_changed.connect(func(value): row[key] = value)
	grid.add_child(field)


func populate(settings: Dictionary) -> void:
	options = settings.duplicate(true)
	var grid := page("Pieces",2)
	caption(grid,"Drop difficulty (%)   •   -1 for progression")
	number(grid,options,"drop",-1,100)
	caption(grid,"Proportion variation (± fraction)")
	number(grid,options,"stretch",0,0.6,0.01)
	for i in Draw.FAMILIES.size():
		caption(grid,Draw.FAMILIES[i]+" weight per shape")
		number(grid,options.weights,i,0,100,0.1)
	for key in ["sizes","angles"]:
		var sizes: bool = key == "sizes"
		grid = page("Sizes" if sizes else "Inclines",4)
		for column in ["Scale (×)" if sizes else "Slope (°)","Weight","Min","Max"]:
			caption(grid,column)
		var names := ["Tiny","Small","Medium","Large","Very large"] if sizes else ["Flat","Slight","Moderate","Steep","Extreme"]
		for i in names.size():
			caption(grid,names[i])
			var row: Array = options[key][i]
			number(grid,row,0,0,100)
			for j in [1,2]:
				if not sizes and i == 0:
					caption(grid,"0")
				else:
					number(grid,row,j,0.2 if sizes else 0.0,3.0 if sizes else 45.0,0.01 if sizes else 1.0)


func problem() -> String:
	if options.get("drop",-2) < -1 or options.get("drop",101) > 100:
		return "Drop difficulty must stay between -1 and 100."
	if options.get("stretch",-1) < 0 or options.get("stretch",1) > 0.6:
		return "Proportion variation must stay between 0 and 0.6."
	var w = options.get("weights",[])
	if not w is Array or w.size() != 5:
		return "Choose weights for all five piece families."
	for weight in w:
		if weight < 0 or weight > 100:
			return "Piece weights must stay between 0 and 100."
	if w[0]+w[1]+w[2]+w[4] == 0:
		return "Give at least one building family a positive weight."
	for key in ["sizes","angles"]:
		var rows = options.get(key,[])
		if not rows is Array or rows.size() != 5:
			return "Choose five ranges in " + key + "."
		var total := 0.0
		for i in rows.size():
			var row = rows[i]
			if not row is Array or row.size() != 3:
				return "Check the ranges in " + key + "."
			if row[0] < 0 or row[0] > 100:
				return "Each range weight must stay between 0 and 100."
			var low := 0.2 if key == "sizes" else 0.0
			var high := 3.0 if key == "sizes" else 45.0
			if row[1] < low or row[2] > high or row[1] > row[2]:
				return "Check the minimum and maximum in " + key + "."
			if key == "angles" and i == 0 and row[2] != 0:
				return "The flat slope must stay at 0 degrees."
			total += row[0]
		if total == 0:
			return "Choose at least one positive weight in " + key + "."
	var s: Array = options.sizes
	if (w[3]>0 and s[0][0]+s[1][0]==0) or s[2][0]+s[3][0]+s[4][0]==0:
		return "Choose a tiny or small size and at least one larger size."
	return ""
