# 奥拉星 AUR 电脑版 · 自注册版项目

本仓库记录奥拉星 AUR v1.2.0 电脑版（目录标注为 `v1.4.0`）的**本地账号机制**、**自行注册补丁**及其构建/测试方法，并附带账号算法工具 `keygen.py`。

仓库包含文档、补丁源码与编译产物、构建/注入脚本、测试工程和截图，**不包含游戏安装包（EXE / PCK）与存档**；成品安装包的文件大小和 SHA-256 记录在下方「文件核对」中。

## 目录结构

| 路径 | 说明 |
| --- | --- |
| [`docs/报告.md`](docs/报告.md) | 完整逆向分析与补丁报告：原版账号机制、密码算法、补丁实现、构建与验证过程 |
| [`tools/keygen.py`](tools/keygen.py) | **原版账号算法复现工具**（计算管理员密码、由设备哈希推导多多号、读取本机身份信息） |
| [`patch/login_patched.gd`](patch/login_patched.gd) | 补丁后的登录脚本源码（新增「注册账号」入口与本地密码校验） |
| [`patch/login_patched.tscn`](patch/login_patched.tscn) | 更新了「游玩须知」文案、并去除 QQ 群与作者信息的登录场景 |
| [`patch/loading_patched.tscn`](patch/loading_patched.tscn) | 清理加载页（`scenes/tscn_loading.tscn`）中 QQ 群/作者信息的场景 |
| [`patch/museum_patched.tscn`](patch/museum_patched.tscn) | 清理艺术馆（`异空间的子场景/艺术之都/艺术馆.tscn`）中 QQ 群/作者信息的场景 |
| [`patch/login_patched.gdc`](patch/login_patched.gdc) | 由上述源码编译出的 Godot 4.4.1 字节码（实际注入 PCK 的文件） |
| [`patch/apply_patch.py`](patch/apply_patch.py) | 将新脚本/场景追加进 PCK 并更新目录表（offset / size / MD5）的打包脚本 |
| [`tests/`](tests/) | Godot 4.4.1 无头自动化测试工程（36 项断言，覆盖注册/登录/旧身份兼容） |
| [`screenshots/overlay.png`](screenshots/overlay.png) | 注册弹层渲染截图 |
| [`screenshots/register.png`](screenshots/register.png) | 登录面板「注册账号」入口渲染截图 |

## 下载（Releases）

