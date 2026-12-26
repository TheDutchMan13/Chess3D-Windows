class_name GameUI
extends CanvasLayer
## Side panel, new game window, promotion picker and messages.

signal new_game(options: Dictionary)
signal undo
signal flip
signal top_view
signal style_toggled
signal promoted(kind: int)
signal sound_toggled(on: bool)
signal quality_toggled(on: bool)
signal hint
signal save_game
signal open_games
signal replay_command(what: String)
signal replay_game(id: String)
signal delete_game(id: String)

const PANEL := 300.0
const LOOK := {
	wood = {panel = Color("2b1b11"), ink = Color("f6ead8"), soft = Color("cdb596"), accent = Color("d9a85c"), on = Color("23160d"), line = Color("5a3d28")},
	glass = {panel = Color("111e29"), ink = Color("eaf4fb"), soft = Color("a3bccb"), accent = Color("7fd0e8"), on = Color("06212b"), line = Color("2f4a5c")},
}
const TIMES := [0, 5, 10, 15, 30]

var root := Control.new()
var _theme := Theme.new()
var _panel := PanelContainer.new()
var _top := _player_row()
var _bottom := _player_row()
var _status := Label.new()
var _moves := RichTextLabel.new()
var _style_button := Button.new()
var _undo_button := Button.new()
var _dialog := PanelContainer.new()
var _shade := ColorRect.new()
var _promo := PanelContainer.new()
var _promo_row := HBoxContainer.new()
var _banner := PanelContainer.new()
var _banner_text := Label.new()
var _banner_sub := Label.new()
var _cancel := Button.new()
var _start := Button.new()
var _opts := {}
var _sound := CheckButton.new()
var _quality := CheckButton.new()
var _title := Label.new()
var _heading := SystemFont.new()
var _live_rows: Array[Control] = []
var _replay_rows: Array[Control] = []
var _hint_button := Button.new()
var _save_button := Button.new()
var _play_button: Button
var _review_button: Button
var _better_button: Button
var _from_here_button: Button
var _library := PanelContainer.new()
var _library_list := VBoxContainer.new()
var _eval := Control.new()
var _eval_white := ColorRect.new()
var _eval_text := Label.new()


func _player_row() -> Dictionary:
	var row := HBoxContainer.new()
	var who := Label.new()
	var clock := Label.new()
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.clip_text = true
	row.add_child(who)
	row.add_child(clock)
	return {row = row, name = who, clock = clock}


func _ready() -> void:
	_heading.font_names = PackedStringArray(["Georgia", "Times New Roman", "DejaVu Serif", "serif"])
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _theme
	add_child(root)
	_build_panel()
	_build_banner()
	_shade.color = Color(0, 0, 0, 0.55)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.visible = false
	root.add_child(_shade)
	_build_dialog()
	_build_promotion()
	_build_library()
	_build_eval()
	set_style("wood")


func _button(text: String, action: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 44
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	b.pressed.connect(action)
	return b


func _build_panel() -> void:
	_panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_panel.offset_left = -PANEL
	root.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_panel.add_child(box)
	_title.text = "Chess 3D"
	_title.add_theme_font_override("font", _heading)
	_title.add_theme_font_size_override("font_size", 28)
	box.add_child(_title)
	box.add_child(_top.row)
	box.add_child(_bottom.row)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)
	box.add_child(HSeparator.new())
	_moves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_moves.scroll_following = true
	_moves.bbcode_enabled = true
	_moves.meta_underlined = false
	_moves.meta_clicked.connect(func(m): replay_command.emit("goto " + str(m)))
	box.add_child(_moves)
	box.add_child(HSeparator.new())
	var steps := HBoxContainer.new()
	for it in [["|<", "start", "First move (Home)"], ["<", "back", "Back one move (Left)"], ["Play", "play", "Play or pause (Space)"],
			[">", "next", "Forward one move (Right)"], [">|", "end", "Last move (End)"]]:
		var s := _button(it[0], func(): replay_command.emit(it[1]), it[2])
		steps.add_child(s)
		if it[1] == "play":
			_play_button = s
	var r1 := HBoxContainer.new()
	_review_button = _button("Review game", func(): replay_command.emit("review"), "Stockfish checks every move")
	_review_button.theme_type_variation = "AccentButton"
	_better_button = _button("Better move", func(): replay_command.emit("better"), "Show what Stockfish would have played")
	r1.add_child(_review_button)
	r1.add_child(_better_button)
	var r2 := HBoxContainer.new()
	_from_here_button = _button("Play from here", func(): replay_command.emit("resume"), "Start playing from this position")
	r2.add_child(_from_here_button)
	r2.add_child(_button("Close", func(): replay_command.emit("close"), "Back to your game (Esc)"))
	for row in [steps, r1, r2]:
		box.add_child(row)
		_replay_rows.append(row)
		row.visible = false
	var tools := HBoxContainer.new()
	for it in [[_hint_button, "Hint", hint], [_save_button, "Save", save_game], [Button.new(), "Games", open_games]]:
		var t: Button = it[0]
		var sig: Signal = it[2]
		t.text = it[1]
		t.custom_minimum_size.y = 44
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.focus_mode = Control.FOCUS_NONE
		t.pressed.connect(func(): sig.emit())
		tools.add_child(t)
	box.add_child(tools)
	_live_rows.append(tools)
	_style_button.custom_minimum_size.y = 44
	_style_button.focus_mode = Control.FOCUS_NONE
	_style_button.tooltip_text = "Switch board style (S)"
	_style_button.pressed.connect(func(): style_toggled.emit())
	box.add_child(_style_button)
	var a := HBoxContainer.new()
	a.add_child(_button("Flip board", func(): flip.emit(), "Look from the other side (F)"))
	a.add_child(_button("Top view", func(): top_view.emit(), "Look straight down (T)"))
	box.add_child(a)
	var b := HBoxContainer.new()
	_undo_button = _button("Undo", func(): undo.emit(), "Take back your last move (U)")
	b.add_child(_undo_button)
	var n := _button("New game", func(): open_dialog(true), "Start again (N)")
	n.theme_type_variation = "AccentButton"
	b.add_child(n)
	box.add_child(b)
	_live_rows.append(b)
	var c := HBoxContainer.new()
	for item in [[_sound, "Sound", sound_toggled], [_quality, "Effects", quality_toggled]]:
		var t: CheckButton = item[0]
		t.text = item[1]
		t.button_pressed = true
		t.focus_mode = Control.FOCUS_NONE
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.toggled.connect(func(on): item[2].emit(on))
		c.add_child(t)
	_quality.tooltip_text = "Reflections, soft shading and smooth edges. Turn off if the game feels slow."
	box.add_child(c)


