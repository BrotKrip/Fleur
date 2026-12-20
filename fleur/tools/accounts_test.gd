extends "res://tools/city_test.gd"
## Изолированные развилки. Сценарий выполняется движком VN, включая условия выбора.
const Money := preload("res://core/ledger.gd")


func _fresh() -> Dictionary:
	var s := Rules.new_state()
	s.queue.clear()
	s.flags.met_charlotte = true
	Rules.add_card(s, "loc_debor", {}, Rules.new_api())
	Game.state = s
	return s


func _act(id: String) -> Dictionary:
	var a: Dictionary = Content.actions[id]
	Game.state.here = a.at
	var result := Game.do_action(a, a.at, {})
	_require(not result.has("error"), id + str(result.get("error", "")))
	return result


func _visit(id: String, plan: Array = []) -> void:
	route[id] = plan.duplicate()
	Game.enter_scene(id, {})
	await _settle()
	_require(route[id].is_empty(), "Не выполнен план " + id)


func _run_test() -> void:
	await _settle()
	var s := _fresh()
	Game.to_table()
	await _settle()
	_require(Money.cash(s) == 2400 and Money.debt(s) == 0, "Остаток в старом сохранении")
	_act("coffee")
	_act("coffee")
	_act("debor_drink")
	_require(Money.cash(s) == 2400 and Money.debt(s) == 840, "Три записи на счёт")
	s.flags.first_arc_done = true
	Rules.check_events(s, Rules.new_api())
	_require(not Money.closed(s), "Кредит закрыт до выпуска")
	_act("sleep")
	_require(Money.closed(s) and Money.deadline(s) == 5, "Утро с газетой")
	var unpaid := s.duplicate(true)
	s.notices.clear()
	_act("pay_city_bill")
	_require(Money.cash(s) == 1560 and s.flags.get("bill_prompt", false), "Оплата")
	_require(Game.do_action(Content.actions.pay_city_bill, "loc_apartment", {}).has("error"), "Повторная оплата")
	_act("buy_paper")
	_act("coffee")
	_require(Money.cash(s) == 1360 and Money.debt(s) == 0, "Наличные")
	var city = screen
	city._refresh_view()
	Dialogs.accounts()
	for frame in 4:
		await get_tree().process_frame
	var sh = overlays.get_child(-1)
	_require(sh.panel.size.y < size.y and sh.panel.size.x < size.x, "Размер счетов")
	close_top_overlay()
	await _settle()
	_require(Game.save_slot(slot), "Сохранить баланс")
	Game.state = _fresh()
	_require(Game.load_slot(slot), "Загрузить баланс")
	await _settle()
	Game.delete_slot(slot)
	s = Game.state
	_require(Money.cash(s) == 1360 and s.receipts.size() == 6 and s.flags.bill_prompt, "История операций")
	var prompt := s.duplicate(true)
	Game.state = unpaid.duplicate(true)
	s = Game.state
	s.day = 5
	Rules.check_events(s, Rules.new_api())
	_require(s.flags.get("bill_late", false), "Просрочка")
	_act("coffee")
	_require(s.flags.get("arue_reminder", false), "Аруэ не вспомнил счёт")
	_act("pay_city_bill")
	_act("coffee")
	_require(s.flags.get("arue_receipt", false) and not s.flags.get("bill_prompt", false), "Поздняя оплата")
	s.counters.pocket = 0
	var time := Rules.abs_time(s)
	_require(Game.do_action(Content.actions.buy_paper, "loc_vasari", {}).has("error"), "Покупка без денег")
	_require(Money.cash(s) == 0 and Rules.abs_time(s) == time, "Отказ потратил ход")
	_act("copy_manifest")
	_require(Money.cash(s) == 400, "Заработок")
	_require(Game.do_action(Content.actions.copy_manifest, "loc_docks", {}).has("error"), "Двойная смена")
	_require(Game.do_action(Content.actions.quay_double, "loc_docks", {}).has("error"), "Артель без рекомендации")
	s = _fresh()
	s.flags.article_without_fleur = true
	Rules.check_events(s, Rules.new_api())
	_require(Money.closed(s), "Статья без Жона")
	_act("flirt")
	_require(s.flags.get("salon_paper", false), "Светская хроника")
	for reply in ["response_private", "response_independent", "response_official", "article_before_father"]:
		s = _fresh()
		s.flags[reply] = true
		_act("flirt")
		_require(not s.flags.has("salon_paper"), "Газета ещё не вышла")
		s.fired.ev_story_epilogue = 1
		Rules.check_events(s, Rules.new_api())
		_act("flirt")
		_require(s.flags.get("salon_paper", false), "Реакция на статью " + reply)
	for i in 3:
		s = _fresh()
		s.flags.maison_sentenced = true
		if i == 2:
			s.counters.pocket = 0
		await _visit("maison_paie", [0, 1, i] if i < 2 else [0, 1])
		_require(Money.cash(s) == [1800, 2400, 0][i], "Касса и бумажник")
		_require(s.flags.get("widow_paid", false) == (i == 0), "Внуки сторожа")
		await _visit("maison_procuration", [0])
		if i == 1:
			_act("pay_watchman")
			_require(Money.cash(s) == 1800 and not s.flags.has("widow_pending"), "Перевод")
			_require(Game.do_action(Content.actions.pay_watchman, "loc_apartment", {}).has("error"), "Двойной перевод")
	for i in 3:
		s = _fresh()
		s.flags.faubourg_return = true
		await _visit("faubourg_entrepot", [i])
		_require(s.flags.get(["faubourg_pin_pledged","faubourg_instalment","faubourg_cash"][i], false), "Бланш")
		_require(Money.cash(s) == (1200 if i == 2 else 2400), "Цена скатерти")
		if i == 2:
			_act("quay_double")
			_require(Money.cash(s) == 2050, "Поручение")
			await _visit("faubourg_poste")
	for path in ["post", "boat", "hand", "let_go", "late", "address"]:
		s = _fresh()
		if path == "post":
			Game.state = prompt.duplicate(true)
			s = Game.state
		if path == "address":
			s.flags.warehouse_returns_desk = true
			await _visit("charlotte_article")
			_require(s.flags.get("gaston_received_address", false), "Адрес передан")
		if path in ["hand", "let_go"]:
			s.counters.pocket = 0
		s.flags.maison_bonus_pending = true
		s.flags.maison_sentenced = true
		s.flags.maison_payroll = true
		await _visit("josie_office", [0])
		_require(s.flags.get("josie_office_debor", false), "Поручение Жози")
		if path == "late":
			s.day += 2
			Rules.check_events(s, Rules.new_api())
		var before := Money.cash(s)
		var t := Rules.abs_time(s)
		route.debor_payroll = [] if path == "late" else [1 if path == "let_go" else 0]
		var current = screen
		current._calendar()
		await _fit(current)
		current._travel("loc_debor")
		await _settle()
		current = screen
		current._begin(Content.actions.debor_payroll, "loc_debor", {})
		await _settle()
		var flag: String = "bonus_by_" + path
		if path in ["late", "let_go"]:
			flag = "bonus_" + path
		if path == "address":
			flag = "bonus_by_post"
		_require(s.flags.get(flag, false) and s.flags.get("bonus_delivered", false), path)
		_require(Money.cash(s) == before - (600 if path == "boat" else 0), "Цена лодки " + path)
		_require(Rules.abs_time(s) - t == (2 if path == "hand" else (1 if path in ["late", "let_go"] else 0)), "Дорога " + path)
		print("hotel ", path)
	# Ни одна команда не должна появиться в окне реплик.
	for id in ["maison_paie", "maison_procuration", "debor_payroll", "faubourg_entrepot", "faubourg_poste", "josie_office", "charlotte_article"]:
		var raw := FileAccess.get_file_as_string("res://data/scenes/" + id + ".scene")
		for line in raw.split("\n"):
			_require(not line.contains(": @"), "Директива в реплике " + id)
	print("ACCOUNTS PASS")
	await quit_game()
