extends "res://scenes/exploration.gd"
## Город и записная книжка читают ту же партию, что письменный стол.
## До подтверждения разговора выбор хранится только на экране.

const BLUE := Color("18363e")
const TEAL := Color("245853")
const CREAM := Color("f6edd6")
const GOLD := Color("ebcd8e")
const GROUPS := {
	"Дела и письма": ["affair", "storyline", "deadline", "invitation", "event"],
	"Улики и слухи": ["clue", "info", "rumor", "world"],
	"Знакомые": ["person"],
	"Вещи и привычки": ["item", "state", "approach"],
}
var chart: CityMap
var page: VBoxContainer
var scroll: ScrollContainer
var bar: HBoxContainer
var date: Label
var purse: Button
var wait_button: Button
var trail: Array[Callable] = []
var opened: Callable
var selection := {}


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	chart = CityMap.new()
	add_child(chart)
	chart.clickable_labels = true
	chart.rotation = 0
	chart.pivot_offset = Vector2.ZERO
	chart.pin_clicked.connect(_travel)
	bar = HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	add_child(bar)
	date = _label(bar, "", 31, GOLD, "display_bold")
	date.size_flags_horizontal = SIZE_EXPAND_FILL
	purse = _button(bar, "Счета", Dialogs.accounts, true)
	wait_button = _button(bar, "", _wait, true)
	_button(bar, "Календарь", _calendar, true)
	_button(bar, "Записная книжка", _book, true)
	_button(bar, "Журнал", Dialogs.journal, true)
	_button(bar, "Письменный стол", Game.switch_view, true)
	_button(bar, "Меню", Dialogs.pause, true)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)
	page = VBoxContainer.new()
	page.size_flags_horizontal = SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 9)
	scroll.add_child(page)
	resized.connect(_layout)
	_layout()
	_refresh_view()


func _layout() -> void:
	bar.position = Vector2(36, 18)
	bar.size = Vector2(size.x - 72, 54)
	var split := clampf(size.x * 0.55, 780, size.x - 650)
	var area := Vector2(split - 70, size.y - 156)
	chart.scale = Vector2.ONE * minf(area.x / chart.size.x, area.y / chart.size.y)
	chart.position = Vector2(32, 99) + (area - chart.size * chart.scale) / 2
	scroll.position = Vector2(split + 28, 118)
	scroll.size = Vector2(size.x - split - 93, size.y - 176)
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, BLUE)
	var grain := Art.surface("paper")
	if grain:
		Look.texture_polygon(self, Look.rrect(r, 1), grain, 1.0, Color(0.7, 0.85, 0.8, 0.07))
	draw_line(Vector2(30, 85), Vector2(size.x - 30, 85), Color(GOLD, 0.54), 1.5)
	var paper := Rect2(scroll.position - Vector2(28, 22), scroll.size + Vector2(62, 48))
	draw_rect(paper, Look.PAPER)
	if grain:
		Look.texture_polygon(self, Look.rrect(paper, 1), grain, 1.0, Color(1, 1, 1, 0.5))
	draw_rect(paper.grow(-9), Color(Look.BRASS, 0.52), false, 1.0)
	Look.engraved_corners(self, paper.grow(-9), Look.BRASS_DARK)
	Look.text_c(self, Look.font("serif_italic"), paper.position.x / 2, size.y - 24,
		"Выберите место на плане   ·   Переезд не отнимает времени", 18, CREAM)


func _label(parent: Control, value: String, fs := 19, ink := Look.INK, font := "serif") -> Label:
	var l := Label.new()
	l.text = value
	l.add_theme_font_override("font", Look.font(font))
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", ink)
	if parent == page:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


func _button(parent: Control, caption: String, cb: Callable, dark := false) -> Button:
	var b := Button.new()
	b.text = caption
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER if dark else HORIZONTAL_ALIGNMENT_LEFT
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.custom_minimum_size.y = 43
	b.add_theme_font_override("font", Look.font("serif"))
	b.add_theme_font_size_override("font_size", 18 if dark else 19)
	if parent == page:
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for state in ["normal", "hover", "pressed", "disabled"]:
		var box := StyleBoxFlat.new()
		box.set_content_margin_all(7)
		box.content_margin_left = 14
		box.content_margin_right = 14
		box.bg_color = TEAL if dark else Color("e8dcc1")
		if state in ["hover", "pressed"]:
			box.bg_color = Color("386f69") if dark else Color("dac49b")
		box.border_width_left = 2
		box.border_color = Look.GOLD if dark else Look.BRASS
		b.add_theme_stylebox_override(state, box)
		b.add_theme_color_override("font_" + state + "_color", CREAM if dark else Look.INK)
	b.add_theme_color_override("font_color", CREAM if dark else Look.INK)
	b.add_theme_color_override("font_focus_color", GOLD if dark else TEAL)
	b.add_theme_color_override("font_disabled_color", Look.INK_SOFT)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _line(t: String, cb: Callable) -> Button:
	return _button(page, t, cb)


