class_name MiradorUI
extends CanvasLayer
## Toda a interface de usuário (porta index.html, styles.css, ui.js, shop.js e menus de boot.js):
## Tela de título, HUD 2D, controles touch, objetivo, mensagens, toast, zona, diálogos,
## loja (Arsenal do Pimenta), pausa (progresso, ajuda, estatísticas), tela final e mapa completo.

const COL_SUN := Color("#ffb02e")
const COL_HOT := Color("#ff4f6d")
const COL_SEA := Color("#14b8c4")

var hud: MiradorHUD = null
var full_map: MiradorFullMap = null

var dialog_open: bool = false
var _dlg_area: Control = null
var _dlg_q: Array = []
var _dlg_cb: Variant = null
var _dlg_t: int = 0

var _big_timer: float = 0.0
var _toast_timer: float = 0.0
var _zone_timer: float = 0.0
var _new_confirm: bool = false
var _last_btn_state: String = ""

# Referências UI
var _title_panel: Control = null
var _btn_continue: Button = null
var _btn_new: Button = null
var _play_root: Control = null

var _joy_hint: PanelContainer = null
var _look_hint: PanelContainer = null
var _joy_base: Control = null
var _joy_knob: Control = null

var _btn_fire: Button = null
var _btn_enter: Button = null
var _btn_alt: Button = null
var _btn_weap: Button = null
var _btn_radio: Button = null

var _objective_box: PanelContainer = null
var _objective_lbl: RichTextLabel = null
var _big_box: VBoxContainer = null
var _big_title: Label = null
var _big_sub: Label = null
var _toast_box: PanelContainer = null
var _toast_lbl: Label = null
var _zone_lbl: Label = null

var _dlg_box: PanelContainer = null
var _dlg_av_panel: PanelContainer = null
var _dlg_av_lbl: Label = null
var _dlg_who: Label = null
var _dlg_txt: Label = null

var _shop_modal: Control = null
var _shop_sub: Label = null
var _shop_list: VBoxContainer = null

var _pause_modal: Control = null
var _pause_info: Label = null
var _p_sound: Button = null
var _p_truck_sound: Button = null
var _p_gfx: Button = null
var _p_aim: Button = null
var _p_num: Button = null
var _p_cam: Button = null
var _p_job: Button = null
var _p_new: Button = null
var _p_cfg_box: VBoxContainer = null
var _p_extra: VBoxContainer = null
var _p_tab_btns: Dictionary = {}
var _p_active_tab: String = "cfg"

var _end_modal: Control = null
var _end_stats: VBoxContainer = null

var _map_modal: Control = null
var _map_info: Label = null
var _map_clear: Button = null
var _map_legend: PanelContainer = null
var _map_district_list: VBoxContainer = null
var _map_poi_list: VBoxContainer = null
var _map_food_list: VBoxContainer = null

var _radio_modal: Control = null
var _radio_status: Label = null
var _radio_portable_btn: Button = null
var _radio_car_out_btn: Button = null
var _radio_trucks_btn: Button = null
var _radio_list: VBoxContainer = null
var _radio_in_name: LineEdit = null
var _radio_in_genre: LineEdit = null
var _radio_in_url: LineEdit = null
var _radio_err: Label = null
var _sii_dialog: FileDialog = null

func build_ui() -> void:
	layer = 10
	# HUD 2D (minimapa, barras, mira, bússola)
	hud = MiradorHUD.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(hud)
	GState.hud = hud

	# Container de controles em jogo
	_play_root = Control.new()
	_play_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_play_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play_root.visible = false
	add_child(_play_root)

	_build_touch_and_top()
	_build_banners()
	_build_dialog()
	_build_shop_modal()
	_build_pause_modal()
	_build_ending_modal()
	_build_map_modal()
	_build_radio_modal()
	_build_title_screen()

func _style_box(bg: Color, border: Color = Color(1, 1, 1, 0.2), radius: int = 14, bw: int = 2, pad: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad; sb.content_margin_right = pad
	sb.content_margin_top = pad * 0.7; sb.content_margin_bottom = pad * 0.7
	return sb

func _make_btn(text: String, main_style: bool = false, radius: int = 14, border_col: Color = Color(1, 1, 1, 0.25)) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 44)
	var bg: Color = COL_SUN if main_style else Color(1, 1, 1, 0.08)
	var bc: Color = Color.WHITE if main_style else border_col
	b.add_theme_stylebox_override("normal", _style_box(bg, bc, radius, 2, 12))
	b.add_theme_stylebox_override("hover", _style_box(bg.lightened(0.12), bc, radius, 2, 12))
	b.add_theme_stylebox_override("pressed", _style_box(bg.lightened(0.24), bc, radius, 2, 12))
	b.add_theme_stylebox_override("disabled", _style_box(Color(1, 1, 1, 0.04), Color(1, 1, 1, 0.1), radius, 2, 12))
	b.add_theme_color_override("font_color", Color("#1a0f00") if main_style else Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color("#1a0f00") if main_style else Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color("#1a0f00") if main_style else Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.35))
	b.add_theme_font_size_override("font_size", 16 if main_style else 14)
	return b

func _make_circle_btn(text: String, sz: float, border_col: Color, bg_col: Color = Color(0.04, 0.04, 0.1, 0.45), fsize: int = 11) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(sz, sz)
	b.size = Vector2(sz, sz)
	var r: int = int(sz * 0.5)
	b.add_theme_stylebox_override("normal", _style_box(bg_col, border_col, r, 3, 2))
	b.add_theme_stylebox_override("hover", _style_box(bg_col.lightened(0.15), border_col, r, 3, 2))
	b.add_theme_stylebox_override("pressed", _style_box(Color(1, 1, 1, 0.35), border_col, r, 3, 2))
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_font_size_override("font_size", fsize)
	return b

