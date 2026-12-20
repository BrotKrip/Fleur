extends "res://main.gd"
## godot --headless --path fleur res://tools/city_test.tscn
var viewed := []
var route := {}
var slot := "city_test_" + str(Time.get_ticks_usec())


func _ready() -> void:
	super()
	Game.settings.autosave = false
	Game.settings.text_speed = 0
	Engine.time_scale = 16
	_run_test.call_deferred()


func _require(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		get_tree().quit(1)


func _settle() -> void:
	for step in 1300:
		await get_tree().process_frame
		if _busy:
			continue
		if has_overlay():
			close_top_overlay()
			continue
		var view = screen
		if Game.mode == "vn":
			var id: String = view.scene.id
			if not viewed.has(id):
				viewed.append(id)
				print("scene ", id)
			if view.waiting == "click":
				view._advance()
			elif view.waiting == "choice":
				var options := []
				for b in view.choices.get_children():
					if b is Button and not b.disabled and not b.is_queued_for_deletion():
						options.append(b)
				var idx: int = route[id].pop_front() if route.has(id) and not route[id].is_empty() else 0
				_require(idx < options.size(), "Нет выбора в " + id)
				options[idx].pressed.emit()
			continue
		return
	_require(false, "Очередь не завершилась")


func _fit(city) -> void:
	for i in 3:
		await get_tree().process_frame
	_require(city.bar.get_combined_minimum_size().x <= city.size.x - 72, "Панель шире окна")
	_require(city.page.size.x <= city.scroll.size.x, "Записи шире листа")
	_require(city.page.size.x > 400, "Нет места для текста")
	print("layout ", city.bar.get_combined_minimum_size(), "  page ", city.page.size, "  scroll ", city.scroll.size)


func _run_test() -> void:
	await _settle()
	Game.new_game()
	await _settle()
	var city = screen
	_require(Game.mode == "table" and city.has_method("_book"), "Нет города")
	print("day ",Game.state.day, " phase ",Game.state.phase, " size ",city.size)
	await _fit(city)
	city._book()
	await _fit(city)
	city._calendar()
	await _fit(city)
	city._travel("loc_vasari")
	city._wait()
	await _settle()
	city._travel("loc_apartment")
	await _settle()
	_require(viewed.has("first_evening"), "Марта не пришла")
	city = screen
	city._begin(Content.actions.sleep, "loc_apartment", {})
	await _settle()
	city = screen
	_require(Game.state.day == 2, "Ошибка календаря")
	city._travel("loc_lutes")
	city._wait()
	await _settle()
	_require(Game.state.flags.get("met_charlotte", false), "Кафе")
	city = screen
	city._book()
	city._open(city._entry.bind("aff_nectar"))
	city._travel("loc_lutes")
	city._begin(Content.actions.talk, "loc_lutes", {"who":"char_charlotte"})
	await _fit(city)
	city._select("topic", "sl_eye")
	city._open(city._candidates.bind(Content.actions.talk, "loc_lutes", Content.actions.talk.slots[2]))
	city._select("approach", "")
	_require(city.selection.topic == "sl_eye" and city.trail.size() == 1, "Потеря темы")
	await _fit(city)
	var t := Rules.abs_time(Game.state)
	_require(Game.save_slot(slot), "Сохранение")
	var lines: int = Game.state.log.size()
	city._commit(Content.actions.talk, "loc_lutes")
	await _settle()
	_require(Game.state.log.size() > lines, "Разговор не состоялся")
	_require(Game.load_slot(slot), "Загрузка после разговора")
	await _settle()
	Game.switch_view()
	await _settle()
	_require(screen.has_method("_choose_action"), "Нет стола")
	Game.switch_view()
	await _settle()
	_require(Rules.abs_time(Game.state) == t, "Смена режима потратила время")
	_require(Game.load_slot(slot), "Загрузка")
	await _settle()
	Game.delete_slot(slot)
	_require(Game.state.here == "loc_lutes" and Rules.abs_time(Game.state) == t, "Изменилось сохранение")
	city = screen
	city._begin(Content.actions.walk_charlotte_home, "loc_lutes", {})
	await _settle()
	_require(Game.state.day == 3 and Game.state.flags.get("opening_done", false), "Утро третьего дня")
	for aid in ["visit_chevreuse", "meet_aurelie", "greet_josie"]:
		city = screen
		var act: Dictionary = Content.actions[aid]
		city._travel(act.at)
		_require(act in Rules.actions_for(Game.state, act.at), "Недоступно " + aid)
		city._begin(act, act.at, {})
		await _settle()
	_require(Game.state.day == 4 and Game.state.flags.get("josie_arrived", false), "Жози")
	print("day ",Game.state.day, " phase ",Game.state.phase)
	var base := Game.state.duplicate(true)
	for i in 2:
		Game.state = base.duplicate(true)
		route = {"maison_paie":[i, i], "josie_office":[i]}
		Game.enter_scene("maison_paie", {})
		await _settle()
		_require(Game.state.flags.get(["maison_bonus_promised", "maison_bonus_pending"][i], false), "Решение о надбавке")
		Game.enter_scene("josie_office", {})
		await _settle()
		_require(Game.state.flags.get(["josie_office_backed", "josie_office_short_handed"][i], false), "Ответ мастеру")
	Game.state = base.duplicate(true)
	Game.state.flags.maison_payroll_missed = true
	Game.enter_scene("josie_office", {})
	await _settle()
	_require(Game.state.flags.get("josie_office_debor", false), "Пропущенная пятница")
	route = {"prologue": [1], "charlotte_first_family": [1]}
	Game.new_game()
	await _settle()
	_require(not Game.state.flags.get("marta_admitted", false), "Вторая версия утра")
	city = screen
	city._wait()
	await _settle()
	_require(Game.state.fired.has("ev_first_evening"), "Вечер дома")
	city = screen
	city._begin(Content.actions.sleep, "loc_apartment", {})
	await _settle()
	city = screen
	city._wait()
	await _settle()
	city._travel("loc_lutes")
	await _settle()
	_require(Game.state.flags.get("ch_followed_reporter", false), "Вторая версия знакомства")
	city = screen
	var api := Rules.new_api()
	for id in ["it_estate_sample", "it_city_sample", "task_compare"]:
		Rules.add_card(Game.state, id, {}, api)
	city._travel("loc_apartment")
	city._begin(Content.actions.compare_bottles, "loc_apartment", {})
	_require(city.selection == {"estate": "it_estate_sample", "city": "it_city_sample"}, "Подстановка образцов")
	print("CITY PASS")
	get_tree().quit()
