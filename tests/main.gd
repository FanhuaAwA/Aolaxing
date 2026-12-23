extends Node

const IDENTITY_PATH := "user://aola_login_identity.json"
const EXPECTED_SCENE := "res://地图/主题公园.tscn"

var root: Node2D
var scene_router: Node
var passed: int = 0
var total: int = 0

func _ready() -> void:
	_run.call_deferred()

func check(label: String, cond: bool, extra: String = "") -> void:
	total += 1
	if cond:
		passed += 1
	print(("PASS " if cond else "FAIL ") + label + ("" if extra.is_empty() else "  [" + extra + "]"))

func read_identity() -> Dictionary:
	if not FileAccess.file_exists(IDENTITY_PATH):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(IDENTITY_PATH))
	return parsed if parsed is Dictionary else {}

func write_identity(d: Dictionary) -> void:
	var f := FileAccess.open(IDENTITY_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()

func clear_identity() -> void:
	if FileAccess.file_exists(IDENTITY_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(IDENTITY_PATH))

func build_login() -> Node2D:
	var script_res = load("res://login_patched.gdc")
	check("load login_patched.gdc as Script", script_res != null and script_res is Script)
	var r := Node2D.new()
	var begin := TextureButton.new(); begin.name = "BeginButton"; r.add_child(begin)
	var panel := Control.new(); panel.name = "Control"; panel.visible = false; r.add_child(panel)
	var label := Label.new(); label.name = "多多号"; label.text = "12345678"; panel.add_child(label)
	var pw := LineEdit.new(); pw.name = "输入宠物名称"; panel.add_child(pw)
	var forgot := TextureButton.new(); forgot.name = "忘记账号"; panel.add_child(forgot)
	var login_btn := TextureButton.new(); login_btn.name = "登录"; panel.add_child(login_btn)
	var del := TextureButton.new(); del.name = "DeleteButton"; r.add_child(del)
	var del_panel := Control.new(); del_panel.name = "Control2"; r.add_child(del_panel)
	var exit_b := TextureButton.new(); exit_b.name = "ExitButton"; del_panel.add_child(exit_b)
	var sure_b := TextureButton.new(); sure_b.name = "SureButton"; del_panel.add_child(sure_b)
	var caption := Label.new(); caption.name = "rule2"; del_panel.add_child(caption)
	r.set_script(script_res)
	return r

func _run() -> void:
	clear_identity()
	await get_tree().process_frame
	scene_router = get_node("/root/SceneRouter")
	root = build_login()
	add_child(root)
	await get_tree().process_frame

	var panel: Control = root.get_node("Control")
	var label: Label = panel.get_node("多多号")
	var pw_field: LineEdit = panel.get_node("输入宠物名称")
	var msg: Label = root.get("message_label")

	# --- 1. 打开登录面板 / 注册入口 ---
	root.get_node("BeginButton").pressed.emit()
	check("点击开始后显示登录面板", panel.visible)
	var reg_btn: Button = panel.get_node_or_null("RegisterButton")
	check("存在“注册账号”按钮", reg_btn != null)
	var overlay: Control = panel.get_node_or_null("RegisterPanel")
	check("注册弹层存在且默认隐藏", overlay != null and not overlay.visible)
	if reg_btn == null or overlay == null:
		_finish()
		return

	# --- 2. 校验非法输入 ---
	reg_btn.pressed.emit()
	check("点击注册后弹层显示", overlay.visible)
	var id_edit: LineEdit = root.get("_reg_id_edit")
	var pw_edit: LineEdit = root.get("_reg_pw_edit")
	var pw2_edit: LineEdit = root.get("_reg_pw2_edit")
	var reg_msg: Label = root.get("_reg_msg")
	id_edit.text = "0123456789"
	pw_edit.text = "abcd1234"
	pw2_edit.text = "abcd1234"
	root.call("_on_register_submit")
	check("拒绝以0开头的多多号", read_identity().is_empty() and not reg_msg.text.is_empty(), reg_msg.text)
	id_edit.text = "12345"
	root.call("_on_register_submit")
	check("拒绝位数不足的多多号", read_identity().is_empty(), reg_msg.text)
	id_edit.text = "1234567890"
	pw_edit.text = "abc"
	pw2_edit.text = "abc"
	root.call("_on_register_submit")
	check("拒绝过短密码", read_identity().is_empty(), reg_msg.text)
	pw_edit.text = "abcd1234"
	pw2_edit.text = "abcd12345"
	root.call("_on_register_submit")
	check("拒绝两次密码不一致", read_identity().is_empty(), reg_msg.text)

	# --- 3. 正常注册 ---
	pw_edit.text = "abcd1234"
	pw2_edit.text = "abcd1234"
	root.call("_on_register_submit")
	await get_tree().process_frame
	var id1: Dictionary = read_identity()
	check("注册后写入身份文件", not id1.is_empty())
	check("多多号保存为用户输入值", str(id1.get("duoduo_id", "")) == "1234567890", str(id1.get("duoduo_id", "")))
	check("注册后 authorized=false", id1.get("authorized", true) == false)
	check("注册后 password_hash 为64位", str(id1.get("password_hash", "")).length() == 64)
	check("注册后 password_salt 为32位", str(id1.get("password_salt", "")).length() == 32)
	check("注册后 device_hash 与当前设备匹配", str(id1.get("device_hash", "")) == str(root.call("_get_current_device_hash")))
	check("注册弹层自动关闭", not overlay.visible)
	check("界面显示新注册的多多号", label.text == "1234567890", label.text)
	check("提示注册成功", msg.text.contains("注册成功"), msg.text)
	var saved_hash: String = str(id1.get("password_hash", ""))

	# --- 4. 错误密码 / 正确密码登录 ---
	pw_field.text = "wrongpass"
	root.call("_on_login_pressed")
	check("错误密码被拒绝", msg.text == "密码错误" and scene_router.last_scene == "", msg.text)
	pw_field.text = "abcd1234"
	root.call("_on_login_pressed")
	check("正确密码进入游戏", scene_router.last_scene == EXPECTED_SCENE, scene_router.last_scene)
	var id2: Dictionary = read_identity()
	check("登录成功后 authorized=true", id2.get("authorized", false) == true)
	check("登录成功后保留 password_hash", str(id2.get("password_hash", "")) == saved_hash)

	# --- 5. 重新加载身份（模拟重启游戏） ---
	root.call("_load_identity_only")
	check("重启后身份可加载", bool(root.get("identity_loaded")))
	check("重启后保存密码哈希", str(root.get("saved_password_hash")) == saved_hash)
	scene_router.last_scene = ""
	root.call("_on_login_pressed")
	check("已授权设备重启后免密进入", scene_router.last_scene == EXPECTED_SCENE)

	# --- 6. 同一设备重新注册另一个账号 ---
	reg_btn.pressed.emit()
	check("再次注册时预填当前多多号", id_edit.text == "1234567890", id_edit.text)
	id_edit.text = "9876543210"
	pw_edit.text = "newpass99"
	pw2_edit.text = "newpass99"
	root.call("_on_register_submit")
	await get_tree().process_frame
	var id3: Dictionary = read_identity()
	check("重新注册覆盖为新多多号", str(id3.get("duoduo_id", "")) == "9876543210")
	check("重新注册后 authorized 重置为 false", id3.get("authorized", true) == false)
	pw_field.text = "abcd1234"
	root.call("_on_login_pressed")
	check("旧账号密码在新账号上失效", msg.text == "密码错误", msg.text)
	pw_field.text = "newpass99"
	root.call("_on_login_pressed")
	check("新账号密码登录成功", scene_router.last_scene == EXPECTED_SCENE)

	# --- 7. 兼容原管理员密码流程（无 password_hash 的旧身份） ---
	clear_identity()
	scene_router.last_scene = ""
	var dev_hash: String = str(root.call("_get_current_device_hash"))
	write_identity({"version": 1, "duoduo_id": "1000000001", "device_hash": dev_hash, "authorized": false})
	root.call("_load_identity_only")
	check("旧版身份文件可加载", bool(root.get("identity_loaded")))
	check("旧版身份无本地密码哈希", str(root.get("saved_password_hash")) == "")
	var secret: String = "AOLA-LOGIN-" + "2026-OFFLINE-" + "DUODUO-V1"
	var digest: String = (secret + ":1000000001:AOLA").sha256_text()
	var legacy_pw: String = str(digest.substr(0, 15).hex_to_int() % 90000000 + 10000000)
	print("legacy_password(1000000001) = ", legacy_pw)
	pw_field.text = legacy_pw
	root.call("_on_login_pressed")
	check("原管理员密码仍可登录", scene_router.last_scene == EXPECTED_SCENE, scene_router.last_scene)
	root.call("_load_identity_only")
	scene_router.last_scene = ""
	root.call("_on_login_pressed")
	check("旧版身份授权后免密进入", scene_router.last_scene == EXPECTED_SCENE)

	# --- 8. 忘记账号（原有生成流程不受影响） ---
	clear_identity()
	root.call("_load_identity_only")
	root.call("_on_forgot_pressed")
	var id4: Dictionary = read_identity()
	check("忘记账号仍可生成本机多多号", not id4.is_empty() and str(id4.get("duoduo_id", "")).length() == 10, str(id4.get("duoduo_id", "")))
	check("忘记账号生成后 authorized=false", id4.get("authorized", true) == false)

	_finish()

func _finish() -> void:
	print("SUMMARY: ", passed, "/", total, " checks passed")
	get_tree().quit(0 if passed == total and total > 0 else 1)