func _build_touch_and_top() -> void:
	# Hints de arrastar (somem no primeiro toque/tecla)
	_joy_hint = PanelContainer.new()
	_joy_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_hint.add_theme_stylebox_override("panel", _style_box(Color(0, 0, 0, 0.15), Color(1, 1, 1, 0.28), 55, 2, 10))
	_joy_hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_joy_hint.offset_left = 48; _joy_hint.offset_bottom = -70; _joy_hint.offset_right = 158; _joy_hint.offset_top = -180
	var jhl := Label.new(); jhl.text = "arraste aqui\npara mover"; jhl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; jhl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	jhl.add_theme_font_size_override("font_size", 11); jhl.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	_joy_hint.add_child(jhl); _play_root.add_child(_joy_hint)

	_look_hint = PanelContainer.new()
	_look_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_look_hint.add_theme_stylebox_override("panel", _style_box(Color(0, 0, 0, 0.15), Color(1, 1, 1, 0.28), 14, 2, 10))
	_look_hint.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_look_hint.offset_right = -44; _look_hint.offset_left = -164; _look_hint.offset_top = -40; _look_hint.offset_bottom = 20
	var lhl := Label.new(); lhl.text = ("arraste aqui\npara olhar" if OS.has_feature("mobile") else "mova o mouse\npara olhar\n(Alt: cursor)"); lhl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lhl.add_theme_font_size_override("font_size", 11); lhl.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	_look_hint.add_child(lhl); _play_root.add_child(_look_hint)

	# Joystick visual
	_joy_base = Panel.new()
	_joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_base.size = Vector2(128, 128)
	_joy_base.visible = false
	_joy_base.add_theme_stylebox_override("panel", _style_box(Color(0, 0, 0, 0.22), Color(1, 1, 1, 0.35), 64, 3, 0))
	_play_root.add_child(_joy_base)
	_joy_knob = Panel.new()
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_knob.size = Vector2(58, 58)
	_joy_knob.position = Vector2(35, 35)
	_joy_knob.add_theme_stylebox_override("panel", _style_box(Color(0.9, 0.9, 0.95, 0.92), Color(1, 1, 1, 0.8), 29, 2, 0))
	_joy_base.add_child(_joy_knob)

	# Botões de ação (canto inferior direito)
	var btns := Control.new()
	btns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btns.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btns.offset_left = -224; btns.offset_top = -224; btns.offset_right = -12; btns.offset_bottom = -12
	_play_root.add_child(btns)

	_btn_fire = _make_circle_btn("ATIRAR", 96, COL_HOT, Color(0.47, 0.04, 0.12, 0.45), 12)
	_btn_fire.position = Vector2(116, 116)
	_btn_fire.button_down.connect(func(): GState.input_mgr.set_fire(true))
	_btn_fire.button_up.connect(func(): GState.input_mgr.set_fire(false))
	btns.add_child(_btn_fire)

	_btn_enter = _make_circle_btn("ENTRAR", 70, COL_SUN, Color(0.04, 0.04, 0.1, 0.45), 11)
	_btn_enter.position = Vector2(34, 140)
	_btn_enter.pressed.connect(func(): GState.player_ctrl.try_enter_exit())
	btns.add_child(_btn_enter)

	_btn_alt = _make_circle_btn("CORRER", 70, COL_SEA, Color(0.04, 0.04, 0.1, 0.45), 11)
	_btn_alt.position = Vector2(130, 34)
	_btn_alt.button_down.connect(func(): GState.input_mgr.set_alt(true))
	_btn_alt.button_up.connect(func(): GState.input_mgr.set_alt(false))
	btns.add_child(_btn_alt)

	_btn_weap = _make_circle_btn("PUNHO", 58, Color(1, 1, 1, 0.55), Color(0.04, 0.04, 0.1, 0.45), 10)
	_btn_weap.position = Vector2(58, 68)
	_btn_weap.pressed.connect(func(): GState.player_ctrl.cycle_weapon())
	btns.add_child(_btn_weap)

	_btn_radio = _make_circle_btn("RÁDIO", 50, Color(1, 1, 1, 0.55), Color(0.04, 0.04, 0.1, 0.45), 9)
	_btn_radio.position = Vector2(0, 78)
	_btn_radio.visible = false
	_btn_radio.pressed.connect(func(): GState.audio.next_station())
	btns.add_child(_btn_radio)

	# Botões de topo (Pausa + Mapa)
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_LEFT)
	top.offset_left = 10; top.offset_top = 10
	top.add_theme_constant_override("separation", 8)
	_play_root.add_child(top)
	var b_pause := _make_btn("❚❚", false, 12, Color(1, 1, 1, 0.45))
	b_pause.custom_minimum_size = Vector2(44, 40)
	b_pause.pressed.connect(func(): toggle_pause())
	top.add_child(b_pause)
	var b_map := _make_btn("MAPA", false, 12, Color(1, 1, 1, 0.45))
	b_map.custom_minimum_size = Vector2(68, 40)
	b_map.pressed.connect(func(): toggle_map())
	top.add_child(b_map)
	var b_rad := _make_btn("RÁDIO", false, 12, Color(1, 1, 1, 0.45))
	b_rad.custom_minimum_size = Vector2(72, 40)
	b_rad.pressed.connect(func(): toggle_radio())
	top.add_child(b_rad)

func _build_banners() -> void:
	# Objetivo
	_objective_box = PanelContainer.new()
	_objective_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objective_box.visible = false
	_objective_box.add_theme_stylebox_override("panel", _style_box(Color(0, 0, 0, 0.55), Color(0, 0, 0, 0), 12, 0, 12))
	_objective_box.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_objective_box.offset_left = 160; _objective_box.offset_right = -160; _objective_box.offset_top = 56
	_objective_lbl = RichTextLabel.new()
	_objective_lbl.bbcode_enabled = true; _objective_lbl.fit_content = true; _objective_lbl.scroll_active = false
	_objective_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objective_lbl.add_theme_font_size_override("normal_font_size", 14)
	_objective_lbl.add_theme_font_size_override("bold_font_size", 14)
	_objective_box.add_child(_objective_lbl)
	_play_root.add_child(_objective_box)

	# BigMsg
	_big_box = VBoxContainer.new()
	_big_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_big_box.visible = false
	_big_box.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
	_big_box.anchor_top = 0.28; _big_box.anchor_bottom = 0.48
	_big_title = Label.new()
	_big_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_big_title.add_theme_font_size_override("font_size", 46)
	_big_title.add_theme_color_override("font_color", COL_SUN)
	_big_title.add_theme_color_override("font_outline_color", Color.BLACK)
	_big_title.add_theme_constant_override("outline_size", 8)
	_big_box.add_child(_big_title)
	_big_sub = Label.new()
	_big_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_big_sub.add_theme_font_size_override("font_size", 18)
	_big_sub.add_theme_color_override("font_color", Color.WHITE)
	_big_sub.add_theme_color_override("font_outline_color", Color.BLACK)
	_big_sub.add_theme_constant_override("outline_size", 5)
	_big_box.add_child(_big_sub)
	_play_root.add_child(_big_box)

	# Toast
	_toast_box = PanelContainer.new()
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_box.visible = false
	_toast_box.add_theme_stylebox_override("panel", _style_box(Color(0, 0, 0, 0.7), Color(0, 0, 0, 0), 10, 0, 12))
	_toast_box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_toast_box.offset_left = 180; _toast_box.offset_right = -180; _toast_box.offset_bottom = -22; _toast_box.offset_top = -56
	_toast_lbl = Label.new()
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_lbl.add_theme_font_size_override("font_size", 13)
	_toast_box.add_child(_toast_lbl)
	_play_root.add_child(_toast_box)

	# Nome da rua / zona
	_zone_lbl = Label.new()
	_zone_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_zone_lbl.visible = false
	_zone_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_zone_lbl.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_zone_lbl.offset_right = -16; _zone_lbl.offset_left = -400; _zone_lbl.offset_bottom = -240; _zone_lbl.offset_top = -272
	_zone_lbl.add_theme_font_size_override("font_size", 20)
	_zone_lbl.add_theme_color_override("font_color", Color.WHITE)
	_zone_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	_zone_lbl.add_theme_constant_override("outline_size", 6)
	_play_root.add_child(_zone_lbl)

func _build_dialog() -> void:
	_dlg_box = PanelContainer.new()
	_dlg_box.visible = false
	_dlg_box.add_theme_stylebox_override("panel", _style_box(Color(0.055, 0.04, 0.133, 0.94), Color(1, 1, 1, 0.2), 16, 2, 14))
	_dlg_box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_dlg_box.offset_left = 120; _dlg_box.offset_right = -120; _dlg_box.offset_bottom = -16; _dlg_box.offset_top = -126
	# clicar em qualquer lugar avança a conversa (menos nos botões de pausa, mapa e rádio, no alto)
	_dlg_area = Control.new()
	_dlg_area.visible = false
	_dlg_area.set_anchors_preset(Control.PRESET_FULL_RECT); _dlg_area.offset_top = 60
	add_child(_dlg_area)
	var on_click: Callable = func(ev: InputEvent):
		if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed):
			if Time.get_ticks_msec() - _dlg_t >= 280:
				GState.audio.sfx("click", 0.0, 0.0, 0.6)
				next_line()
	_dlg_area.gui_input.connect(on_click); _dlg_box.gui_input.connect(on_click)
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	_dlg_box.add_child(hbox)

	_dlg_av_panel = PanelContainer.new()
	_dlg_av_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dlg_av_panel.custom_minimum_size = Vector2(54, 54)
	_dlg_av_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_dlg_av_lbl = Label.new()
	_dlg_av_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dlg_av_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dlg_av_lbl.add_theme_font_size_override("font_size", 22)
	_dlg_av_lbl.add_theme_color_override("font_color", Color("#111111"))
	_dlg_av_panel.add_child(_dlg_av_lbl)
	hbox.add_child(_dlg_av_panel)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(vbox)
	_dlg_who = Label.new()
	_dlg_who.add_theme_font_size_override("font_size", 14)
	_dlg_who.add_theme_color_override("font_color", COL_SUN)
	vbox.add_child(_dlg_who)
	_dlg_txt = Label.new()
	_dlg_txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dlg_txt.add_theme_font_size_override("font_size", 16)
	vbox.add_child(_dlg_txt)
	var hint := Label.new()
	hint.text = "toque para continuar ▸" if OS.has_feature("mobile") else "clique ou aperte Espaço para continuar ▸"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", COL_SUN)
	vbox.add_child(hint)
	add_child(_dlg_box)

