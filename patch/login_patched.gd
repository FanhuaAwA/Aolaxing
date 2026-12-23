extends Node2D








const IDENTITY_SAVE_PATH: = "user://aola_login_identity.json"
const IDENTITY_VERSION: = 1
const DEVICE_NAMESPACE: = "AOLA-DUODUO-DEVICE-V1"



const PASSWORD_KEY_A: = "AOLA-LOGIN-"
const PASSWORD_KEY_B: = "2026-OFFLINE-"
const PASSWORD_KEY_C: = "DUODUO-V1"


const LOGIN_SUCCESS_SCENE: = "res://地图/主题公园.tscn"



const LOCKED_PET_NAMES: Array[String] = ["盘古", "哈迪斯", "自由之神", "圣羽女皇", "日月战武神", "圣修暗凯帝", "冥夜君狼王", "轩辕", "神农", "女娲", "伏羲", "宙斯", "东皇太一"]





@export var editor_test_device_id: String = ""

@onready var begin_button: TextureButton = $BeginButton
@onready var login_panel: Control = $Control
@onready var duoduo_label: Label = $Control / 多多号
@onready var password_edit: LineEdit = $Control / 输入宠物名称
@onready var forgot_button: TextureButton = $Control / 忘记账号
@onready var login_button: TextureButton = $Control / 登录
@onready var message_label: Label = get_node_or_null("Control/登录提示") as Label
@onready var delete_button: TextureButton = $DeleteButton
@onready var delete_panel: Control = $Control2
@onready var delete_exit_button: TextureButton = $Control2 / ExitButton
@onready var delete_sure_button: TextureButton = $Control2 / SureButton

var _delete_save_busy: bool = false
var _delete_result_dialog: AcceptDialog = null

var saved_duoduo_id: String = ""
var saved_device_hash: String = ""
var saved_authorized: bool = false

var identity_loaded: bool = false
var identity_error: String = ""

var saved_password_salt: String = ""
var saved_password_hash: String = ""

var register_button: Button = null
var _reg_overlay: Control = null
var _reg_id_edit: LineEdit = null
var _reg_pw_edit: LineEdit = null
var _reg_pw2_edit: LineEdit = null
var _reg_msg: Label = null


var _account_locked: bool = false


func _ready() -> void :
	_ensure_message_label()
	_build_register_ui()


	password_edit.secret = false
	password_edit.max_length = 16
	password_edit.placeholder_text = "请输入密码"


	password_edit.caret_blink = true
	password_edit.caret_blink_interval = 0.5

	begin_button.pressed.connect(_on_begin_pressed)
	forgot_button.pressed.connect(_on_forgot_pressed)
	login_button.pressed.connect(_on_login_pressed)
	password_edit.text_submitted.connect(_on_password_submitted)
	delete_panel.hide()
	delete_button.pressed.connect(_on_delete_pressed)
	delete_exit_button.pressed.connect(_on_delete_exit_pressed)
	delete_sure_button.pressed.connect(_on_delete_sure_pressed)

	var delete_caption: = delete_button.get_node_or_null("label") as Control
	if delete_caption != null:
		delete_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE


	_load_identity_only()

	if identity_loaded:
		duoduo_label.text = saved_duoduo_id
	else:
		duoduo_label.text = "----------"

	message_label.text = ""





func _ensure_message_label() -> void :

	if message_label != null:
		return

	message_label = Label.new()
	message_label.name = "登录提示"
	message_label.position = Vector2(480, 393)
	message_label.size = Vector2(300, 45)
	message_label.add_theme_color_override(
		"font_color", 
		Color.BLACK
	)
	message_label.add_theme_font_size_override(
		"font_size", 
		15
	)
	message_label.autowrap_mode = (
		TextServer.AUTOWRAP_WORD_SMART
	)

	login_panel.add_child(message_label)