func _reset() -> void:
	trail.clear()
	opened = Callable()
	selection.clear()


func _open(view: Callable) -> void:
	if opened.is_valid():
		trail.append(opened)
	opened = view
	_render()


func _render() -> void:
	for n in page.get_children():
		page.remove_child(n)
		n.queue_free()
	scroll.scroll_vertical = 0
	if not trail.is_empty():
		_line("‹   Назад", _back)
	opened.call()


func _back() -> void:
	if trail.is_empty():
		Dialogs.pause()
	else:
		opened = trail.pop_back()
		_render()


func on_escape() -> void:
	_back()


func _head(t: String) -> void:
	_label(page, t, 34, BLUE, "display_bold")


func _sub(t: String) -> void:
	_label(page, t, 17, Look.BRASS_DARK, "serif_bold")


func _name(id: String) -> String:
	return Rules.title_of(id, Game.state)


func _when(t: int) -> String:
	return "День %d  ·  %s" % [1 + floori(t / 4.0), Rules.PHASES[t % 4].to_lower()]


func _refresh_view() -> void:
	var s := Game.state
	date.text = _when(Rules.abs_time(s))
	purse.text = "%d мор" % Rules.Ledger.cash(s) if Rules.Ledger.closed(s) else "Счета"
	purse.tooltip_text = Rules.Ledger.balance(s)
	wait_button.text = ["До дня", "До вечера", "До ночи", "До утра"][int(s.phase)]
	wait_button.tooltip_text = "Пропустить одну часть дня без сна"
	chart.move_hat(s.here)
	Sound.environment("locations", s.here, Rules.phase_key(s))
	_reset()
	_open(_place)


func _wait() -> void:
	if _reading or Game.main._busy:
		return
	Sound.play("ui_dial")
	_after(Game.wait_phase())


func _travel(loc: String) -> void:
	var s := Game.state
	if _reading or Game.main._busy or not s.cards.has(loc) or not Rules.is_location(loc):
		return
	var moved: bool = s.here != loc
	s.here = loc
	s.cards[loc].fresh = false
	Sound.play("ui_map")
	# Только встречи по месту. Не перебрасываем случайные события при каждом клике.
	var api := Rules.new_api()
	if moved:
		for id in ["ev_first_evening", "ev_second_day_coffee"]:
			if not s.fired.has(id):
				Rules.fire_event(s, id, api, true)
	_refresh_view()
	if not s.queue.is_empty() or not s.notices.is_empty():
		flow()


func _place() -> void:
	var s := Game.state
	var here: String = s.here
	var d := Content.def(here)
	_sub(d.get("subtitle", "Кур-де-Фонтейн"))
	_head(_name(here))
	var art := Art.background(d.get("bg", ""))
	if art:
		var photo := TextureRect.new()
		photo.texture = art
		photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		photo.custom_minimum_size.y = 180
		page.add_child(photo)
	_label(page, Rules.txt(d.get("text"), s), 18, Look.INK_SOFT, "serif_italic")
	var actions := Rules.actions_for(s, here)
	var people := Rules.people_at(s, here)
	for intent in [true, false]:
		if not intent and not people.is_empty():
			_sub("Поговорить")
			for pid in people:
				_line(_name(pid), _begin.bind(Content.actions.talk, here, {"who": pid}))
			_sub("Чем заняться")
		for a in actions:
			if a.get("talk", false) or (a.get("intent") == "main") != intent:
				continue
			_action_line(a, here)