func _make_modal_panel(title_text: String) -> Dictionary:
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.02, 0.094, 0.88)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.visible = false
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(480, 0)
	panel.add_theme_stylebox_override("panel", _style_box(Color("#1d0f3d"), Color(1, 1, 1, 0.16), 20, 2, 18))
	center.add_child(panel)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(460, 480)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(vbox)

	var h2 := Label.new()
	h2.text = title_text
	h2.add_theme_font_size_override("font_size", 26)
	h2.add_theme_color_override("font_color", COL_SUN)
	vbox.add_child(h2)
	return {"modal": bg, "vbox": vbox, "title": h2}

func _build_shop_modal() -> void:
	var m: Dictionary = _make_modal_panel("Arsenal do Pimenta")
	_shop_modal = m["modal"]
	var vbox: VBoxContainer = m["vbox"]
	_shop_sub = Label.new(); _shop_sub.add_theme_font_size_override("font_size", 14); vbox.add_child(_shop_sub)
	_shop_list = VBoxContainer.new(); _shop_list.add_theme_constant_override("separation", 6); vbox.add_child(_shop_list)
	var b_close := _make_btn("Sair da loja", true)
	b_close.pressed.connect(func(): _shop_modal.visible = false; GState.G["paused"] = false)
	vbox.add_child(b_close)

func _build_pause_modal() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.025, 0.018, 0.08, 0.88)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.visible = false
	add_child(bg)
	_pause_modal = bg

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(640, 520)
	panel.add_theme_stylebox_override("panel", _style_box(Color("#190d35"), Color(1, 1, 1, 0.18), 20, 2, 20))
	center.add_child(panel)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	panel.add_child(root_v)

	# Cabeçalho + resumo de status
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	root_v.add_child(hdr)
	var h2 := Label.new()
	h2.text = "PAUSADO"
	h2.add_theme_font_size_override("font_size", 26)
	h2.add_theme_color_override("font_color", COL_SUN)
	hdr.add_child(h2)
	_pause_info = Label.new()
	_pause_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pause_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pause_info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_pause_info.add_theme_font_size_override("font_size", 12)
	_pause_info.add_theme_color_override("font_color", Color(1, 1, 1, 0.82))
	hdr.add_child(_pause_info)

	# Barra de ações rápidas (Continuar · Mapa · Rádio)
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 8)
	root_v.add_child(act_row)
	var b_res := _make_btn("▶ Continuar", true, 12)
	b_res.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_res.pressed.connect(func(): toggle_pause())
	act_row.add_child(b_res)
	var b_map_q := _make_btn("Mapa (M)", false, 12, COL_SEA)
	b_map_q.custom_minimum_size = Vector2(120, 44)
	b_map_q.pressed.connect(func(): toggle_map())
	act_row.add_child(b_map_q)
	var b_rad_q := _make_btn("Rádio (O)", false, 12, COL_SUN)
	b_rad_q.custom_minimum_size = Vector2(120, 44)
	b_rad_q.pressed.connect(func(): toggle_radio())
	act_row.add_child(b_rad_q)

	# Abas intuitivas: Configurações · Como Jogar · Progresso · Estatísticas
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 6)
	root_v.add_child(tab_row)
	_p_tab_btns.clear()
	for pair in [["cfg", "Configurações"], ["help", "Como Jogar"], ["prog", "Progresso"], ["stats", "Estatísticas"]]:
		var key: String = pair[0]; var lbl: String = pair[1]
		var tb := _make_btn(lbl, false, 10)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 36)
		tb.pressed.connect(func(): _select_pause_tab(key))
		tab_row.add_child(tb)
		_p_tab_btns[key] = tb

	# Card com rolagem para o conteúdo da aba ativa
	var card := PanelContainer.new()
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _style_box(Color(0, 0, 0, 0.28), Color(1, 1, 1, 0.1), 14, 1, 12))
	root_v.add_child(card)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card.add_child(scroll)

	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	scroll.add_child(content)

	# Aba Configurações
	_p_cfg_box = VBoxContainer.new()
	_p_cfg_box.add_theme_constant_override("separation", 8)
	content.add_child(_p_cfg_box)

	_p_sound = _make_btn("Som: ligado", false, 12)
	_p_sound.pressed.connect(func():
		GState.audio.init_audio()
		GState.audio.set_sound(not GState.audio.AU["on"])
		_p_sound.text = "Som: " + ("ligado" if GState.audio.AU["on"] else "desligado")
		GState.save_mgr.save_game())
	_p_cfg_box.add_child(_p_sound)

	_p_truck_sound = _make_btn("Som dos carros de som: ligado", false, 12)
	_p_truck_sound.pressed.connect(func():
		GState.audio.init_audio()
		GState.audio.set_sound_trucks(not bool(GState.audio.AU.get("soundTrucks", true)))
		_p_truck_sound.text = "Som dos carros de som: " + ("ligado" if bool(GState.audio.AU.get("soundTrucks", true)) else "desligado")
		GState.save_mgr.save_game())
	_p_cfg_box.add_child(_p_truck_sound)

	_p_gfx = _make_btn("Gráficos: premium (efeitos)", false, 12)
	_p_gfx.pressed.connect(func():
		var lvl: int = (GState.renderer.gfx_level() + 2) % 3
		GState.renderer.apply_gfx_level(lvl)
		GState.G["gfxLocked"] = true
		_p_gfx.text = GState.renderer.gfx_label()
		GState.save_mgr.save_gfx(lvl))
	_p_cfg_box.add_child(_p_gfx)

	_p_cam = _make_btn("Câmera (V): Terceira Pessoa", false, 12)
	_p_cam.pressed.connect(func():
		GState.renderer.cycle_cam_mode()
		_p_cam.text = "Câmera (V): " + GState.renderer.cam_mode_label())
	_p_cfg_box.add_child(_p_cam)

	_p_aim = _make_btn("", false, 12)
	_p_aim.pressed.connect(func():
		GState.aim.level = (GState.aim.level + 1) % 3; GState.aim.release(); GState.aim.save_cfg(); _aim_labels())
	_p_cfg_box.add_child(_p_aim)
	_p_num = _make_btn("", false, 12)
	_p_num.pressed.connect(func():
		GState.aim.numbers = not GState.aim.numbers; GState.aim.save_cfg(); _aim_labels())
	_p_cfg_box.add_child(_p_num)

	_p_job = _make_btn("Encerrar bico atual", false, 12, Color("#ffa94d"))
	_p_job.visible = false
	_p_job.pressed.connect(func():
		toggle_pause()
		if GState.missions.M != null and GState.missions.M["def"].has("job"):
			GState.missions.fail_mission("Você encerrou o bico"))
	_p_cfg_box.add_child(_p_job)

	_p_new = _make_btn("Novo jogo (apagar progresso)", false, 12, Color("#ff6b6b"))
	_p_new.pressed.connect(func():
		if not _new_confirm:
			_new_confirm = true; _p_new.text = "Clique de novo para confirmar Novo Jogo"; return
		_new_confirm = false; close_modals(); GState.G["paused"] = false; GState.main.new_game())
	_p_cfg_box.add_child(_p_new)

	# Container compartilhado das abas Como Jogar / Progresso / Estatísticas
	_p_extra = VBoxContainer.new()
	_p_extra.add_theme_constant_override("separation", 6)
	_p_extra.visible = false
	content.add_child(_p_extra)

