extends Control
## Общая очередь города и стола. Предметы и события принадлежат одной партии.
var _reading := false


func _refresh_view() -> void:
	pass


func _flow_idle() -> void:
	pass


func _toast(text: String) -> void:
	_read("Сейчас не получится", text, [], "result", flow)


func _pulse() -> void:
	pass


func on_shown() -> void:
	if not Game.pending_return.is_empty():
		var pr := Game.pending_return
		Game.pending_return = {}
		_read(pr.get("title", ""), pr.get("text", ""), pr.get("changes", []), "result", flow)
	else:
		flow()


func _after(res: Dictionary) -> void:
	if res.has("error"):
		_toast(res["error"])
		return
	_refresh_view()
	if res.get("silent", false):
		flow()
		return
	var portrait: Texture2D
	if res.has("speaker"):
		portrait = Art.portrait(res["speaker"], res.get("mood", ""))
	_read(res.get("title", ""), res.get("text", ""), res.get("changes", []), "result", flow, portrait)


## После письма Люмин город и личные встречи остаются доступны.
func _show_build_end() -> void:
	var sh := Sheet.new(600, 0.7)
	sh.add_kicker("Послевкусие")
	sh.add_title("Продолжение следует")
	sh.add_text("Письмо Люмин отправлено в Меропид. Пока она в крепости, Флёр может вернуться к знакомым и провести в городе свободный вечер.")
	sh.add_row([
		Sheet.make_button("Остаться в городе", sh.close),
		Sheet.make_button("В главное меню", func():
			sh.close()
			Game.show_menu()),
	])
	Game.main.open_overlay(sh)


## Разбор последствий: уведомления о событиях, затем сцены/активности.
func flow() -> void:
	var item := Game.next_flow_item()
	if item.is_empty():
		_flow_idle()
		if Game.build_ended() and not Game.state["flags"].get("meropide_page_seen", false):
			Game.state["flags"]["meropide_page_seen"] = true
			_show_build_end()
		Game.autosave()
		return
	if item["type"] == "notice":
		_refresh_view()
		var n: Dictionary = item["data"]
		_read(n.get("title", ""), n.get("text", ""), [], n.get("kind", "event"), flow)
	else:
		Game.start_queue_item(item)


# ---------------------------------------------------------------- чтение (события, итоги)

func _read(title: String, text: String, changes: Array, kind: String, then: Callable, portrait: Texture2D = null) -> void:
	if text == "" and _changes_lines(changes).is_empty():
		then.call()
		return
	if changes.any(func(change): return change.get("kind") == "stage"):
		Sound.play("clue")
	else:
		Sound.play("ui_paper")
	_reading = true
	var sh := Sheet.new(600 if kind != "result" else 560, 0.28)
	if kind == "intro":
		sh.add_kicker("Кур-де-Фонтейн")
	sh.add_title(title, portrait)
	if text != "":
		var l := sh.add_text(text)
		l.add_theme_font_size_override("font_size", 19)
	for c in changes:
		if c.get("kind") in ["stage", "expire"]:
			_pulse()
	var lines := _changes_lines(changes)
	if lines.size() > 0:
		sh.add_rule()
		for ln in lines:
			var cl := Label.new()
			cl.theme_type_variation = "Hand"
			cl.text = ln[0]
			cl.add_theme_color_override("font_color", ln[1])
			cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cl.custom_minimum_size.x = 480
			sh.body.add_child(cl)
	sh.add_row([Sheet.make_button("Отложить", sh.close)])
	sh.closed.connect(func():
		_reading = false
		then.call())
	Game.main.open_overlay(sh)


func _changes_lines(changes: Array) -> Array:
	var out := []
	var seen := {}
	var s := Game.state
	for c in changes:
		var key := str(c)
		if seen.has(key):
			continue
		seen[key] = true
		match c["kind"]:
			"money":
				out.append([c.text, Color("265751")])
			"gain":
				if Rules.is_location(c["id"]):
					out.append(["На карте появилось: " + Rules.title_of(c["id"], s), Color("2f4f2a")])
				else:
					out.append(["+ " + Rules.title_of(c["id"], s), Color("2f4f2a")])
			"lose":
				out.append(["− " + Rules.title_of(c["id"], s), Color("6a2a20")])
			"expire":
				out.append([Rules.title_of(c["id"], s) + " — больше не здесь", Color("5a5048")])
			"rel":
				out.append([Rules.title_of(c["who"], s) + (": теперь " if c["add"] else ": уже не ") + str(c["tag"]).to_lower(), Color("2d3a5a")])
			"spent":
				out.append([Rules.title_of(c["id"], s) + " — понадобится время, чтобы снова на это рассчитывать", Color("6a5a40")])
			"filed":
				out.append(["Подшито в дело: " + Rules.title_of(c["id"], s), Color("5a3c14")])
			"stage":
				out.append(["Дело выросло: «" + Rules.title_of(c["id"], s) + "»", Color("8a2020")])
	return out
