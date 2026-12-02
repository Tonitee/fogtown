class_name Food
## What the deli sells. Prices match the menu board painted in the deli
## interior; how filling each item is and how long it takes to finish are
## first guesses for review.

const MENU := {
	"toast": {"name": "TOAST", "price": 2, "fill": 35.0, "bites": 3, "bite_time": 0.8, "sound": "bite"},
	"coffee": {"name": "COFFEE", "price": 1, "fill": 12.0, "bites": 2, "bite_time": 1.0, "sound": "sip"},
}
const ORDER := ["toast", "coffee"]


static func make(id: String) -> Node3D:
	return ItemMeshes.toast() if id == "toast" else ItemMeshes.coffee()