func _build_ending_modal() -> void:
	var m: Dictionary = _make_modal_panel("FIM")
	_end_modal = m["modal"]
	var vbox: VBoxContainer = m["vbox"]
	var p := Label.new()
	p.text = "O Doutor caiu, a verdade foi ao ar e a oficina continua aberta. Obrigado por jogar! Mirador segue viva: bicos com 100 níveis, territórios, pequis dourados e as fitas do Seu Raimundo esperam por você."
	p.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; p.add_theme_font_size_override("font_size", 14)
	vbox.add_child(p)
	_end_stats = VBoxContainer.new(); vbox.add_child(_end_stats)
	var b_close := _make_btn("Continuar explorando", true)
	b_close.pressed.connect(func(): _end_modal.visible = false; GState.G["paused"] = false)
	vbox.add_child(b_close)

func _build_map_modal() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.02, 0.094, 0.94)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.visible = false
	add_child(bg)
	_map_modal = bg

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 10); margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 10); margin.add_theme_constant_override("margin_bottom", 10)
	bg.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	vbox.add_child(bar)
	_map_info = Label.new()
	_map_info.text = "Arraste para mover · toque para marcar destino"
	_map_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_info.add_theme_font_size_override("font_size", 13)
	bar.add_child(_map_info)

	var add_tool := func(lbl: String, cb: Callable) -> Button:
		var b := _make_btn(lbl, false, 10, Color(1, 1, 1, 0.45))
		b.custom_minimum_size = Vector2(44, 38)
		b.pressed.connect(cb)
		bar.add_child(b)
		return b
	add_tool.call("−", func(): full_map.zoom_at(full_map.size.x * 0.5, full_map.size.y * 0.5, 1.0 / 1.28); GState.audio.sfx("click", 0.0, 0.0, 0.5))
	add_tool.call("+", func(): full_map.zoom_at(full_map.size.x * 0.5, full_map.size.y * 0.5, 1.28); GState.audio.sfx("click", 0.0, 0.0, 0.5))
	add_tool.call("Eu", func(): full_map.focus_player(); GState.audio.sfx("click", 0.0, 0.0, 0.5))
	add_tool.call("Cidade", func(): full_map.focus_city(); GState.audio.sfx("click", 0.0, 0.0, 0.5))
	add_tool.call("Legenda", func():
		_map_legend.visible = not _map_legend.visible
		GState.audio.sfx("click", 0.0, 0.0, 0.5))
	_map_clear = add_tool.call("Limpar", func(): full_map.clear_route())
	add_tool.call("Fechar", func(): toggle_map())

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	vbox.add_child(body)

	full_map = MiradorFullMap.new()
	full_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	full_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	full_map.info_changed.connect(func(txt: String, has_wp: bool):
		_map_info.text = txt; _map_clear.visible = has_wp)
	body.add_child(full_map)
	GState.full_map = full_map

	# Painel lateral interativo de Legenda + Pontos da Cidade
	_map_legend = PanelContainer.new()
	_map_legend.custom_minimum_size = Vector2(265, 0)
	_map_legend.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_legend.add_theme_stylebox_override("panel", _style_box(Color("#150d2b"), Color(1, 1, 1, 0.16), 14, 1, 12))
	body.add_child(_map_legend)

	var leg_scroll := ScrollContainer.new()
	leg_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	leg_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leg_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_map_legend.add_child(leg_scroll)

	var leg_v := VBoxContainer.new()
	leg_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leg_v.add_theme_constant_override("separation", 6)
	leg_scroll.add_child(leg_v)

	var lh1 := Label.new(); lh1.text = "LEGENDA DO MAPA"
	lh1.add_theme_font_size_override("font_size", 13); lh1.add_theme_color_override("font_color", COL_SUN)
	leg_v.add_child(lh1)
	for sw in [
		[Color("#474d59"), "Rua Asfaltada"],
		[Color("#b88454"), "Estrada de Barro"],
		[Color("#48a64c"), "Praças e Parques"],
		[Color("#2b88d8"), "Rio Itapecuru"],
		[Color("#d98aff"), "Rota GPS Ativa"],
		[Color("#ff922b"), "Máquina / Carrinho de Comida [L]"],
	]:
		var sh := HBoxContainer.new(); sh.add_theme_constant_override("separation", 8)
		var cr := ColorRect.new(); cr.color = sw[0]; cr.custom_minimum_size = Vector2(22, 12); cr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var sl := Label.new(); sl.text = sw[1]; sl.add_theme_font_size_override("font_size", 12); sl.add_theme_color_override("font_color", Color(1, 1, 1, 0.88))
		sh.add_child(cr); sh.add_child(sl); leg_v.add_child(sh)

	var lh_d := Label.new(); lh_d.text = "BAIRROS DE MIRADOR"
	lh_d.add_theme_font_size_override("font_size", 12); lh_d.add_theme_color_override("font_color", COL_SUN)
	leg_v.add_child(lh_d)

	_map_district_list = VBoxContainer.new()
	_map_district_list.add_theme_constant_override("separation", 4)
	leg_v.add_child(_map_district_list)

	var lh_f := Label.new(); lh_f.text = "MÁQUINAS DE COMIDA / LANCHE [L]"
	lh_f.add_theme_font_size_override("font_size", 12); lh_f.add_theme_color_override("font_color", Color("#ff922b"))
	leg_v.add_child(lh_f)

	_map_food_list = VBoxContainer.new()
	_map_food_list.add_theme_constant_override("separation", 4)
	leg_v.add_child(_map_food_list)

	var lh2 := Label.new(); lh2.text = "PONTOS DE MIRADOR (clique p/ ir)"
	lh2.add_theme_font_size_override("font_size", 12); lh2.add_theme_color_override("font_color", COL_SEA)
	leg_v.add_child(lh2)

	_map_poi_list = VBoxContainer.new()
	_map_poi_list.add_theme_constant_override("separation", 4)
	leg_v.add_child(_map_poi_list)

	var hint := Label.new()
	hint.text = "Arraste para mover · roda do mouse ou +/− para zoom · clique no mapa ou na legenda para traçar rota GPS · M fecha"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	vbox.add_child(hint)

func _make_input(placeholder: String) -> LineEdit:
	var le := LineEdit.new()
	le.placeholder_text = placeholder
	le.custom_minimum_size = Vector2(0, 38)
	le.add_theme_stylebox_override("normal", _style_box(Color(0, 0, 0, 0.45), Color(1, 1, 1, 0.25), 10, 1, 10))
	le.add_theme_stylebox_override("focus", _style_box(Color(0, 0, 0, 0.6), COL_SUN, 10, 2, 10))
	le.add_theme_color_override("font_color", Color.WHITE)
	le.add_theme_color_override("font_placeholder_color", Color(1, 1, 1, 0.45))
	le.add_theme_font_size_override("font_size", 13)
	return le

