extends RefCounted
## Личные траты Жона. Касса дома и сюжетные закупки в этот счёт не входят.
## Для старых партий отсутствие остатка означает полный бумажник, без старых долгов.

const START := 2400
const GRACE := 3


static func cash(s: Dictionary) -> int:
	return int(s.counters.get("pocket", START))


static func debt(s: Dictionary) -> int:
	return int(s.counters.get("personal_bill", 0))


static func closed(s: Dictionary) -> bool:
	return s.flags.get("credit_closed", false)


static func deadline(s: Dictionary) -> int:
	return int(s.counters.get("day:credit_closed", s.day)) + GRACE


static func sync(s: Dictionary) -> void:
	if s.flags.get("josie_office_debor", false) and not s.counters.has("day:bonus_start"):
		s.counters["day:bonus_start"] = int(s.day)
	# Заказ статьи и её выход могут прийтись на разные дни.
	if not closed(s):
		if not (s.fired.has("ev_story_epilogue") or s.flags.get("article_without_fleur", false) or s.flags.get("arc_epilogue_seen", false) or s.flags.get("sillage_verdict", false) or s.flags.get("maison_sentenced", false)):
			return
		s.flags.credit_closed = true
		s.counters["day:credit_closed"] = int(s.day)
		var note := "«Жон, номер видела. В городе больше ничего на нас не записывай. Из обоих заведений я уже забрала твою книжку. Мама»"
		if debt(s) > 0:
			note += "\n\nНа обороте её рукой сложены счета за кафе и бар. Итого %d мор. Отослать из квартиры до утра дня %d." % [debt(s), deadline(s)]
		s.notices.append({"title": "С утренней почтой", "text": note, "kind": "event"})
	if debt(s) > 0 and int(s.day) >= deadline(s) and not s.flags.get("bill_late", false):
		s.flags.bill_late = true
		s.notices.append({"title": "Второй экземпляр", "text": "За завтраком принесли копию счёта. Внизу против фамилии Флёра стояло «Напомнить лично». В первый раз он видел эту графу заполненной.", "kind": "event"})


static func on_credit(a: Dictionary, s: Dictionary) -> bool:
	return a.get("house", false) and not closed(s)


static func price(a: Dictionary, s: Dictionary) -> int:
	if a.get("settle_bill", false):
		return debt(s)
	return int(a.get("price", 0))


static func label(a: Dictionary, s: Dictionary) -> String:
	var p := price(a, s)
	if p > 0:
		return "  ·  %d мор%s" % [p, " на счёт дома" if on_credit(a, s) else ""]
	if a.has("wage"):
		return "  ·  +%d мор" % int(a.wage)
	return ""


static func refusal(a: Dictionary, s: Dictionary) -> String:
	if a.get("settle_bill", false) and (not closed(s) or debt(s) == 0):
		return "Счёт уже закрыт."
	var need := price(a, s) - cash(s)
	if need > 0 and not on_credit(a, s):
		return "Не хватает %d мор." % need
	return ""


static func record(s: Dictionary, api: Dictionary, amount: int, title: String, credit := false) -> void:
	if credit:
		s.counters.personal_bill = debt(s) - amount
	else:
		if cash(s) + amount < 0:
			push_error("Расход не проверен: " + title)
			return
		s.counters.pocket = cash(s) + amount
	var line := "На счёт дома · %d мор" % debt(s) if credit else "%+d мор · осталось %d" % [amount, cash(s)]
	api.changes.append({"kind": "money", "text": line})
	if not s.has("receipts"):
		s.receipts = []
	s.receipts.push_front({"day": int(s.day), "title": title, "amount": amount, "credit": credit})
	s.receipts.resize(mini(s.receipts.size(), 32))


static func purchase(a: Dictionary, s: Dictionary, api: Dictionary) -> void:
	var amount := int(a.get("wage", 0)) - price(a, s)
	if amount != 0:
		record(s, api, amount, a.title, on_credit(a, s))
	if a.get("settle_bill", false):
		s.counters.personal_bill = 0
		s.flags.bill_paid = true
		if not s.flags.get("bill_late", false):
			s.flags.bill_prompt = true


static func balance(s: Dictionary) -> String:
	var line := "В бумажнике %d мор." % cash(s)
	if not closed(s):
		return line + " На счёт дома записано %d." % debt(s)
	if debt(s) > 0:
		var due := "Срок прошёл." if s.flags.get("bill_late", false) else "До утра дня %d." % deadline(s)
		return line + " К оплате %d. %s" % [debt(s), due]
	return line + " В городе теперь платят наличными."
