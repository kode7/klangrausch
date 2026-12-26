class_name Roll
extends ScrollContainer
## A column that is as high as it needs to be, and beyond `most` pixels a list that rolls. What
## unfolds in it stays in view. The last thing in the column does not unfold.

var _most: float
var _folds: Array[UI.Fold]
var _high := 0.0
var _grew := 0  # frames left to follow; the layout lags behind


func _init(column: Control, most: float, folds: Array[UI.Fold]) -> void:
	_most = most
	_folds = folds
	horizontal_scroll_mode = SCROLL_MODE_DISABLED
	vertical_scroll_mode = SCROLL_MODE_SHOW_NEVER
	size_flags_horizontal = SIZE_EXPAND_FILL
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(column)
	_fit()


func _process(_delta: float) -> void:
	_fit()
	if _grew > 0:
		_grew -= 1
		for f in _folds:
			if f.open:
				ensure_control_visible(f.get_parent().get_child(f.get_index() + 1))  # so that one sees how it goes on
				ensure_control_visible(f)


func _fit() -> void:
	var high := (get_child(0) as Control).get_combined_minimum_size().y
	if high > _high:
		_grew = 3
	_high = high
	custom_minimum_size.y = minf(high, _most)