func _build_radio_modal() -> void:
	var m: Dictionary = _make_modal_panel("Rádio ao Vivo")
	_radio_modal = m["modal"]
	var vbox: VBoxContainer = m["vbox"]

	_radio_status = Label.new()
	_radio_status.text = "Desligado"
	_radio_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_radio_status.add_theme_font_size_override("font_size", 13)
	_radio_status.add_theme_color_override("font_color", Color("#7dffa1"))
	vbox.add_child(_radio_status)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	vbox.add_child(top_row)
	var b_off := _make_btn("Desligar", false, 10)
	b_off.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_off.pressed.connect(func():
		GState.audio.init_audio()
		GState.audio.set_station(0, false)
		_render_radio())
	top_row.add_child(b_off)

	_radio_car_out_btn = _make_btn("Som fora (carro de som · K): ligado", false, 10)
	_radio_car_out_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_radio_car_out_btn.pressed.connect(func():
		GState.player_ctrl.toggle_car_radio_outside()
		_render_radio())
	top_row.add_child(_radio_car_out_btn)

	_radio_trucks_btn = _make_btn("Som dos carros de som: ligado", false, 10)
	_radio_trucks_btn.pressed.connect(func():
		GState.audio.init_audio()
		GState.audio.set_sound_trucks(not bool(GState.audio.AU.get("soundTrucks", true)))
		GState.save_mgr.save_game()
		_render_radio())
	vbox.add_child(_radio_trucks_btn)

	_radio_list = VBoxContainer.new()
	_radio_list.add_theme_constant_override("separation", 6)
	vbox.add_child(_radio_list)

	var add_hdr := Label.new()
	add_hdr.text = "Adicionar rádio real (estilo ETS2 · stream MP3)"
	add_hdr.add_theme_font_size_override("font_size", 14)
	add_hdr.add_theme_color_override("font_color", COL_SUN)
	vbox.add_child(add_hdr)

	_radio_in_name = _make_input("Nome da rádio (ex: Minha FM)")
	vbox.add_child(_radio_in_name)
	_radio_in_genre = _make_input("Gênero (ex: Sertanejo, Rock, MPB)")
	vbox.add_child(_radio_in_genre)
	_radio_in_url = _make_input("URL MP3 (https://... ou linha ETS2 url|nome|gênero)")
	vbox.add_child(_radio_in_url)

	_radio_err = Label.new()
	_radio_err.visible = false
	_radio_err.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_radio_err.add_theme_font_size_override("font_size", 12)
	_radio_err.add_theme_color_override("font_color", Color("#ff6b6b"))
	vbox.add_child(_radio_err)

	var b_add := _make_btn("+ Adicionar e Tocar", false, 12, Color("#7dffa1"))
	b_add.pressed.connect(func():
		GState.audio.init_audio()
		var res: Dictionary = GState.audio.live_radio.add_station(_radio_in_name.text, _radio_in_genre.text, _radio_in_url.text)
		if not res["ok"]:
			_radio_err.text = str(res["err"]); _radio_err.visible = true; return
		_radio_err.visible = false
		_radio_in_name.text = ""; _radio_in_genre.text = ""; _radio_in_url.text = ""
		if GState.audio.can_control_radio():
			GState.audio.set_station(int(res["index"]), true)
		else:
			toast("Rádio salva! Entre em um carro (ou saia de um carro de som) para ouvir", 2.8)
		_render_radio())
	vbox.add_child(b_add)

	_sii_dialog = FileDialog.new()
	_sii_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_sii_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_sii_dialog.title = "Selecionar live_streams.sii (RadioTrucker / ETS2)"
	_sii_dialog.filters = PackedStringArray(["*.sii ; Lista de Rádios ETS2 / RadioTrucker"])
	_sii_dialog.file_selected.connect(func(path: String):
		GState.audio.init_audio()
		var res: Dictionary = GState.audio.live_radio.import_sii_file(path)
		if not res["ok"]:
			_radio_err.text = str(res["err"]); _radio_err.visible = true
		else:
			_radio_err.visible = false
			toast(str(res["added"]) + " rádio(s) importada(s) do RadioTrucker!", 3.2)
		_render_radio())
	add_child(_sii_dialog)

	var b_imp := _make_btn("Importar live_streams.sii (RadioTrucker / ETS2)", false, 12, COL_SEA)
	b_imp.pressed.connect(func():
		_sii_dialog.popup_centered_ratio(0.65))
	vbox.add_child(b_imp)

	var b_reset := _make_btn("Restaurar rádio padrão (Radial 87.9 FM · Mirador)", false, 12)
	b_reset.pressed.connect(func():
		GState.audio.init_audio()
		GState.audio.live_radio.reset_defaults()
		if int(GState.audio.AU["station"]) > GState.audio.live_radio.stations.size():
			GState.audio.set_station(0, false)
		toast("Rádio Radial 87.9 FM (Mirador - MA) restaurada")
		_render_radio())
	vbox.add_child(b_reset)

	var b_close := _make_btn("Voltar ao jogo", true)
	b_close.pressed.connect(func(): toggle_radio())
	vbox.add_child(b_close)

func _build_title_screen() -> void:
	_title_panel = Control.new()
	_title_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_title_panel)

	var art := MiradorTitleArt.new()
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title_panel.add_child(art)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title_panel.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(540, 0)
	vbox.add_theme_constant_override("separation", 12)
	center.add_child(vbox)

	var h1 := Label.new()
	h1.text = "MIRA\nDOR"
	h1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h1.add_theme_font_size_override("font_size", 84)
	h1.add_theme_color_override("font_color", Color("#fff3c4"))
	h1.add_theme_color_override("font_outline_color", Color("#3a0d4f"))
	h1.add_theme_color_override("font_shadow_color", Color("#c2185b"))
	h1.add_theme_constant_override("outline_size", 10)
	h1.add_theme_constant_override("shadow_offset_y", 6)
	vbox.add_child(h1)

	var sub := Label.new()
	sub.text = "MUNDO ABERTO 3D · MARANHÃO · 5 ATOS · 81 MISSÕES · 8 BICOS"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 15)
	sub.add_theme_color_override("font_color", Color.WHITE)
	sub.add_theme_color_override("font_outline_color", Color.BLACK)
	sub.add_theme_constant_override("outline_size", 4)
	vbox.add_child(sub)

	var btn_box := VBoxContainer.new()
	btn_box.custom_minimum_size = Vector2(320, 0)
	btn_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn_box.add_theme_constant_override("separation", 10)
	vbox.add_child(btn_box)

	_btn_continue = _make_btn("Continuar", true)
	btn_box.add_child(_btn_continue)
	_btn_new = _make_btn("Novo jogo", true)
	btn_box.add_child(_btn_new)

	var s1 := Label.new()
	s1.text = "WASD anda · Mouse gira câmera · V modo câmera · Botão Dir./C foca · E carro/lanche · L farol · H buzina · O rádio"
	s1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s1.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s1.add_theme_font_size_override("font_size", 12)
	s1.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	vbox.add_child(s1)

	var s2 := Label.new()
	s2.text = "Ruas: © colaboradores do OpenStreetMap · Prédios: Google Open Buildings (CC BY 4.0) via Overture Maps · Relevo: Tilezen/Mapzen (SRTM) · Animações: Mixamo (Adobe) e Universal Animation Library (Quaternius, CC0) · Modelos 3D: Meshy (CC BY 4.0)"
	s2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s2.add_theme_font_size_override("font_size", 11)
	s2.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	vbox.add_child(s2)

func setup_title(save_data: Variant) -> void:
	if save_data == null:
		_btn_continue.visible = false
		_btn_new.text = "Jogar"
	else:
		_btn_continue.visible = true
		_btn_continue.pressed.connect(func():
			GState.audio.init_audio()
			_title_panel.visible = false
			_play_root.visible = true
			GState.main.continue_game(save_data))
	_btn_new.pressed.connect(func():
		GState.audio.init_audio()
		_title_panel.visible = false
		_play_root.visible = true
		GState.main.new_game())

# ================== API PÚBLICA DE UI ==================
func set_objective(html: String) -> void:
	if html.is_empty():
		_objective_box.visible = false; return
	var bb: String = "[center]" + html.replace("<b>", "[b][color=#ffb02e]").replace("</b>", "[/color][/b]") + "[/center]"
	_objective_lbl.text = bb
	_objective_box.visible = true

func get_objective_bottom() -> float:
	if _objective_box != null and _objective_box.visible:
		return _objective_box.position.y + _objective_box.size.y + 22.0
	return 110.0