func _on_begin_pressed() -> void :
	if delete_panel.visible or _delete_save_busy:
		return
	login_panel.visible = true
	message_label.text = ""

	if identity_loaded:
		duoduo_label.text = saved_duoduo_id
	else:
		duoduo_label.text = "----------"

	password_edit.grab_focus()


func _on_forgot_pressed() -> void :


	if identity_loaded:
		duoduo_label.text = saved_duoduo_id

		if saved_authorized:
			_show_message("这是本机已绑定的多多号")
		else:
			_show_message(
				"这是本机多多号，可点击“注册账号”自行设置密码"
			)
		return



	if FileAccess.file_exists(IDENTITY_SAVE_PATH):
		_show_message(
			identity_error
			if not identity_error.is_empty()
			else "登录身份异常，请联系管理员"
		)
		return



	var result: bool = _create_first_identity()

	if not result:
		_show_message(
			identity_error
			if not identity_error.is_empty()
			else "多多号生成失败"
		)
		return

	duoduo_label.text = saved_duoduo_id

	_show_message(
		"多多号已生成，可点击“注册账号”自行设置密码"
	)

	password_edit.grab_focus()


func _on_password_submitted(
	_new_text: String
) -> void :
	_on_login_pressed()






func _on_login_pressed() -> void :
	if delete_panel.visible or _delete_save_busy:
		return
	if not identity_loaded:
		if FileAccess.file_exists(
			IDENTITY_SAVE_PATH
		):
			_show_message(
				identity_error
				if not identity_error.is_empty()
				else "登录身份异常"
			)
		else:
			_show_message(
				"请先点击“注册账号”自行注册，或点击“忘记账号”生成多多号"
			)
		return


	var current_hash: = (
		_get_current_device_hash()
	)

	if current_hash.is_empty():
		_show_message("无法读取当前设备信息")
		return

	if current_hash != saved_device_hash:
		_show_message(
			"当前设备不是该多多号绑定的设备"
		)
		return




	if saved_authorized:
		_show_message("设备验证通过")
		_enter_game()
		return


	var password: = (
		password_edit.text.strip_edges()
	)

	if password.is_empty():
		_show_message("请输入密码")
		password_edit.grab_focus()
		return

	var password_ok: bool = false
	if not saved_password_hash.is_empty():
		password_ok = _verify_local_password(saved_duoduo_id, password)
	else:
		password_ok = password == _calculate_password(saved_duoduo_id)

	if not password_ok:
		password_edit.clear()
		password_edit.grab_focus()
		_show_message("密码错误")
		return


	if not _save_authorized_state(true):
		_show_message(
			"登录成功，但登录状态保存失败"
		)
		return

	saved_authorized = true

	_show_message("登录成功")

	_enter_game()






func _on_delete_pressed() -> void :
	if not _delete_save_busy:
		delete_panel.show()


func _on_delete_exit_pressed() -> void :
	if not _delete_save_busy:
		delete_panel.hide()


func _on_delete_sure_pressed() -> void :
	if _delete_save_busy:
		return
	_delete_save_busy = true
	delete_sure_button.disabled = true
	delete_exit_button.disabled = true

	var inventory: Node = get_node_or_null("/root/PlayerInventory")
	var success: bool = false
	var result_message: String = "PlayerInventory未就绪，当前存档未修改。"
	if inventory != null and inventory.has_method("reset_player_save_to_default"):
		success = bool(inventory.call("reset_player_save_to_default"))
		if success:
			result_message = "存档已恢复为初始存档，可以直接登录游戏。"
		else:
			result_message = str(inventory.call("get_player_save_error"))
	elif inventory != null:
		result_message = "请同时更新player_inventory.gd，当前存档未修改。"

	_delete_save_busy = false
	delete_sure_button.disabled = false
	delete_exit_button.disabled = false
	if success:
		delete_panel.hide()
	_show_delete_result(result_message)