func _build_banner() -> void:
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.offset_top = 24
	_banner.offset_left = -PANEL / 2
	_banner.offset_right = -PANEL / 2
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.visible = false
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for l in [_banner_text, _banner_sub]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	_banner_text.add_theme_font_override("font", _heading)
	_banner_text.add_theme_font_size_override("font_size", 30)
	_banner.add_child(v)
	root.add_child(_banner)


func _build_dialog() -> void:
	_dialog.set_anchors_preset(Control.PRESET_CENTER)
	_dialog.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_dialog.grow_vertical = Control.GROW_DIRECTION_BOTH
	_dialog.custom_minimum_size.x = 420
	_dialog.visible = false
	root.add_child(_dialog)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	_dialog.add_child(v)
	var h := Label.new()
	h.text = "New game"
	h.add_theme_font_override("font", _heading)
	h.add_theme_font_size_override("font_size", 28)
	v.add_child(h)
	var levels := []
	for l in ChessEngine.LEVELS:
		levels.append(l.name)
	var times := []
	for t in TIMES:
		times.append("No clock" if t == 0 else "%d minutes each" % t)
	for row in [["opponent", "Play against", ["Computer", "A friend, same PC"]], ["level", "Level", levels],
			["color", "You play", ["White", "Black", "Random"]], ["time", "Clock", times]]:
		var line := HBoxContainer.new()
		var l := Label.new()
		l.text = row[1]
		l.custom_minimum_size.x = 130
		var o := OptionButton.new()
		o.custom_minimum_size.y = 44
		o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for t in row[2]:
			o.add_item(t)
		line.add_child(l)
		line.add_child(o)
		v.add_child(line)
		_opts[row[0]] = o
	_opts.level.select(2)
	_opts.opponent.item_selected.connect(func(i):
		_opts.level.disabled = i == 1
		_opts.color.disabled = i == 1)
	var b := HBoxContainer.new()
	_cancel = _button("Cancel", close_dialog)
	_start = _button("Start", _begin)
	_start.theme_type_variation = "AccentButton"
	b.add_child(_cancel)
	b.add_child(_start)
	v.add_child(b)


func _begin() -> void:
	close_dialog()
	new_game.emit({opponent = _opts.opponent.selected, level = _opts.level.selected,
		color = _opts.color.selected, minutes = TIMES[_opts.time.selected]})


func open_dialog(can_cancel: bool) -> void:
	_cancel.visible = can_cancel
	_shade.visible = true
	_dialog.visible = true


func close_dialog() -> void:
	_shade.visible = false
	_dialog.visible = false
	_library.visible = false


func is_open() -> bool:
	return _shade.visible