func big_msg(t: String, s: String = "", cls: String = "", dur: float = 2.5) -> void:
	_big_title.text = t
	_big_sub.text = s
	_big_title.add_theme_color_override("font_color", Color("#ff4040") if cls == "bad" else (Color("#ffd23f") if cls == "good" else COL_SUN))
	_big_box.visible = true
	_big_timer = dur

func toast(msg: String, dur: float = 2.6) -> void:
	_toast_lbl.text = msg
	_toast_box.visible = true
	_toast_timer = dur

func say(sp: Dictionary, txt: String) -> void:
	toast(str(sp["n"]) + ": " + txt, 3.8)

func show_zone(zname: String) -> void:
	_zone_lbl.text = zname
	_zone_lbl.visible = true
	_zone_timer = 2.6

func dialog(lines: Array, cb: Callable = Callable()) -> void:
	if lines.is_empty():
		if cb.is_valid(): cb.call()
		return
	_dlg_q = lines.duplicate()
	_dlg_cb = cb
	dialog_open = true
	GState.input_mgr.clear_held()
	next_line()

func next_line() -> void:
	if _dlg_q.is_empty():
		_dlg_box.visible = false; _dlg_area.visible = false; dialog_open = false
		var cb: Variant = _dlg_cb; _dlg_cb = null
		if cb is Callable and cb.is_valid(): cb.call()
		return
	var line: Variant = _dlg_q.pop_front()
	var who: Dictionary = line[0]; var txt: String = str(line[1])
	_dlg_av_panel.add_theme_stylebox_override("panel", _style_box(Color(str(who["c"])), Color(0, 0, 0, 0), 14, 0, 0))
	_dlg_av_lbl.text = str(who["l"])
	_dlg_who.text = str(who["n"])
	_dlg_txt.text = txt
	_dlg_box.visible = true; _dlg_area.visible = true
	_dlg_t = Time.get_ticks_msec()

func hide_hints() -> void:
	if _joy_hint != null: _joy_hint.visible = false
	if _look_hint != null: _look_hint.visible = false

func update_joy_visual(active: bool, ox: float = 0.0, oy: float = 0.0, dx: float = 0.0, dy: float = 0.0) -> void:
	if _joy_base == null: return
	_joy_base.visible = active
	if active:
		_joy_base.position = Vector2(ox - 64.0, oy - 64.0)
		_joy_knob.position = Vector2(35.0 + dx, 35.0 + dy)

func close_modals() -> void:
	for m in [_pause_modal, _shop_modal, _map_modal, _end_modal, _radio_modal]:
		if m != null: m.visible = false

func radio_is_open() -> bool:
	return _radio_modal != null and _radio_modal.visible

func toggle_radio() -> void:
	if GState.G["mode"] != "play": return
	if _radio_modal.visible:
		_radio_modal.visible = false; GState.G["paused"] = false; return
	GState.audio.init_audio()
	close_modals(); GState.G["paused"] = true; GState.input_mgr.clear_held()
	_radio_err.visible = false
	_render_radio()
	_radio_modal.visible = true
	GState.audio.sfx("click", 0.0, 0.0, 0.7)

func _render_radio() -> void:
	var lr: MiradorLiveRadio = GState.audio.live_radio
	if lr == null: return
	var cur: int = int(GState.audio.AU["station"])
	var rc: Variant = GState.audio.active_radio_car()
	var can_ctrl: bool = rc != null
	if not bool(GState.audio.AU["on"]):
		_radio_status.text = "Som do jogo está desligado (ative em Pausa → Som)"
	elif not can_ctrl:
		_radio_status.text = "A pé: entre em um veículo (ou saia de um carro de som) para controlar e ouvir o rádio"
	elif cur > 0:
		_radio_status.text = lr.status_text
	elif lr.stations.size() == 1:
		_radio_status.text = "Rádio desligado · Clique abaixo para sintonizar (tecla R liga/desliga)"
	else:
		_radio_status.text = "Rádio desligado · Escolha uma das %d estações (tecla R troca rápido)" % lr.stations.size()
	if _radio_car_out_btn != null:
		_radio_car_out_btn.text = "Som fora (carro de som · K): " + ("ligado" if bool(GState.audio.AU.get("keepCarRadio", true)) else "desligado")
	if _radio_trucks_btn != null:
		_radio_trucks_btn.text = "Som dos carros de som: " + ("ligado" if bool(GState.audio.AU.get("soundTrucks", true)) else "desligado")
	_clear_box(_radio_list)
	for i in range(lr.stations.size()):
		var idx: int = i + 1
		var s: Dictionary = lr.stations[i]
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		var is_on: bool = can_ctrl and cur == idx
		var lbl: String = ("▶ " if is_on else "") + str(idx) + ". " + str(s["name"]) + " · " + str(s["genre"])
		var b := _make_btn(lbl, is_on, 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			GState.audio.init_audio()
			if not GState.audio.can_control_radio():
				toast("Entre em um veículo (ou saia de um carro de som) para tocar o rádio", 2.5)
				_render_radio()
				return
			GState.audio.set_station(idx, true)
			_render_radio())
		hb.add_child(b)
		if bool(s.get("custom", false)):
			var bd := _make_btn("✕", false, 10, Color("#ff6b6b"))
			bd.custom_minimum_size = Vector2(40, 44)
			bd.pressed.connect(func():
				lr.remove_station(idx)
				GState.audio.AU["station"] = lr.current_index
				_render_radio())
			hb.add_child(bd)
		_radio_list.add_child(hb)

func map_is_open() -> bool:
	return _map_modal != null and _map_modal.visible

func _populate_map_legend() -> void:
	if _map_poi_list == null or full_map == null: return
	if _map_district_list != null:
		_clear_box(_map_district_list)
		for d in MiradorWorld.DISTRICTS:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 4)
			var dcol := Color(str(d["color"]))
			var d_ref: Dictionary = d
			var b_view := _make_btn("●  " + str(d["name"]), false, 9, dcol)
			b_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b_view.custom_minimum_size = Vector2(0, 30)
			b_view.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b_view.add_theme_font_size_override("font_size", 12)
			b_view.pressed.connect(func(): full_map.focus_district(d_ref))
			row.add_child(b_view)
			var b_go := _make_btn("GPS", false, 9, Color("#c77dff"))
			b_go.custom_minimum_size = Vector2(46, 30)
			b_go.add_theme_font_size_override("font_size", 11)
			b_go.pressed.connect(func(): full_map.route_to_district(d_ref))
			row.add_child(b_go)
			_map_district_list.add_child(row)
	# Lista completa das máquinas / carrinhos de comida no mapa
	if _map_food_list != null:
		_clear_box(_map_food_list)
		var vms: Array = GState.G.get("vending", [])
		if not vms.is_empty():
			var pl: Dictionary = GState.G["player"]
			var f: Dictionary = pl["car"] if pl["car"] != null else pl
			var best_v: Dictionary = vms[0]; var bd: float = 1e15
			for vm in vms:
				var d: float = GMath.dist2(float(f["x"]), float(f["y"]), float(vm["x"]), float(vm["y"]))
				if d < bd: bd = d; best_v = vm
			var bv := _make_btn("[L]  Mais próxima (" + GState.world.district_name_at(float(best_v["x"]), float(best_v["y"])) + ")", false, 9, Color("#ff922b"))
			bv.custom_minimum_size = Vector2(0, 32)
			bv.alignment = HORIZONTAL_ALIGNMENT_LEFT
			bv.add_theme_font_size_override("font_size", 12)
			var vx0: float = float(best_v["x"]); var vy0: float = float(best_v["y"]); var vn0: String = str(best_v["name"])
			bv.pressed.connect(func(): full_map.focus_and_route(vx0, vy0, vn0))
			_map_food_list.add_child(bv)
			for vm in vms:
				var vx: float = float(vm["x"]); var vy: float = float(vm["y"])
				var vnm: String = str(vm.get("name", "Carrinho de Lanche"))
				var vdist: String = GState.world.district_name_at(vx, vy)
				var short_nm: String = vnm.replace("Carrinho de Lanche (", "").rstrip(")")
				var bvm := _make_btn("[L]  " + short_nm + " · " + vdist, false, 9, Color("#ff922b"))
				bvm.custom_minimum_size = Vector2(0, 30)
				bvm.alignment = HORIZONTAL_ALIGNMENT_LEFT
				bvm.add_theme_font_size_override("font_size", 11)
				bvm.pressed.connect(func(): full_map.focus_and_route(vx, vy, vnm))
				_map_food_list.add_child(bvm)
	_clear_box(_map_poi_list)
	var seen: Dictionary = {}
	for poi in full_map.get_city_pois():
		var k: String = str(poi["key"])
		if k == "vending": continue
		var nm: String = str(poi["name"])
		if seen.has(nm): continue
		seen[nm] = true
		var b := _make_btn("[" + str(poi["letter"]) + "]  " + nm, false, 9, Color(str(poi["color"])))
		b.custom_minimum_size = Vector2(0, 32)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 12)
		var px: float = float(poi["x"]); var py: float = float(poi["y"])
		b.pressed.connect(func(): full_map.focus_and_route(px, py, nm))
		_map_poi_list.add_child(b)