func _show_delete_result(text: String) -> void :
	if _delete_result_dialog == null:
		_delete_result_dialog = AcceptDialog.new()
		_delete_result_dialog.title = "存档提示"
		_delete_result_dialog.ok_button_text = "确定"
		_delete_result_dialog.dialog_autowrap = true
		var result_theme: = Theme.new()
		var caption: = get_node_or_null("Control2/rule2") as Label
		if caption != null:
			result_theme.default_font = caption.get_theme_font("font")
		result_theme.default_font_size = 20
		_delete_result_dialog.theme = result_theme
		add_child(_delete_result_dialog)
	_delete_result_dialog.dialog_text = text
	_delete_result_dialog.popup_centered(Vector2i(560, 180))






func _enter_game() -> void :

	var save_inventory: = get_node_or_null("/root/PlayerInventory")
	if save_inventory == null or not save_inventory.has_method("can_enter_game_with_player_save"):
		_show_message("存档系统未就绪，请联系管理员。")
		return
	if not bool(save_inventory.call("can_enter_game_with_player_save")):
		_show_message("存档读取异常，请联系管理员。")
		push_warning("[SAVE_GUARD_V2][LOGIN_BLOCKED] " + str(save_inventory.call("get_player_save_error")))
		return

	if _account_locked or _has_unreleased_king_equipment() or _has_unreleased_pets(save_inventory):
		_lock_account_on_login()
		return

	if not ResourceLoader.exists(
		LOGIN_SUCCESS_SCENE
	):
		_show_message(
			"找不到主题公园场景"
		)
		push_error(
			"登录：找不到场景："
			+ LOGIN_SUCCESS_SCENE
		)
		return




	if (
		SceneRouter == null
		or not SceneRouter.has_method(
			"open_root_scene"
		)
	):
		_show_message(
			"SceneRouter初始化异常"
		)
		push_error(
			"登录：SceneRouter缺少"
			+ " open_root_scene 方法"
		)
		return

	SceneRouter.open_root_scene(
		LOGIN_SUCCESS_SCENE
	)






func _load_identity_only() -> void :
	identity_loaded = false
	identity_error = ""

	saved_duoduo_id = ""
	saved_device_hash = ""
	saved_authorized = false
	saved_password_salt = ""
	saved_password_hash = ""

	if not FileAccess.file_exists(
		IDENTITY_SAVE_PATH
	):
		return

	var file: = FileAccess.open(
		IDENTITY_SAVE_PATH, 
		FileAccess.READ
	)

	if file == null:
		identity_error = (
			"登录身份存档读取失败"
		)
		return

	var json_text: = file.get_as_text()
	file.close()

	var parsed = JSON.parse_string(
		json_text
	)

	if not (parsed is Dictionary):
		identity_error = (
			"登录身份存档格式错误"
		)
		return

	var version: = int(
		parsed.get(
			"version", 
			0
		)
	)

	var account: = str(
		parsed.get(
			"duoduo_id", 
			""
		)
	)

	var device_hash: = str(
		parsed.get(
			"device_hash", 
			""
		)
	)




	var authorized: = bool(
		parsed.get(
			"authorized", 
			false
		)
	)

	var password_salt: = str(
		parsed.get(
			"password_salt", 
			""
		)
	)

	var password_hash: = str(
		parsed.get(
			"password_hash", 
			""
		)
	)

	if version != IDENTITY_VERSION:
		identity_error = (
			"登录身份版本不匹配"
		)
		return

	if not _is_valid_duoduo_id(
		account
	):
		identity_error = (
			"保存的多多号无效"
		)
		return

	if device_hash.length() != 64:
		identity_error = (
			"保存的设备绑定信息无效"
		)
		return

	saved_duoduo_id = account
	saved_device_hash = device_hash
	saved_authorized = authorized
	saved_password_salt = password_salt
	saved_password_hash = password_hash

	identity_loaded = true


