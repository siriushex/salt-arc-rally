class_name RallyLooks
extends ColorRect
const NAMES := ["Оригинал","Мультфильм","Печатный комикс","Гуашь","Майами на закате","Неоновая ночь","Киноплёнка","Цветокоррекция"]
const SCHEMA := [
	["amount","Сила стиля",0,1,.01,1.],["bands","Ступени света · 0 выкл.",0,16,1,6.],
	["feather","Мягкость переходов",.005,.5,.005,.13],["contour","Плотность контура",0,1,.01,.65],
	["thickness","Линия, пикс.",.3,4,.05,1.25],["threshold","Порог деталей",.02,.85,.01,.21],
	["ink","Цвет линий",0,0,0,Color("#172038")],["chroma","Насыщенность",0,2,.01,1.19],
	["contrast","Контраст",.5,1.8,.01,1.05],["lift","Яркость",-.24,.24,.005,.025],
	["wash","Сглаживание красок",0,2.4,.05,.55],["shade","Тонирование",0,1,.01,.1],
	["low","Цвет теней",0,0,0,Color("#84caf2")],["high","Цвет света",0,0,0,Color("#ffecd2")],
	["halftone","Печатные точки",0,1,.01,0.],["pitch","Шаг точек, пикс.",2.5,14,.25,5.],
	["edge_glow","Свечение границ",0,1,.01,0.],["bloom","Ореол света",0,.85,.01,0.],
	["noise","Зернистость",0,.28,.005,0.],["vignette","Виньетка",0,.85,.01,.1],
	["offset_rgb","Разделение RGB",0,12,.1,0.],
	["exposure","Экспозиция, ст.",-2,2,.01,0.],["temperature","Температура",-1,1,.01,0.],
	["tint","Оттенок (зелёный ↔ пурпур)",-1,1,.01,0.],["gamma","Гамма",.5,2,.01,1.],["compare","Сравнить половины",0,0,0,false]]
const STYLE := [
	{}, {},
	{"bands":4.,"feather":.026,"ink":Color("#12121d"),"contour":.95,"thickness":1.72,"threshold":.18,"chroma":1.46,"halftone":.53,"pitch":6.,"contrast":1.13,"noise":.044},
	{"bands":9.,"feather":.29,"wash":1.66,"ink":Color("#584448"),"threshold":.29,"chroma":1.1,"contrast":.89,"contour":.39,"thickness":2.4,"shade":.31,"noise":.105,"lift":.064},
	{"bands":0.,"wash":0.,"contour":0.,"chroma":1.25,"shade":.71,"low":Color("#7397e6"),"high":Color("#ffbb84"),"bloom":.17,"contrast":1.18,"vignette":.23},
	{"bands":0.,"wash":0.,"contour":.08,"threshold":.21,"edge_glow":.57,"chroma":1.42,"shade":.89,"low":Color("#23c8ff"),"high":Color("#fe5dbe"),"bloom":.27,"offset_rgb":3.5,"contrast":1.33,"lift":-.12,"vignette":.42},
	{"bands":0.,"wash":.08,"contour":0.,"chroma":.71,"shade":.56,"low":Color("#7ab2b0"),"high":Color("#ffd3a3"),"contrast":1.2,"lift":.027,"noise":.105,"vignette":.38,"offset_rgb":1.6},
	{"bands":0.,"wash":0.,"contour":0.,"threshold":.85,"chroma":1.,"contrast":1.,"lift":0.,"shade":0.,"noise":0.,"vignette":0.,"low":Color.WHITE,"high":Color.WHITE}
]
var fx := ShaderMaterial.new()
var mode := 0.0:
	set(v):
		mode = clampf(roundf(v),0.,NAMES.size()-1.)
		visible = mode>0.
	

func _ready() -> void:
	fx.shader = preload("res://shaders/print.gdshader")
	material = fx
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