func toggle_map() -> void:
	if GState.G["mode"] != "play": return
	if _map_modal.visible:
		_map_modal.visible = false; GState.G["paused"] = false; return
	close_modals(); GState.G["paused"] = true; GState.input_mgr.clear_held()
	_populate_map_legend()
	_map_modal.visible = true
	hud.gps_t = 0.0; hud.update_gps(1.0)
	full_map.focus_player()

func _select_pause_tab(tab: String) -> void:
	_p_active_tab = tab
	for k in _p_tab_btns.keys():
		var b: Button = _p_tab_btns[k]
		var on: bool = k == tab
		var bg: Color = COL_SUN if on else Color(1, 1, 1, 0.08)
		var bc: Color = Color.WHITE if on else Color(1, 1, 1, 0.22)
		b.add_theme_stylebox_override("normal", _style_box(bg, bc, 10, 2, 8))
		b.add_theme_stylebox_override("hover", _style_box(bg.lightened(0.12), bc, 10, 2, 8))
		b.add_theme_color_override("font_color", Color("#1a0f00") if on else Color.WHITE)
		b.add_theme_color_override("font_hover_color", Color("#1a0f00") if on else Color.WHITE)
	_p_cfg_box.visible = tab == "cfg"
	_p_extra.visible = tab != "cfg"
	if tab == "help": _show_help()
	elif tab == "prog": _show_progress()
	elif tab == "stats": _show_stats()

func _aim_labels() -> void:
	_p_aim.text = "Ajuda na mira: " + str(MiradorAim.LABELS[GState.aim.level])
	_p_num.text = "Números de dano: " + ("ligados" if GState.aim.numbers else "desligados")

func toggle_pause() -> void:
	if GState.G["mode"] != "play": return
	if _pause_modal.visible:
		_pause_modal.visible = false; GState.G["paused"] = false; return
	close_modals(); GState.G["paused"] = true; GState.input_mgr.clear_held()
	var P: Dictionary = GState.jobs.progress_data()
	_pause_info.text = "História %d/%d · %.1f%% · %s" % [P["mainD"], P["mainN"], P["pct"] * 100.0, GMath.fmt_money(GState.G["money"])]
	_p_job.visible = GState.missions.M != null and GState.missions.M["def"].has("job")
	_p_sound.text = "Som: " + ("ligado" if GState.audio.AU["on"] else "desligado")
	_p_truck_sound.text = "Som dos carros de som: " + ("ligado" if bool(GState.audio.AU.get("soundTrucks", true)) else "desligado")
	_p_gfx.text = GState.renderer.gfx_label(); _aim_labels()
	_p_cam.text = "Câmera (V): " + GState.renderer.cam_mode_label()
	_p_new.text = "Novo jogo (apagar progresso)"; _new_confirm = false
	_select_pause_tab("cfg")
	_pause_modal.visible = true

func open_shop() -> void:
	close_modals()
	GState.G["paused"] = true; GState.input_mgr.clear_held()
	_render_shop()
	_shop_modal.visible = true
	GState.audio.sfx("click", 0.0, 0.0, 1.0)

func _render_shop() -> void:
	var G: Dictionary = GState.G; var pl: Dictionary = G["player"]
	_shop_sub.text = "Seu dinheiro: " + GMath.fmt_money(G["money"])
	_clear_box(_shop_list)
	for it in GState.missions.SHOP:
		var locked: bool = it.has("unlock") and int(G["missionIdx"]) < int(it["unlock"])
		var no_need: bool = it.has("need") and not pl["ammo"].has(it["need"])
		var lbl: String = (str(it["label"]) + " — libera na missão " + str(int(it["unlock"]) + 1)) if locked else ((str(it["label"]) + " — precisa da arma") if no_need else str(it["label"]))
		var b := _make_btn(lbl + "   " + GMath.fmt_money(it["price"]))
		b.disabled = locked or no_need or float(G["money"]) < float(it["price"])
		b.pressed.connect(func():
			if float(G["money"]) < float(it["price"]): return
			G["money"] -= float(it["price"])
			it["act"].call()
			GState.audio.sfx("cash", 0.0, 0.0, 1.0)
			GState.save_mgr.save_game()
			_render_shop())
		_shop_list.add_child(b)

func show_ending() -> void:
	close_modals(); GState.G["paused"] = true; GState.input_mgr.clear_held()
	_clear_box(_end_stats)
	var s: Dictionary = GState.G["stats"]
	var rows: Array = [
		["Tempo de jogo", str(int(floor(float(s["play"]) / 60.0))) + " min"],
		["Carros roubados", str(int(s["stolen"]))],
		["Carros explodidos", str(int(s["boom"]))],
		["Pequis dourados", str(GState.G["shells"].size()) + "/" + str(GState.collectibles.SHELLS.size())],
		["Dinheiro", GMath.fmt_money(GState.G["money"])],
	]
	for r in rows: _add_stat_row(_end_stats, r[0], r[1])
	_end_modal.visible = true
	GState.audio.sfx("mission", 0.0, 0.0, 1.0)

func _show_progress() -> void:
	_clear_box(_p_extra)
	var P: Dictionary = GState.jobs.progress_data()
	var rows: Array = [
		["Progresso geral", "%.2f%%" % (P["pct"] * 100.0)],
		["História (5 atos)", "%d/%d" % [P["mainD"], P["mainN"]]],
		["Missões secundárias", "%d/%d" % [P["sideD"], P["sideN"]]],
		["Territórios", "%d/%d" % [P["turfD"], P["turfN"]]],
		["Pequis dourados", "%d/%d" % [GState.G["shells"].size(), GState.collectibles.SHELLS.size()]],
		["Fitas do Seu Raimundo", "%d/%d" % [GState.G["tapes"].size(), GState.jobs.TAPES.size()]],
	]
	for c in P["car"]:
		var st: String = ("Nível %d/100 (%d/%d)" % [c["rank"], c["jobs"], GState.jobs.JOBS_PER_CAREER]) if c["open"] else "bloqueado"
		rows.append(["Bico · " + str(c["name"]), st])
	rows.append(["Estimativa p/ 100%", GState.jobs.fmt_hours(P["hoursLeft"])])
	for r in rows: _add_stat_row(_p_extra, r[0], r[1])