func _create_first_identity() -> bool:

	if FileAccess.file_exists(
		IDENTITY_SAVE_PATH
	):
		identity_error = (
			"本机已经存在登录身份，"
			+ "禁止重新生成"
		)
		return false

	var current_hash: = (
		_get_current_device_hash()
	)

	if current_hash.is_empty():
		identity_error = (
			"无法读取系统设备信息"
		)
		return false

	var account: = (
		_make_10_digit_duoduo_id(
			current_hash
		)
	)

	if not _is_valid_duoduo_id(
		account
	):
		identity_error = (
			"多多号计算失败"
		)
		return false



	var data: = {
		"version": IDENTITY_VERSION, 
		"duoduo_id": account, 
		"device_hash": current_hash, 
		"authorized": false
	}

	if not _write_identity_data(data):
		identity_error = (
			"登录身份存档写入失败"
		)
		return false

	saved_duoduo_id = account
	saved_device_hash = current_hash
	saved_authorized = false
	saved_password_salt = ""
	saved_password_hash = ""

	identity_loaded = true
	identity_error = ""

	return true






func _save_authorized_state(
	authorized: bool
) -> bool:
	if not identity_loaded:
		return false

	if saved_duoduo_id.is_empty():
		return false

	if saved_device_hash.is_empty():
		return false

	var data: = {
		"version": IDENTITY_VERSION, 
		"duoduo_id": saved_duoduo_id, 
		"device_hash": saved_device_hash, 
		"authorized": authorized
	}

	if not saved_password_hash.is_empty():
		data["password_salt"] = saved_password_salt
		data["password_hash"] = saved_password_hash
		data["registered_locally"] = true

	return _write_identity_data(data)


func _write_identity_data(
	data: Dictionary
) -> bool:
	var file: = FileAccess.open(
		IDENTITY_SAVE_PATH, 
		FileAccess.WRITE
	)

	if file == null:
		return false

	file.store_string(
		JSON.stringify(
			data
		)
	)

	file.flush()
	file.close()

	return true






func _get_raw_device_id() -> String:


	if (
		OS.has_feature("editor")
		and not editor_test_device_id
			.strip_edges()
			.is_empty()
	):
		return (
			"EDITOR_TEST:"
			+ editor_test_device_id
				.strip_edges()
		)

	return (
		OS.get_unique_id()
		.strip_edges()
	)


func _get_current_device_hash() -> String:
	var raw_id: = _get_raw_device_id()

	if raw_id.is_empty():
		return ""

	var source: = (
		DEVICE_NAMESPACE
		+ ":"
		+ OS.get_name()
		+ ":"
		+ raw_id
	)

	return source.sha256_text()


func _make_10_digit_duoduo_id(
	device_hash: String
) -> String:



	var source_number: = (
		device_hash
		.substr(0, 15)
		.hex_to_int()
	)

	var number: = (
		source_number
		%9000000000
	) + 1000000000

	return str(number)


func _is_valid_duoduo_id(
	value: String
) -> bool:
	return (
		value.length() == 10
		and value.is_valid_int()
		and not value.begins_with("0")
	)







func _calculate_password(
	duoduo_id: String
) -> String:
	var secret: = (
		PASSWORD_KEY_A
		+ PASSWORD_KEY_B
		+ PASSWORD_KEY_C
	)

	var digest: = (
		secret
		+ ":"
		+ duoduo_id
		+ ":AOLA"
	).sha256_text()

	var source_number: = (
		digest
		.substr(0, 15)
		.hex_to_int()
	)

	var number: = (
		source_number
		%90000000
	) + 10000000

	return str(number)






func _show_message(
	text: String
) -> void :
	if message_label != null:
		message_label.text = text
	else:
		print(
			"[登录提示] ", 
			text
		)






