class_name PopupDismiss


static func outside_press(viewport: Viewport, event: InputEvent) -> bool:
	var button := event as InputEventMouseButton
	if button == null or not button.pressed or button.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return false
	var windows := viewport.get_embedded_subwindows()
	for window in windows:
		var popup := window as Popup
		if popup != null and popup.visible and Rect2(popup.position, popup.size).has_point(button.position):
			return false
	var dismissed := false
	for window in windows:
		var popup := window as Popup
		if popup != null and popup.visible:
			popup.hide()
			dismissed = true
	return dismissed
