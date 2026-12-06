class_name Food
## Food and drink sold in town. The deli's prices match the menu board painted
## in the deli interior; Rita's boteco and Seu Tanaka's smoked fish are in the
## Harbor (scripts/world/neighbour.gd). How filling each item is and how long
## it takes to finish are first guesses for review.

const MENU := {
	"toast": {"name": "TOAST", "price": 2, "fill": 35.0, "bites": 3, "bite_time": 0.8, "sound": "bite"},
	"coffee": {"name": "COFFEE", "price": 1, "fill": 12.0, "bites": 2, "bite_time": 1.0, "sound": "sip", "drink": true},
	"beer": {"name": "BEER", "price": 3, "fill": 6.0, "bites": 3, "bite_time": 1.1, "sound": "sip", "drink": true},
	"pastel": {"name": "PASTEL", "price": 3, "fill": 30.0, "bites": 3, "bite_time": 0.8, "sound": "bite"},
	"fish": {"name": "SMOKED FISH", "price": 5, "fill": 45.0, "bites": 4, "bite_time": 0.9, "sound": "bite"},
	# Not food: things carried in the same hand (FoodHands). "item": no eating.
	"gas_can": {"name": "GAS CAN (1 GAL)", "price": 6, "fill": 0.0, "bites": 1, "bite_time": 1.0, "sound": "fuel", "item": true},
	"gas_can_empty": {"name": "EMPTY GAS CAN", "price": 4, "fill": 0.0, "bites": 1, "bite_time": 1.0, "sound": "drop", "item": true},
}
## How much of a tank one gallon can holds (a full tank is about 12 gallons).
const GALLON := 0.3   # a game gallon: enough to limp a wreck across town (guess)
## The deli's menu, in key order.
const ORDER := ["toast", "coffee"]


static func is_drink(id: String) -> bool:
	return MENU[id].get("drink", false)


## Carried things that aren't eaten (the gas can).
static func is_item(id: String) -> bool:
	return MENU.get(id, {}).get("item", false)


static func make(id: String) -> Node3D:
	match id:
		"gas_can":
			return ItemMeshes.gas_can(true)
		"gas_can_empty":
			return ItemMeshes.gas_can(false)
		"coffee":
			return ItemMeshes.coffee()
		"pastel":
			return ItemMeshes.pastel()
		"beer":
			return _kit_item("bottle", "Beer")
		"fish":
			return _kit_item("fish_smoked", "Fish")
	return ItemMeshes.toast()


## A hand-held item from the neighbours' prop kit (origin at its base).
static func _kit_item(part: String, item_name: String) -> Node3D:
	var root := Node3D.new()
	root.name = item_name
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = EnvProps.mesh("neighbors", part)
	mi.material_override = EnvProps.material("neighbors")
	root.add_child(mi)
	return root