func _show_help() -> void:
	_clear_box(_p_extra)
	var sec1 := Label.new(); sec1.text = "CONTROLES · MOUSE + TECLADO"
	sec1.add_theme_font_size_override("font_size", 13); sec1.add_theme_color_override("font_color", COL_SEA)
	_p_extra.add_child(sec1)
	var binds: Array = [
		["W A S D / Setas", "Andar a pé ou acelerar, frear/ré e esterçar veículos."],
		["Mover Mouse", "Gira a câmera livremente em 360° (sem precisar clicar). Roda do mouse ajusta o zoom."],
		["Shift", "A pé: correr rápido (consome a barra de fôlego). No carro: freio de mão / derrapar."],
		["Clique Esq. / Espaço", "Atirar ou socar (dentro do carro atira pela janela)."],
		["Botão Direito", "Segure com arma a pé para MIRAR (sobre o ombro / luneta). Sem arma ou no carro, foca a câmera."],
		["Scroll / Z", "Mirando: ajusta o ZOOM da mira (Fuzil, Sniper 4x/8x/12x e RPG). Fora da mira: zoom da câmera."],
		["E / F / Enter", "Entrar ou sair de veículos · Comprar lanche no Carrinho de Lanche (R$ 15 → +45 vida e fôlego)."],
		["L", "Ligar ou desligar o farol dianteiro do carro."],
		["H", "Buzinar (pedestres à frente abrem caminho)."],
		["G", "Acalmar cachorros caramelo por perto (a pé ou na moto) para pararem de latir."],
		["K", "No carro de som: manter ou desligar o rádio tocando fora ao sair."],
		["V", "Alternar modo de câmera (Terceira Pessoa · Distante · Próxima/Capô · Aérea)."],
		["C / Tab", "Focar a câmera em um NPC ou objeto próximo (Tab troca de alvo, C solta)."],
		["Q", "Trocar de arma equipada."],
		["R / O", "R liga/troca a rádio · O abre a Rádio ao Vivo (Rádio Radial 87.9 FM + RadioTrucker .sii)."],
		["M", "Abrir o mapa completo de Mirador e clicar para marcar rota GPS."],
		["Alt", "Liberar ou recapturar o cursor do mouse para clicar nos botões da tela."],
		["P / Esc", "Abrir ou fechar este menu de pausa."],
	]
	for b in binds:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		var key_box := PanelContainer.new()
		key_box.custom_minimum_size = Vector2(148, 28)
		key_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		key_box.add_theme_stylebox_override("panel", _style_box(Color(1, 0.69, 0.18, 0.16), COL_SUN, 8, 1, 6))
		var kl := Label.new(); kl.text = b[0]; kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		kl.add_theme_font_size_override("font_size", 11); kl.add_theme_color_override("font_color", COL_SUN)
		key_box.add_child(kl)
		var dl := Label.new(); dl.text = b[1]; dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.add_theme_font_size_override("font_size", 12); dl.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
		hb.add_child(key_box); hb.add_child(dl)
		_p_extra.add_child(hb)

	var sec2 := Label.new(); sec2.text = "DICAS DA CIDADE"
	sec2.add_theme_font_size_override("font_size", 13); sec2.add_theme_color_override("font_color", COL_SEA)
	_p_extra.add_child(sec2)
	var tips: Array = [
		["Carrinhos de Lanche (L)", "Espalhados perto de casa, hospital, delegacia, oficinas e praças. Por R$ 15 você recupera +45 de vida e enche o fôlego."],
		["Mirar na cabeça", "Segure o botão direito: a mira encosta no peito do inimigo. Puxe o mouse para cima para soltar e subir até a cabeça, que causa muito mais dano. A ajuda na mira muda em Configurações."],
		["Fôlego", "A barra verde-água abaixo da vida esgota ao correr com Shift. Se zerar, descanse um pouco ou ande devagar para recuperar."],
		["História e Bicos", "Letras grandes no mapa são missões da história (5 atos). Letras menores são bicos com 100 níveis cada."],
		["Polícia (Estrelas)", "Fique fora da visão das viaturas até as estrelas sumirem ou passe na Pintura (P) para limpar o nível de procurado."],
	]
	for r in tips:
		var vb := VBoxContainer.new()
		var a := Label.new(); a.text = r[0]; a.add_theme_font_size_override("font_size", 12); a.add_theme_color_override("font_color", COL_SUN)
		var d := Label.new(); d.text = r[1]; d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; d.add_theme_font_size_override("font_size", 12); d.add_theme_color_override("font_color", Color(1, 1, 1, 0.82))
		vb.add_child(a); vb.add_child(d); _p_extra.add_child(vb)

func _show_stats() -> void:
	_clear_box(_p_extra)
	var s: Dictionary = GState.G["stats"]
	var done_cnt: int = 0
	for q in GState.missions.QUESTS:
		if GState.G["done"].has(q["id"]): done_cnt += 1
	var rows: Array = [
		["Missões concluídas", "%d/%d" % [done_cnt, GState.missions.QUESTS.size()]],
		["Pequis dourados", "%d/%d" % [GState.G["shells"].size(), GState.collectibles.SHELLS.size()]],
		["Carros roubados", str(int(s["stolen"]))],
		["Carros explodidos", str(int(s["boom"]))],
		["Inimigos derrubados", str(int(s["kills"]))],
		["Distância dirigida", "%.1f km" % (float(s["dist"]) / 10000.0)],
		["Tempo de jogo", "%d min" % int(floor(float(s["play"]) / 60.0))],
	]
	for r in rows: _add_stat_row(_p_extra, r[0], r[1])

func _add_stat_row(parent: Control, k: String, v: String) -> void:
	var hb := HBoxContainer.new()
	var lk := Label.new(); lk.text = k; lk.size_flags_horizontal = Control.SIZE_EXPAND_FILL; lk.add_theme_font_size_override("font_size", 13)
	var lv := Label.new(); lv.text = v; lv.add_theme_font_size_override("font_size", 13); lv.add_theme_color_override("font_color", Color("#7dffa1"))
	hb.add_child(lk); hb.add_child(lv)
	parent.add_child(hb)

func _clear_box(c: Node) -> void:
	for ch in c.get_children(): ch.queue_free()

func update_ui(dt: float) -> void:
	if _big_timer > 0.0:
		_big_timer -= dt
		if _big_timer <= 0.0: _big_box.visible = false
	if _toast_timer > 0.0:
		_toast_timer -= dt
		if _toast_timer <= 0.0: _toast_box.visible = false
	if _zone_timer > 0.0:
		_zone_timer -= dt
		if _zone_timer <= 0.0: _zone_lbl.visible = false
	if _radio_modal != null and _radio_modal.visible and GState.audio.live_radio != null:
		var cur: int = int(GState.audio.AU["station"])
		if cur > 0 and GState.audio.can_control_radio():
			_radio_status.text = GState.audio.live_radio.status_text
	if hud != null:
		hud.tick_fx(dt)
		hud.queue_redraw()
	_update_buttons()

func _key(t: String, k: String) -> String:
	return t if OS.has_feature("mobile") else t + "\n[" + k + "]"

func _update_buttons() -> void:
	var pl: Variant = GState.G["player"]
	if pl == null: return
	var in_car: bool = pl["car"] != null
	var st: String = str(in_car) + "|" + str(pl["weapon"])
	if st == _last_btn_state: return
	_last_btn_state = st
	_btn_enter.text = _key("SAIR" if in_car else "ENTRAR", "E")
	_btn_alt.text = _key("FREIO" if in_car else "CORRER", "Shift")
	_btn_radio.visible = GState.audio.can_control_radio()
	_btn_fire.text = _key("SOCAR" if (pl["weapon"] == "fists" and not in_car) else "ATIRAR", "Clique")
	_btn_radio.text = _key("RÁDIO", "R")
	var wnames: Dictionary = {"fists": "PUNHO", "pistol": "PISTOLA", "smg": "SMG", "shotgun": "ESCOPETA", "rifle": "FUZIL", "sniper": "PRECISÃO", "rpg": "RPG"}
	_btn_weap.text = _key(str(wnames.get(pl["weapon"], "ARMA")), "Q")