func _action_line(a: Dictionary, where: String) -> void:
	var s := Game.state
	var check := Rules.can_do(a, s, Rules.action_ctx(a, where, {}))
	var enabled: bool = check.ok or check.get("needs_slot", false)
	var title: String = a.title + Rules.Ledger.label(a, s)
	if a.get("intent") == "main" and Game.settings.hints:
		title = "◆  " + title
	if not enabled:
		title += "   ·   " + str(check.reason)
	elif Rules.cost_of(a, s) > 0:
		title += "   ·   до утра" if a.get("sleep", false) else "   ·   " + _when(Rules.abs_time(s) + Rules.cost_of(a, s))
	var b := _line(title, _begin.bind(a, where, {}))
	b.disabled = not enabled
	b.tooltip_text = str(a.get("desc", ""))


func _calendar() -> void:
	_root_page(_agenda)


func _book() -> void:
	_root_page(_index)


func _root_page(cb: Callable) -> void:
	Sound.play("ui_page")
	_reset()
	opened = _place
	_open(cb)


func _agenda() -> void:
	_head("Календарь")
	_label(page, "Планы на ближайшие сутки. Нажатие на запись открывает место сейчас.", 17, Look.INK_SOFT, "serif_italic")
	var s := Game.state
	var now := Rules.abs_time(s)
	for offset in 4:
		var t := now + offset
		_sub(_when(t) + ("   ·   сейчас" if offset == 0 else ""))
		var projection := s.duplicate(false)
		projection.day = 1 + floori(t / 4.0)
		projection.phase = t % 4
		var found := false
		for loc in chart.locations():
			projection.here = loc
			for a in Rules.actions_for(projection, loc):
				if not a.has("phases") or a.get("intent") != "main" or not a.phases.has(Rules.phase_key(projection)):
					continue
				var check := Rules.can_do(a, projection, Rules.action_ctx(a, loc, {}))
				if not check.ok and not check.get("needs_slot", false):
					continue
				found = true
				_line(_name(loc) + "   ·   " + a.title, _travel.bind(loc))
		if not found:
			_label(page, "Встреч по времени нет.", 17, Look.INK_SOFT, "serif_italic")
	_sub("Сроки и приглашения")
	var errand := false
	if s.flags.get("widow_pending", false):
		_line("Послать вдове 600 мор   ·   Домой", _travel.bind("loc_apartment"))
		errand = true
	if s.flags.get("josie_office_debor", false) and not s.flags.get("bonus_delivered", false):
		var by := "Найм окончен" if s.flags.get("bonus_late", false) else "До конца вечера дня %d" % (1 + int(s.counters.get("day:bonus_start", s.day)))
		_line("Счёт Жози   ·   " + by + "   ·   «Дебор»", _travel.bind("loc_debor"))
		errand = true
	if Rules.Ledger.closed(s) and Rules.Ledger.debt(s) > 0:
		errand = true
		_line(Rules.Ledger.balance(s) + "   ·   Домой", _travel.bind("loc_apartment"))
	var due: Array = []
	for id in s.cards:
		var left = s.cards[id].get("lifetime")
		if left != null or Content.def(id).get("type") in ["deadline", "invitation"]:
			due.append(id)
	due.sort_custom(func(a, b): return _due(a) < _due(b))
	for id in due:
		_line(_name(id) + _suffix(id), _open.bind(_entry.bind(id)))
	if due.is_empty() and not errand:
		_label(page, "Пока нет записей.")


func _due(id: String) -> int:
	var left = Game.state.cards[id].get("lifetime")
	return 999999 if left == null else Rules.abs_time(Game.state) + int(left)


func _suffix(id: String) -> String:
	return "" if _due(id) == 999999 else "   ·   " + _when(_due(id))


func _index() -> void:
	_head("Записная книжка")
	for group in GROUPS:
		var ids := _group(Game.state.cards.keys(), group)
		if not ids.is_empty():
			_sub(group)
			for id in ids:
				_line(_name(id) + _suffix(id), _open.bind(_entry.bind(id)))


func _group(ids: Array, group: String) -> Array:
	return ids.filter(func(id): return Content.def(id).get("type") in GROUPS[group])


