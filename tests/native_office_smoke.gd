extends SceneTree

var data := {"name":"Diyar", "owned":[], "money":20000, "sales":0, "office":{"listings":[],"ledger":[],"decor":{}}}
func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var os := preload("res://native_office.gd").new()
	root.add_child(os)
	os.open(data,{
		"get_state":func(): return data,
		"trade":func(action,id):
			assert(action == "buy")
			data.owned.append(id)
			data.money -= 7200
			return true,
		"store_office":func(office):
			data.office = office
			return true,
		"purchase_decor":func(key,value,cost):
			data.office.decor[key] = value
			data.money -= cost
			return true
	})
	for id in os.APPS: os._focus(id)
	assert(os._windows.size() == 7)
	os._trade("city",false)
	assert(os._owned().has("city") and data.money == 12800)
	os._save_listings([{"id":"1","carId":"city","title":"Örnek","price":8000,"active":true}], "Kaydedildi")
	assert(data.office.listings.size() == 1)
	os._listing_remove(data.office.listings[0])
	assert(data.office.listings[0].active == false)
	os._listing_remove(data.office.listings[0])
	assert(data.office.listings.is_empty())
	os._buy_decor(os.OPTIONS[0])
	assert(data.office.decor.wall == "graphite" and data.money == 11600)
	os._maximize("dashboard")
	os._minimize("dashboard")
	assert(not os._windows["dashboard"].panel.visible)
	os._remove_app("dashboard")
	assert(not os._windows.has("dashboard"))
	await process_frame
	os.close()
	print("NATIVE_OFFICE_SMOKE_OK")
	quit()