自注册版成品见 [Releases · v1.2.0-selfreg](https://github.com/FanhuaAwA/Aolaxing/releases/tag/v1.2.0-selfreg)：

| 附件 | 说明 |
| --- | --- |
| `AolaAUR-v1.2.0-selfreg.exe` | 自注册版可执行文件（原版 exe 副本，未改动） |
| `AolaAUR-v1.2.0-selfreg.pck.part1` ~ `part3` | 补丁后的 PCK 分卷。GitHub 单个附件上限 2GB，完整 PCK 为 4,898,000,401 字节 |

下载后在同一目录拼接分卷并校验：

```bat
copy /b "AolaAUR-v1.2.0-selfreg.pck.part1"+"AolaAUR-v1.2.0-selfreg.pck.part2"+"AolaAUR-v1.2.0-selfreg.pck.part3" "AolaAUR-v1.2.0-selfreg.pck"
certutil -hashfile "AolaAUR-v1.2.0-selfreg.pck" SHA256
```

拼接后的 `AolaAUR-v1.2.0-selfreg.pck` SHA-256 应为 `EFA9AF8A0908049B4E401317F81E5BB52B13175B71B6E205A2EE3942F7AA825B`（附件文件名只保留 ASCII，完整校验值见该 Release 页面与 [`docs/发布说明.md`](docs/发布说明.md)）。

> exe 会按自身文件名寻找同名 `.pck`，请保持 `AolaAUR-v1.2.0-selfreg.exe` 与拼接出的 `AolaAUR-v1.2.0-selfreg.pck` 在同一目录且基名一致；若自行重命名，请把 pck 改成与 exe 相同的基名。

## 原版账号如何工作

- 程序为 Godot 4.4.1 导出，PCK v2 目录未加密；账号体系**完全本地、无服务器**。
- 登录身份保存在 `user://aola_login_identity.json`（Windows 下为 `%APPDATA%\Godot\app_userdata\奥拉星\aola_login_identity.json`），字段为 `version / duoduo_id / device_hash / authorized`。
- 点「忘记账号」时按本机设备信息生成 10 位多多号：

  ```text
  device_hash = SHA256("AOLA-DUODUO-DEVICE-V1:" + OS.get_name() + ":" + OS.get_unique_id())
  duoduo_id   = int(device_hash[0:15], 16) % 9000000000 + 1000000000
  ```

- 原版密码由硬编码密钥对多多号做 SHA-256 派生，得到 8 位数字：

  ```text
  password = int(SHA256("AOLA-LOGIN-2026-OFFLINE-DUODUO-V1:" + duoduo_id + ":AOLA")[0:15], 16) % 90000000 + 10000000
  ```

- 登录时先校验 `device_hash` 是否与当前设备一致；若 `authorized == true` 则直接进入（设备已授权，后续免密），否则比对上述派生密码，通过后写回 `authorized = true` 并进入主题公园场景。`动物园存档.gd` 也会读取同一身份文件，要求 `authorized == true` 且设备哈希匹配。

## `tools/keygen.py`：用途与用法

`keygen.py` 是**原版账号算法的离线复现工具**，只依赖 Python 3 标准库，不读取游戏程序、不联网、不修改任何文件。

它的用途：

1. **复现/验证原版密码算法**：证明原版密码只是多多号的确定性函数（密钥硬编码在 `login.gdc` 里），任何拿到多多号的人都能本地算出密码。
2. **登录旧版身份**：升级到自注册版前已经生成过本机多多号的用户，可以用它算出旧密码，按原流程登录，或者在补丁版里直接重设密码。
3. **由设备哈希推导多多号**：核对某台设备的 `device_hash` 对应的多多号。
4. **查看本机身份状态**：读取本机身份文件，显示多多号、是否已授权、是否为补丁版自注册身份；旧身份还会附带原版密码。

用法：

```bash
# 1) 已知 10 位多多号，计算原版（管理员发放的）8 位密码
python tools/keygen.py password 8012248633
# -> 75287711

python tools/keygen.py password 1000000001
# -> 69950007

# 2) 已知 64 位 device_hash，推导本机多多号
python tools/keygen.py duoduo de272cae6e2b439d17e68be59ae2aee82a072ffa75f6fe07391dee0a5b19578c
# -> 8012248633

# 3) 读取当前电脑的身份文件并显示信息（也可不带参数运行）
python tools/keygen.py identity-info
```

`identity-info` 输出示例（本机旧身份，未授权、无本地密码哈希）：

```text
身份文件      : C:\Users\Administrator\AppData\Roaming\Godot\app_userdata\奥拉星\aola_login_identity.json
device_hash   : de272cae6e2b439d17e68be59ae2aee82a072ffa75f6fe07391dee0a5b19578c
duoduo_id     : 8012248633
authorized    : False
registered_locally: False
原版密码      : 75287711
```

如果身份文件是补丁版自行注册生成的（含 `password_salt` / `password_hash`），则最后一行会显示 `登录方式 : 补丁版本地密码（password_salt/password_hash）`，此时原版密码不再适用，应使用注册时设置的密码。

> 说明：原版密码仅用于本地旧账号登录与算法验证；游戏本身没有远程账号服务。

## 自注册补丁

补丁在登录面板左下空白处新增「注册账号」按钮，点击后弹出注册面板：

- 输入自选的 **10 位多多号**（数字、不能以 0 开头）、**密码**（4~16 位）与确认密码；
- 注册时生成 16 字节随机盐，计算 `password_hash = SHA256(salt + ":" + duoduo_id + ":" + password)`，写入身份文件：

  ```json
  {
    "version": 1,
    "duoduo_id": "1234567890",
    "device_hash": "<本机 64 位哈希>",
    "authorized": false,
    "registered_locally": true,
    "password_salt": "<32 位十六进制随机盐>",
    "password_hash": "<64 位十六进制摘要>"
  }
  ```

- 注册后需用刚设置的密码点「登录」一次，成功后写回 `authorized = true` 并进入游戏；之后同设备登录自动通过设备校验（与原版语义一致）。
- 登录校验逻辑：身份中含 `password_hash` 时优先校验本地哈希；否则退回原版 `_calculate_password` 算法，**旧身份文件与管理员发放的旧密码继续有效**。
- 保存 `authorized` 状态时会保留 `password_salt` / `password_hash`；同一台电脑可再次点「注册账号」覆盖为新的多多号与密码（`authorized` 重置为 `false`）。
- 「忘记账号」「删除存档」「未开放宠物/王者装备锁定」、动物园存档校验等原有逻辑均未改动。
- **内容清理**：登录页「游玩须知」、加载页（`scenes/tscn_loading.tscn`）与艺术馆场景（`地图/异空间的子场景/艺术之都/艺术馆.tscn`）中的 QQ 群号、加群引导文案及 B 站作者署名全部移除；被替换文件的旧数据区已清零，整包扫描无残留（来源说明中也不再出现具体 QQ 群号与作者名）。

更详细的改动列表见 [`docs/报告.md`](docs/报告.md) 第四节。

## 使用补丁版游戏

1. 运行成品目录中的 `奥拉星AURv1.2.0_电脑版.exe`（补丁已注入同目录的 `.pck`）。
2. 主界面进入登录面板 → 点左下角 **注册账号**。
3. 填写多多号、密码并确认 → **注册并保存**。
4. 返回登录面板输入该密码 → **登录**，即可进入游戏；后续同设备免密。
5. 想换号/改密码：再次点 **注册账号** 覆盖即可。
6. 旧本机多多号仍可用：在补丁版点「注册账号」重设密码，或用 `tools/keygen.py password <多多号>` 得到原版密码后按旧流程登录。

## 构建与注入

```bash
# 1) 编译补丁脚本为 Godot 字节码（GDRE Tools v2.7.4）
gdre_tools --headless --compile=patch/login_patched.gd --bytecode=4.3.0-stable --output=patch/out
# 产物即 patch/login_patched.gdc（GDSC，字节码版本 100，与 4.4.1 兼容）

# 2) 复制原版 exe/pck 到新目录，追加新文件并更新 PCK 目录表（同时清零被替换文件的旧数据区）
python patch/apply_patch.py \
  --src-dir "<原版目录>" \
  --dst-dir "<输出目录>" \
  --login-gdc patch/login_patched.gdc \
  --login-tscn patch/login_patched.tscn \
  --loading-tscn patch/loading_patched.tscn \
  --museum-tscn patch/museum_patched.tscn
```

> 原版 `login.gd` 经 GDRE 反编译→重编译后与原 `login.gdc` **逐字节相同**（MD5 `417a2bccddf8b197b5c837a107f84515`），说明编辑后的脚本可由同一工具链重新编译并注入。
> `apply_patch.py` 只更新 PCK 目录里 `开始和登录/login.gdc` 与 `开始和登录/login.tscn` 两条记录的 offset / size / MD5，并回读校验；原始目录不会被改动。

## 验证

- `tests/` 可在 Godot 4.4.1 下无头运行，直接加载 `patch/login_patched.gdc` 模拟点击与输入，**36/36 项通过**：

  ```bash
  godot --headless --path tests --import
  godot --headless --path tests
  ```

  覆盖：注册弹层与按钮、非法多多号/过短密码/两次不一致拦截、注册写盘（`authorized=false`、哈希/盐/设备哈希）、错误密码拒绝、正确密码进入 `res://地图/主题公园.tscn` 并写回 `authorized=true`、重启免密、重新注册覆盖与旧密码失效、旧身份 + 原版密码（`1000000001 → 69950007`）登录、「忘记账号」原流程。
- 补丁版游戏 exe 以 `--headless` 启动，日志正常初始化、无脚本解析或运行错误。
- 内容清理校验：最终 PCK 整包扫描 QQ 群号/QQ 号、加群引导文案、作者 B 站署名等关键词均为 0 命中。
- 界面渲染见 [`screenshots/register.png`](screenshots/register.png) 与 [`screenshots/overlay.png`](screenshots/overlay.png)。

## 文件核对

| 文件 | 大小（字节） | SHA-256 |
| --- | ---: | --- |
| 奥拉星AURv1.2.0_电脑版.exe | 97,766,400 | `00B78800DEF67EFEBF60AA3CDFB52C9F8D2DF89E5AD6096E95D7F8AA8A06606F` |
| 奥拉星AURv1.2.0_电脑版.pck | 4,898,000,401 | `EFA9AF8A0908049B4E401317F81E5BB52B13175B71B6E205A2EE3942F7AA825B` |

补丁注入的条目：

| PCK 内路径 | 大小（字节） | MD5 |
| --- | ---: | --- |
| `开始和登录/login.gdc` | 21,523 | `d8a7fd93f04a3ff847626a7ab9dbbff3` |
| `开始和登录/login.tscn` | 7,802 | `e0f0f922fe8a1080b3d5557f232c166a` |
| `scenes/tscn_loading.tscn` | 3,208 | `8b9af4e85d218e0f8c9533ff71ce4a20` |
| `地图/异空间的子场景/艺术之都/艺术馆.tscn` | 2,465 | `4b6bb87e8b4fbd91893fa8ab4ccca9eb` |

在文件所在目录打开 PowerShell，运行以下命令即可逐项比对。摘要一致表示文件与本次记录的样本一致。

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath '.\奥拉星AURv1.2.0_电脑版.exe', '.\奥拉星AURv1.2.0_电脑版.pck' |
    Format-List Path, Hash
```

## 版本辨识

样本目录标注为 `v1.4.0`，EXE 和 PCK 的文件名均标注为 `v1.2.0`。目前无法从这些标记确定游戏的实际发布版本。下文的 **4.4.1** 指 Godot 引擎版本。

Windows x64 可执行文件提供 Godot 运行时，配套的 PCK 保存项目配置、脚本和游戏资源。静态检查确认 EXE 的产品版本为 `4.4.1.stable.mono.official`。资源包采用 Godot PCK v2 格式，文件头标记为 `GDPC`，引擎版本为 4.4.1。资源索引包含 68,746 个条目，其中包括项目配置 `project.binary` 和登录脚本 `开始和登录/login.gdc`。

更换设备或清理应用数据前，请备份本地身份文件（`aola_login_identity.json`）和存档（`player_save.json`、`zoo_saves/` 等）。

## 许可

仓库中的原创文档与脚本采用 [MIT 许可证](LICENSE)。游戏程序、名称、美术、音频等第三方内容的权利归各自权利人所有。