func _has_unreleased_king_equipment() -> bool:
	var inventory: = get_node_or_null("/root/PlayerInventory")
	if inventory == null:
		return false


	var king_names: Dictionary = {}
	for definition: Dictionary in EquipmentDatabase.get_equipment_by_color(EquipmentDatabase.COLOR_KING):
		var equipment_name: String = str(definition.get("name", ""))
		if not equipment_name.is_empty():
			king_names[equipment_name] = true
	if king_names.is_empty():
		return false


	var bag: Dictionary = inventory.call("get_unequipped_equipment")
	for equipment_name: Variant in bag:
		if king_names.has(str(equipment_name).strip_edges()) and int(bag[equipment_name]) > 0:
			return true


	var backpack_value: Variant = inventory.get("pet_backpack")
	if backpack_value is Array:
		for pet: Variant in backpack_value:
			if pet is PetInstanceData:
				if _has_king_equipped(pet.equipped_equipment, king_names):
					return true



	var owned_value: Variant = inventory.get("_owned_pet_paths")
	var states_value: Variant = inventory.get("_player_pet_states")
	if owned_value is Dictionary and states_value is Dictionary:
		var owned: Dictionary = owned_value as Dictionary
		var states: Dictionary = states_value as Dictionary
		for pet_path: Variant in owned:
			var state_value: Variant = states.get("path:" + str(pet_path).strip_edges(), null)
			if state_value is Dictionary:
				var state: Dictionary = state_value as Dictionary
				if _has_king_equipped(state.get("equipped_equipment", null), king_names):
					return true

	return false


func _has_king_equipped(equipped_value: Variant, king_names: Dictionary) -> bool:
	if not equipped_value is Dictionary:
		return false
	var equipped: Dictionary = equipped_value as Dictionary
	for name_value: Variant in equipped.values():
		if name_value is String or name_value is StringName:
			if king_names.has(str(name_value).strip_edges()):
				return true
	return false




func _has_unreleased_pets(inventory: Node) -> bool:
	if LOCKED_PET_NAMES.is_empty() or inventory == null:
		return false


	var checked_paths: Dictionary = {}

	var species_names_by_path: Dictionary = {}
	var backpack_value: Variant = inventory.get("pet_backpack")
	if backpack_value is Array:
		for pet: Variant in backpack_value:
			if not pet is PetInstanceData:
				continue
			var loaded_pet: = pet as PetInstanceData
			if loaded_pet.species == null:
				continue
			var species_name: String = loaded_pet.species.species_name.strip_edges()
			if LOCKED_PET_NAMES.has(species_name):
				return true
			var loaded_path: String = loaded_pet.resource_path.strip_edges()
			if not loaded_path.is_empty():
				checked_paths[loaded_path] = true
			var species_path: String = loaded_pet.species.resource_path.strip_edges()
			if not species_path.is_empty():
				species_names_by_path[species_path] = species_name


	var owned_value: Variant = inventory.get("_owned_pet_paths")
	if not owned_value is Dictionary:
		return false
	var owned: Dictionary = owned_value as Dictionary
	var states_value: Variant = inventory.get("_player_pet_states")
	var states: Dictionary = {}
	if states_value is Dictionary:
		states = states_value as Dictionary

	for path_value: Variant in owned:
		var pet_path: String = str(path_value).strip_edges()
		if pet_path.is_empty() or checked_paths.has(pet_path):
			continue


		var state_value: Variant = states.get("path:" + pet_path, null)
		if state_value is Dictionary:
			var state: Dictionary = state_value as Dictionary
			var saved_species_path: String = str(state.get("species_path", "")).strip_edges()
			if not saved_species_path.is_empty():
				var saved_name: Variant = _read_lock_species_name(saved_species_path, species_names_by_path)
				if saved_name is String:
					if LOCKED_PET_NAMES.has(saved_name):
						return true

					continue


		if not ResourceLoader.exists(pet_path):
			continue
		var original_pet: = ResourceLoader.load(pet_path, "", ResourceLoader.CACHE_MODE_IGNORE) as PetInstanceData
		if original_pet != null and original_pet.species != null:
			if LOCKED_PET_NAMES.has(original_pet.species.species_name.strip_edges()):
				return true

	return false