func _build_promotion() -> void:
	_promo.set_anchors_preset(Control.PRESET_CENTER)
	_promo.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_promo.grow_vertical = Control.GROW_DIRECTION_BOTH
	_promo.visible = false
	root.add_child(_promo)
	var v := VBoxContainer.new()
	var l := Label.new()
	l.text = "Promote your pawn to"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	for it in [[5, "Queen"], [4, "Rook"], [3, "Bishop"], [2, "Knight"]]:
		var b := _button(it[1], func():
			_promo.visible = false
			_shade.visible = false
			promoted.emit(it[0]))
		b.custom_minimum_size.x = 96
		_promo_row.add_child(b)
	v.add_child(_promo_row)
	_promo.add_child(v)


func ask_promotion() -> void:
	_shade.visible = true
	_promo.visible = true


func restore_options(o: Dictionary) -> void:
	_opts.opponent.select(o.opponent)
	_opts.level.select(o.level)
	_opts.color.select(o.color)
	_opts.time.select(maxi(0, TIMES.find(int(o.minutes))))
	_opts.level.disabled = o.opponent == 1
	_opts.color.disabled = o.opponent == 1


func set_switches(sound: bool, quality: bool) -> void:
	_sound.set_pressed_no_signal(sound)
	_quality.set_pressed_no_signal(quality)


func set_players(top: String, bottom: String, top_clock: String, bottom_clock: String) -> void:
	_top.name.text = top
	_bottom.name.text = bottom
	_top.clock.text = top_clock
	_bottom.clock.text = bottom_clock


func set_status(text: String, can_undo: bool) -> void:
	_status.text = text
	_undo_button.disabled = not can_undo


func set_moves(sans: Array[String], grades := [], current := -1, clickable := false) -> void:
	var k: Dictionary = LOOK[_style_id]
	var soft: String = k.soft.to_html(false)
	var t := "[table=3]"
	for i in range(0, sans.size(), 2):
		t += "[cell padding=0,2,14,2][color=#%s]%d.[/color][/cell]" % [soft, i / 2 + 1]
		for j in [i, i + 1]:
			var cell := ""
			if j < sans.size():
				cell = sans[j]
				if j < grades.size() and grades[j] != "":
					cell += "[color=#%s]%s[/color]" % [{"??": "ff5a4a", "?": "ff9b3d", "?!": "e8d24a"}[grades[j]], grades[j]]
				if j == current:
					cell = "[bgcolor=#%s60]%s[/bgcolor]" % [k.accent.to_html(false), cell]
				if clickable:
					cell = "[url=%d]%s[/url]" % [j + 1, cell]
			t += "[cell padding=0,2,30,2]%s[/cell]" % cell
	_moves.scroll_following = not clickable
	_moves.text = t + "[/table]" if sans.size() else "[color=#%s]Moves will be listed here.[/color]" % soft
	if clickable and current >= 0:
		_moves.scroll_to_line.call_deferred(maxi(0, current / 2 - 2))


func set_replay(on: bool) -> void:
	for r in _live_rows:
		r.visible = not on
	for r in _replay_rows:
		r.visible = on
	if not on:
		set_eval(false, 0)


func set_replay_buttons(playing: bool, review_text: String, can_review: bool, can_better: bool, can_resume: bool) -> void:
	_play_button.text = "Pause" if playing else "Play"
	_review_button.text = review_text
	_review_button.disabled = not can_review
	_better_button.disabled = not can_better
	_from_here_button.disabled = not can_resume


func set_tools(hint_text: String, can_hint: bool, can_save: bool) -> void:
	_hint_button.text = hint_text
	_hint_button.disabled = not can_hint
	_hint_button.tooltip_text = "Stockfish suggests a move (H)" if hint_text == "Hint" else "See where the game turned"
	_save_button.disabled = not can_save


func _build_eval() -> void:
	_eval.position = Vector2(20, 100)
	_eval.visible = false
	var back := ColorRect.new()
	back.color = Color("1a1a1e")
	back.size = Vector2(16, 400)
	_eval_white.color = Color("f2efe6")
	_eval_text.position = Vector2(-4, 406)
	_eval.add_child(back)
	_eval.add_child(_eval_white)
	_eval.add_child(_eval_text)
	root.add_child(_eval)
	root.move_child(_eval, 1)


## Bar showing who is ahead. score is in hundredths of a pawn, for White.
func set_eval(on: bool, score: int) -> void:
	_eval.visible = on
	if not on:
		return
	var share := 1.0 / (1.0 + exp(-0.00368208 * score))
	_eval_white.size = Vector2(16, 400 * share)
	_eval_white.position = Vector2(0, 400 * (1.0 - share))
	if absi(score) > 9000:
		_eval_text.text = "Mate" if absi(score) == 10000 else "M%d" % ((10000 - absi(score)) / 10)
	else:
		_eval_text.text = "%+.1f" % (score / 100.0)


