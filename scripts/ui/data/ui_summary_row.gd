class_name UISummaryRow
extends Resource

## One labelled row on the run summary (docs/save-and-settings.md §5.2).
##
## A row either counts up from zero to `value` using `value_format`, or shows
## `value_text` verbatim when the value is not a plain number (run time,
## a danger multiplier).

@export var label_key: String = ""
@export var label_args: Array = []

## Numeric target for the count-up animation.
@export var value: float = 0.0

## `String % value` format applied at every animation step, e.g. "%d" or "×%.1f".
@export var value_format: String = "%d"

## When non-empty this text is shown as-is and the row does not count up.
@export var value_text: String = ""

## Larger type. Restorations on the run row, the Color total on the breakdown.
@export var emphasis: bool = false


static func make(label: String, amount: float, format: String = "%d", args: Array = []) -> UISummaryRow:
	var row := UISummaryRow.new()
	row.label_key = label
	row.label_args = args
	row.value = amount
	row.value_format = format
	return row


static func make_text(label: String, text: String, args: Array = []) -> UISummaryRow:
	var row := UISummaryRow.new()
	row.label_key = label
	row.label_args = args
	row.value_text = text
	return row


## Text for this row at `progress` through the count-up, 0.0 to 1.0.
func text_at(progress: float) -> String:
	if not value_text.is_empty():
		return value_text
	if value_format.contains("d"):
		return value_format % int(round(value * progress))
	return value_format % (value * progress)