func _read_lock_species_name(species_path: String, names_by_path: Dictionary) -> Variant:
	if names_by_path.has(species_path):
		return names_by_path[species_path]
	var species_name: Variant = null
	if ResourceLoader.exists(species_path):
		var species: = ResourceLoader.load(species_path, "", ResourceLoader.CACHE_MODE_IGNORE) as PetSpeciesData
		if species != null:
			species_name = species.species_name.strip_edges()

	names_by_path[species_path] = species_name
	return species_name


func _lock_account_on_login() -> void :
	_account_locked = true
	delete_panel.hide()
	login_panel.show()
	login_button.disabled = true
	begin_button.disabled = true
	forgot_button.disabled = true
	delete_button.disabled = true
	password_edit.editable = false
	password_edit.release_focus()
	_show_message("账号异常，已被锁定")


# ===================== 自行注册账号（本地自注册补丁） =====================

func _build_register_ui() -> void :
	register_button = Button.new()
	register_button.name = "RegisterButton"
	register_button.text = "注册账号"
	register_button.position = Vector2(345, 391)
	register_button.size = Vector2(120, 36)
	register_button.add_theme_font_size_override("font_size", 16)
	register_button.add_theme_color_override("font_color", Color(1, 1, 1))
	register_button.add_theme_color_override("font_hover_color", Color(1, 0.95, 0.6))
	register_button.pressed.connect(_on_register_pressed)
	login_panel.add_child(register_button)

	_reg_overlay = Control.new()
	_reg_overlay.name = "RegisterPanel"
	_reg_overlay.visible = false
	login_panel.add_child(_reg_overlay)

	var dim: = ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0, 0, 0, 0.6)
	dim.position = Vector2(0, 0)
	dim.size = Vector2(1280, 720)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_reg_overlay.add_child(dim)

	var panel: = Panel.new()
	panel.name = "Panel"
	panel.position = Vector2(390, 140)
	panel.size = Vector2(500, 430)
	var style: = StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.22, 0.42, 0.98)
	style.border_color = Color(0.55, 0.86, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	panel.add_theme_stylebox_override("panel", style)
	_reg_overlay.add_child(panel)

	var box: = VBoxContainer.new()
	box.name = "Box"
	box.position = Vector2(28, 18)
	box.size = Vector2(444, 394)
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	var title: = Label.new()
	title.text = "自行注册账号"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(1, 1, 1))
	box.add_child(title)

	box.add_child(_make_form_label("多多号（10位数字，不能以0开头）"))
	_reg_id_edit = _make_input("请输入10位多多号", 10, false)
	box.add_child(_reg_id_edit)

	box.add_child(_make_form_label("密码（4-16位）"))
	_reg_pw_edit = _make_input("请输入密码", 16, true)
	box.add_child(_reg_pw_edit)

	box.add_child(_make_form_label("确认密码"))
	_reg_pw2_edit = _make_input("请再次输入密码", 16, true)
	_reg_pw2_edit.text_submitted.connect(_on_register_pw2_submitted)
	box.add_child(_reg_pw2_edit)

	_reg_msg = Label.new()
	_reg_msg.name = "RegisterMessage"
	_reg_msg.text = ""
	_reg_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reg_msg.custom_minimum_size = Vector2(0, 44)
	_reg_msg.add_theme_font_size_override("font_size", 15)
	_reg_msg.add_theme_color_override("font_color", Color(1, 0.82, 0.35))
	box.add_child(_reg_msg)

	var row: = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)

	var submit_button: = Button.new()
	submit_button.name = "RegisterSubmit"
	submit_button.text = "注册并保存"
	submit_button.custom_minimum_size = Vector2(170, 42)
	submit_button.add_theme_font_size_override("font_size", 18)
	submit_button.pressed.connect(_on_register_submit)
	row.add_child(submit_button)

	var cancel_button: = Button.new()
	cancel_button.name = "RegisterCancel"
	cancel_button.text = "取消"
	cancel_button.custom_minimum_size = Vector2(110, 42)
	cancel_button.add_theme_font_size_override("font_size", 18)
	cancel_button.pressed.connect(_on_register_cancel)
	row.add_child(cancel_button)


