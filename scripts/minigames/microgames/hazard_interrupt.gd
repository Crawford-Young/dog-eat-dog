class_name HazardInterrupt
extends OfficeOverlay

## An office hazard in the middle of a work game: the printer, the reply-all, the
## fish. No warning; that is what makes it a hazard.


func _swing(result: Dictionary) -> float:
	return OfficeEvents.hazard_swing(result, _cfg)