func _build_library() -> void:
	_library.set_anchors_preset(Control.PRESET_CENTER)
	_library.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_library.grow_vertical = Control.GROW_DIRECTION_BOTH
	_library.visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	var h := Label.new()
	h.text = "Saved games"
	h.add_theme_font_override("font", _heading)
	h.add_theme_font_size_override("font_size", 28)
	v.add_child(h)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(640, 420)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_library_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_library_list)
	v.add_child(scroll)
	v.add_child(_button("Close", close_dialog))
	_library.add_child(v)
	root.add_child(_library)


func show_library(games: Array) -> void:
	for c in _library_list.get_children():
		_library_list.remove_child(c)
		c.queue_free()
	if games.is_empty():
		var none := Label.new()
		none.text = "Finished games are saved here automatically.\nPress Save to keep a game in progress."
		_library_list.add_child(none)
	for g in games:
		var row := HBoxContainer.new()
		var l := Label.new()
		var count: int = (g.moves.split(" ", false).size() + 1) / 2
		l.text = "%s   %s vs %s\n%s, %d moves%s" % [g.date, g.white, g.black, g.result, count, ", reviewed" if g.has("review") else ""]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		row.add_child(l)
		var open := _button("Replay", func(): replay_game.emit(g.id))
		open.size_flags_horizontal = Control.SIZE_SHRINK_END
		row.add_child(open)
		var del := _button("Delete", func(): pass)
		del.size_flags_horizontal = Control.SIZE_SHRINK_END
		del.custom_minimum_size.x = 92
		del.pressed.connect(func():
			if del.text == "Sure?":
				delete_game.emit(g.id)
			else:
				del.text = "Sure?")
		row.add_child(del)
		_library_list.add_child(row)
		_library_list.add_child(HSeparator.new())
	_shade.visible = true
	_library.visible = true


func show_banner(title: String, sub: String) -> void:
	_banner_text.text = title
	_banner_sub.text = sub
	_banner.visible = true


func hide_banner() -> void:
	_banner.visible = false


var _style_id := "wood"


func _box(color: Color, border := Color.TRANSPARENT, pad := 12.0, radius := 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	if border.a > 0.0:
		s.set_border_width_all(1)
		s.border_color = border
	return s


func set_style(id: String) -> void:
	_style_id = id
	var k: Dictionary = LOOK[id]
	_style_button.text = "Style: " + BoardView.STYLES[id].label
	_theme.default_font_size = 16
	_theme.set_color("font_color", "Label", k.ink)
	_theme.set_color("default_color", "RichTextLabel", k.ink)
	for type in ["Button", "OptionButton"]:
		_theme.set_stylebox("normal", type, _box(Color(k.ink, 0.05), k.line))
		_theme.set_stylebox("hover", type, _box(Color(k.ink, 0.13), k.accent))
		_theme.set_stylebox("pressed", type, _box(Color(k.ink, 0.20), k.accent))
		_theme.set_stylebox("disabled", type, _box(Color(k.ink, 0.02), Color(k.line, 0.6)))
	for type in ["Button", "OptionButton", "CheckButton"]:
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			_theme.set_color(c, type, k.ink)
		_theme.set_color("font_disabled_color", type, Color(k.ink, 0.38))
		_theme.set_stylebox("focus", type, _box(Color.TRANSPARENT, k.accent))
	for c in ["normal", "hover", "pressed", "hover_pressed"]:
		_theme.set_stylebox(c, "CheckButton", StyleBoxEmpty.new())
	_theme.set_type_variation("AccentButton", "Button")
	_theme.set_stylebox("normal", "AccentButton", _box(k.accent))
	_theme.set_stylebox("hover", "AccentButton", _box(k.accent.lightened(0.15)))
	_theme.set_stylebox("pressed", "AccentButton", _box(k.accent.darkened(0.12)))
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		_theme.set_color(c, "AccentButton", k.on)
	_theme.set_stylebox("panel", "PopupMenu", _box(k.panel.lightened(0.05), k.line))
	_theme.set_stylebox("hover", "PopupMenu", _box(Color(k.accent, 0.25), Color.TRANSPARENT, 4, 4))
	_theme.set_color("font_color", "PopupMenu", k.ink)
	_theme.set_color("font_hover_color", "PopupMenu", k.ink)
	_theme.set_constant("v_separation", "PopupMenu", 12)
	var line := StyleBoxLine.new()
	line.color = k.line
	_theme.set_stylebox("separator", "HSeparator", line)
	_panel.add_theme_stylebox_override("panel", _box(Color(k.panel, 0.94), Color.TRANSPARENT, 24, 0))
	_banner.add_theme_stylebox_override("panel", _box(Color(k.panel, 0.94), k.accent, 24, 10))
	for p in [_dialog, _promo, _library]:
		p.add_theme_stylebox_override("panel", _box(k.panel, k.line, 28, 12))
	for l in [_status, _banner_sub]:
		l.add_theme_color_override("font_color", k.soft)