func _make_form_label(text: String) -> Label:
	var label: = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color(0.86, 0.95, 1.0))
	return label


func _make_input(placeholder: String, max_len: int, secret: bool) -> LineEdit:
	var edit: = LineEdit.new()
	edit.placeholder_text = placeholder
	edit.max_length = max_len
	edit.secret = secret
	edit.custom_minimum_size = Vector2(0, 36)
	edit.add_theme_font_size_override("font_size", 20)
	return edit


func _on_register_pressed() -> void :
	if delete_panel.visible or _delete_save_busy:
		return
	if _reg_overlay == null:
		return
	_reg_msg.text = ""
	_reg_id_edit.text = saved_duoduo_id if identity_loaded else ""
	_reg_pw_edit.text = ""
	_reg_pw2_edit.text = ""
	_reg_overlay.visible = true
	if _reg_id_edit.text.is_empty():
		_reg_id_edit.grab_focus()
	else:
		_reg_pw_edit.grab_focus()


func _on_register_cancel() -> void :
	if _reg_overlay != null:
		_reg_overlay.visible = false


func _on_register_pw2_submitted(_new_text: String) -> void :
	_on_register_submit()


func _on_register_submit() -> void :
	if _reg_overlay == null or not _reg_overlay.visible:
		return
	var duoduo_id: String = _reg_id_edit.text.strip_edges()
	var password: String = _reg_pw_edit.text
	var password2: String = _reg_pw2_edit.text

	if not _is_valid_duoduo_id(duoduo_id):
		_reg_msg.text = "多多号必须是10位数字，且不能以0开头"
		_reg_id_edit.grab_focus()
		return
	if password.length() < 4 or password.length() > 16:
		_reg_msg.text = "密码长度需为4-16位"
		_reg_pw_edit.grab_focus()
		return
	if password != password2:
		_reg_msg.text = "两次输入的密码不一致"
		_reg_pw2_edit.clear()
		_reg_pw2_edit.grab_focus()
		return

	var device_hash: String = _get_current_device_hash()
	if device_hash.is_empty():
		_reg_msg.text = "无法读取当前设备信息"
		return

	var salt: String = Crypto.new().generate_random_bytes(16).hex_encode()
	var password_hash: String = _make_local_password_hash(salt, duoduo_id, password)
	var data: = {
		"version": IDENTITY_VERSION,
		"duoduo_id": duoduo_id,
		"device_hash": device_hash,
		"authorized": false,
		"registered_locally": true,
		"password_salt": salt,
		"password_hash": password_hash
	}
	if not _write_identity_data(data):
		_reg_msg.text = "注册信息写入失败，请检查存档目录权限"
		return

	saved_duoduo_id = duoduo_id
	saved_device_hash = device_hash
	saved_authorized = false
	saved_password_salt = salt
	saved_password_hash = password_hash
	identity_loaded = true
	identity_error = ""
	_account_locked = false

	_reg_overlay.visible = false
	duoduo_label.text = saved_duoduo_id
	password_edit.text = ""
	message_label.text = "注册成功，请输入密码登录"
	password_edit.grab_focus()


func _make_local_password_hash(salt: String, duoduo_id: String, password: String) -> String:
	return (salt + ":" + duoduo_id + ":" + password).sha256_text()


func _verify_local_password(duoduo_id: String, password: String) -> bool:
	if saved_password_hash.is_empty():
		return false
	var digest: String = _make_local_password_hash(saved_password_salt, duoduo_id, password)
	return digest == saved_password_hash