func _entry(id: String) -> void:
	var s := Game.state
	var d := Content.def(id)
	_head(_name(id))
	if s.cards.has(id) and _suffix(id) != "":
		_sub("Срок" + _suffix(id))
	if d.has("stages"):
		var stage: Dictionary = d.stages[clampi(Rules.case_stage(s, id), 0, d.stages.size() - 1)]
		_sub(stage.get("mark", ""))
		_label(page, Rules.txt(d.get("text"), s))
		if stage.has("text"):
			_label(page, Rules.txt(stage.text, s), 18, TEAL)
	else:
		_label(page, Rules.txt(d.get("text"), s))
	if d.get("type") == "person":
		_label(page, " · ".join(s.rel.get(id, [])), 17, TEAL)
		var loc = Rules.where_is(s, id)
		if loc == s.here:
			_line("Заговорить", _begin.bind(Content.actions.talk, loc, {"who": id}))
		elif loc != null and s.cards.has(loc):
			_line("Отправиться в «" + _name(loc) + "»", _travel.bind(loc))
	for a in Rules.actions_for(s, id):
		_action_line(a, id)
	if d.get("type") == "affair":
		_line("Перейти к письменному столу", Game.switch_view)
		for evidence in Rules.case_filed(s, id):
			_line(_name(evidence), _open.bind(_entry.bind(evidence)))


func _begin(a: Dictionary, where: String, preset: Dictionary) -> void:
	if _reading or Game.main._busy:
		return
	if not a.has("slots"):
		_after(Game.do_action(a, where, {}))
		return
	selection = preset.duplicate()
	for slot in a.slots:
		if slot.get("ids", []).size() == 1 and slot.get("required", false):
			var candidates := Rules.slot_candidates(slot, Game.state, Rules.action_ctx(a, where, selection))
			if candidates.size() == 1:
				selection[slot.id] = candidates[0]
	_open(_form.bind(a, where))


func _form(a: Dictionary, where: String) -> void:
	var s := Game.state
	var ctx := Rules.action_ctx(a, where, selection)
	_head(_name(selection.who) if a.get("talk", false) else a.title)
	if a.get("talk", false):
		if selection.has("topic"):
			_label(page, "Можно сменить тему или выбрать, как начать разговор.", 17, Look.INK_SOFT, "serif_italic")
	elif a.has("desc"):
		_label(page, a.desc, 18)
	for slot in a.slots:
		var id: String = selection.get(slot.id, "")
		if slot.id == "who" and a.get("talk", false):
			continue
		if slot.get("ids", []).size() == 1 and id != "":
			_sub(slot.label + "   ·   " + _name(id))
			continue
		if id == "" and slot.get("required", false):
			_candidates(a, where, slot)
			return
		_line(slot.label + "   ·   " + (_name(id) if id != "" else "Как обычно"), _open.bind(_candidates.bind(a, where, slot)))
		if id != "":
			_label(page, Rules.txt(Content.def(id).get("text"), s), 17, Look.INK_SOFT)
	var check := Rules.can_do(a, s, ctx)
	if not check.ok:
		_label(page, check.reason, 18, Look.BAD)
		return
	var confirm: String = a.title
	if a.get("talk", false):
		var result := Rules.resolve_talk(s, ctx)
		var entry: Dictionary = result.entry
		var cost := int(entry.get("cost", 0 if result.general or entry.has("scene") else 1))
		if cost > 0:
			confirm += "   ·   " + _when(Rules.abs_time(s) + cost)
		if selection.has("approach"):
			_label(page, "После разговора этот приём будет временно недоступен.", 17, Look.INK_SOFT)
	_button(page, confirm, _commit.bind(a, where), true)


func _candidates(a: Dictionary, where: String, slot: Dictionary) -> void:
	_sub(slot.label)
	var ids := Rules.slot_candidates(slot, Game.state, Rules.action_ctx(a, where, selection))
	if not slot.get("required", false):
		_line("Как обычно", _select.bind(slot.id, ""))
	if ids.is_empty():
		_label(page, "Подходящих записей пока нет.", 18, Look.INK_SOFT)
	for group in GROUPS:
		var matches := _group(ids, group)
		if matches.is_empty():
			continue
		if ids.size() > 8:
			_sub(group)
		for id in matches:
			var b := _line(_name(id), _select.bind(slot.id, id))
			b.tooltip_text = Rules.txt(Content.def(id).get("text"), Game.state)


func _select(key: String, id: String) -> void:
	if id.is_empty():
		selection.erase(key)
	else:
		selection[key] = id
	if opened.get_method() == &"_candidates":
		_back()
	else:
		_render()


func _commit(a: Dictionary, where: String) -> void:
	if _reading or Game.main._busy:
		return
	var ctx := Rules.action_ctx(a, where, selection)
	for slot in a.slots:
		if selection.has(slot.id) and not Rules.slot_accepts(slot, selection[slot.id], Game.state, ctx):
			_toast("Проверьте выбор ещё раз.")
			return
	_after(Game.do_action(a, where, selection.duplicate()))
