# SkyCast 1.0.1 开发与验证

当前版本为 [SkyCast v1.0.1](https://github.com/KyleYueye/SkyCast/releases/tag/v1.0.1)。正式服 12.1.7 和 XPTR 12.2 共用 `SkyCast-1.0.1.zip`，插件独立运行，无需 WeakAuras。离线检查覆盖 Lua 语法、事件与控件模拟及 ZIP 内容。制造时重复显示施法条的修复已获游戏内验证。其他功能的实测结果按客户端分别记录。

## 客户端验证准备

1. 在仓库根目录检查 `git status --short` 和 `SkyCast/SkyCast.toc`。游戏内可用 `/dump GetBuildInfo()` 查看版本、构建号和接口号。正式服 12.1.7 对应 `120107`，XPTR 12.2 对应 `120200`。
2. 将安装包内的 `SkyCast/` 放到目标客户端的 `Interface/AddOns/` 下。正式服目录为 `_retail_`，XPTR 为 `_xptr_`。已有同名目录时先核对差异，保留本地改动与设置。确认游戏读取的是 `Interface/AddOns/SkyCast/SkyCast.toc`，插件列表能显示图标。
3. 进入游戏后在非战斗状态输入 `/skycast test`。先观察一个完整的 9 秒循环，依次检查惩击、苦修、火焰吐息。每段演示时间为 3 秒，预览从第一段开始后约 0.7 秒切入。驭空术条持续模拟高速状态。
4. 保持同一 UI 缩放，先用 `/skycast flow 0.6` 对照两条的亮度，再用 `/skycast models` 检查轻量扫光。重新启用三维模型后，分别用 `/skycast proc 0` 和 `/skycast glow 0` 检查图标边框与外围粒子。每次只改一项，并在下一次测试前还原。用 `/skycast lock` 退出演示。命令会写入设置，结束时检查有无遗留改动。
5. 实际读条、引导、打断、蓄力并骑乘飞行。演示通过只能证明视图能画出来，真实事件、受限值、实际模型加载和特定天赋还要分别核验。

若排错时需要显示 Lua 异常，先用 `/dump GetCVar("scriptErrors")` 记下原值，临时用 `/console scriptErrors 1` 并 `/reload`。记录最先出现的错误及堆栈，结束后恢复原值。不要把整份个人配置、聊天、角色或账号信息提交到仓库。

## 外观参考与致谢

感谢 [NGA 原帖](https://bbs.nga.cn/read.php?tid=40699197)和后续讨论的作者分享施法与驭空术外观配置。图标独立于主条，上下裁切，图标内的进度边界与主条同步。惩击使用金色发光边框，苦修换成青色。

实现时按数据读取并比较了以下四份导出。原帖也列出了 [施法条 Wago 参考](https://wago.io/9IMoSQ1oP) 和 [驭空术 Wago 参考](https://wago.io/nFopWlIoQ/13)。

| 配置 | 子部件数 | 用途 |
| --- | ---: | --- |
| `CAST` | 19 | 读取图标、进度层、三类模型、主条和公共冷却条参数 |
| 早期 `Liroo - Dragonriding` | 33 | 比较初始速度条模型与后续版本 |
| NGA 原帖的驭空术状态条 | 50 | 参考紫青渐变、金属饰件、飞行光效和充能位置 |
| [NGA 后续讨论](https://bbs.nga.cn/read.php?tid=40699197&topid=850250467&page=18#pid850250467Anchor)中的配置 | 38 | 参考共享充能的显示方式 |

两条共用双层流光。普通读条为蓝紫渐变，引导为黄绿色，延迟区为浅灰色。图标保留完整宽度，发光边框和外围粒子独立调整。驭空术只显示速度、共享充能、复苏之风与回旋疾冲冷却。

实机对照可参考原帖动图、上述参数和游戏截图。Lua 逻辑独立编写，通过文件 ID 和图集名请求客户端资源。安装包自带插件图标，不附带第三方 WA 导入串、录像或游戏模型。原 WA 的鼠标跟随圆环和主手攻击计时未移植。

## 如何复查原始参数

若手边有原帖导出的 `!WA:2!` 字符串，将每份单独保存为本地 UTF-8 文本，例如 `local/cast.txt`。`local/` 受 Git 忽略。以下命令从仓库根执行，Windows 可把 `python` 换为 `py -3`，macOS 可用 `python3`。

```sh
python tools/inspect_wa.py local/cast.txt
python tools/inspect_wa.py local/flight.txt
```

工具按低位优先的六位编码还原数据，解压原始 DEFLATE 流，读取本项目导出所用的 LibSerialize 数据结构。只取外观字段，按部件逐行输出 JSON，索引 0 是根部件。检查 `regionType`、`model_fileId`、`model_alpha`、`subRegions` 和 `bar_model_clip` 等字段。名称相同的旧版本可能拥有不同文件 ID，比较时以数值和所在图层为准。

工具不执行导入串内的 Lua，也不处理所有历史 WA 格式。输入上限为 1 MiB，解压上限为 2 MiB，嵌套深度限制为 60 层。它能复查配置中写下的参数。某层实际何时出现还取决于触发器和条件，不能仅靠一个 `model_visible` 推断。

## 代码如何组织

`SkyCast/SkyCast.toc` 按下面的顺序加载。各模块通过 `local _, ns = ...` 共享命名空间。只有最后的 `Core.lua` 在登录时组装视图、驱动和设置。

| 顺序 | 文件 | 修改入口 |
| --- | --- | --- |
| 1 | [Visuals.lua](../SkyCast/Visuals.lua) | `V.bar`、`V.clip`、`V.spark`、`V.loop`、`V.scene`、`V.flow` 负责两条共用的部件 |
| 2 | [Config.lua](../SkyCast/Config.lua) | 设置分页、默认值与迁移、输入校验、字体、撤销快照 |
| 3 | [CastView.lua](../SkyCast/CastView.lua) | `Cast:ApplyStyle`、`setupStages`、`Cast:Begin`、`Cast:GCD` 控制施法条与图标 |
| 4 | [FlightView.lua](../SkyCast/FlightView.lua) | `Flight:ApplyStyle`、`charges`、`Flight:Flight` 绘制速度、共享充能、复苏之风与回旋疾冲冷却 |
| 5 | [CastDriver.lua](../SkyCast/CastDriver.lua) | `readCast`、`matches`、`readGCD` 处理施法事件和公共冷却 |
| 6 | [FlightDriver.lua](../SkyCast/FlightDriver.lua) | `charges`、`readWhirl`、`progress`、`refresh` 读取速度、充能和回旋疾冲冷却 |
| 7 | [Settings.lua](../SkyCast/Settings.lua) | 注册 Esc 选项页，处理面板预览、选色与编辑，预览与真实视图分离 |
| 8 | [Core.lua](../SkyCast/Core.lua) | `stockBar`、`anchor`、`layoutCast`、`layoutFlight`、`live`、`previewFrame`、快捷面板和聊天命令 |

游戏事件由驱动读取，视图根据驱动提供的状态更新控件。屏幕预览时 `live` 暂停将真实状态送到视图，`previewFrame` 直接提供演示数据，真实驱动仍跟踪游戏。退出时重新读取客户端。进入战斗会停止预览和拖动，暂停设置编辑。设置窗口中的预览使用独立视图。

### 设置与预览

`/skycast` 打开系统选项中的 SkyCast 页面，`/skycast quick` 打开快捷面板。系统选项只有 **施法条** 和 **驭空术** 两个主标签。每个模块的常规页提供 **字体与配色** 按钮，进入子页后点 **返回常规** 回到该模块。常规页和子页都只显示当前模块的预览。

| 页面 | 项数 | 设置范围 | 顶部预览按钮 |
| --- | ---: | --- | --- |
| 施法条 | 24 | 启用、隐藏系统施法条、坐标、宽高、缩放、背景不透明度、法术信息、不可打断提示、图标与特效、延迟与公共冷却、三维模型、流光强度 | 读条、引导、蓄力 |
| 驭空术 | 16 | 启用、金属装饰、坐标、宽高、缩放、背景不透明度、起点与满条速度、速度数字、共享充能、复苏之风、回旋疾冲、三维模型、流光强度 | 低速 110%、高速 |
| 施法条 → 字体与配色 | 16 | 字体、描边、阴影、名称与计时字号、读条与引导渐变、蓄力阶段变色、蓄力底色、延迟区、公共冷却和文字颜色 | 读条、引导、蓄力 |
| 驭空术 → 字体与配色 | 14 | 字体、描边、阴影、速度字号、速度条与数字颜色、充能和冷却渐变 | 低速 110%、高速 |

四页合计显示 70 项。两个常规页都读写 `SkyCastDB.models` 和 `SkyCastDB.flow`，去重后为 68 个字段。原有账号设置沿用这两个键。验证时从任一常规页修改三维模型或流光强度，切换到另一页检查数值与效果同步。重置任一常规页也会还原这两个共用值。

检查导航时，先切换常规页和子页，确认预览按钮始终属于当前模块。分别修改两种字体、一个色块和一个数值，确认相同位置的控件在换页后只写入当前字段。最后单独检查右键还原单项、二次确认重置本页、撤销本次设置，以及从屏幕预览锁定返回后的撤销范围。

### 施法与图标遮罩

尺寸为 UI 逻辑单位。以玩家施法主条中心为原点，X 向右、Y 向上。

| 元素 | 尺寸与位置 | 实现要点 |
| --- | --- | --- |
| 主条 | 240 × 25，中心 (0, 0) | 左边法术名，右边剩余时间与总时间，默认读条为蓝紫渐变，引导为黄绿色 |
| 独立图标 | 48 × 36，中心 (−160, 0) | 图标右缘与主条左缘相距 16。`SetTexCoord(0, 1, 0.125, 0.875)` 保持宽高比例 |
| 图标内遮罩 | 48 × 34，与图标同中心 | 遮罩和亮线关闭像素吸附。1 单位宽的实线与原有火花共同锚定原生填充端点 |
| 公共冷却 | 220 × 2，顶边距主条下沿 12 | 追踪法术 61304，总时长和剩余时间分别显示在两边 |
| 不可打断提示 | 默认 35 × 45，向内压入条尾 12，纵向偏移 −2 | 盾牌跟随条高，使用独立顶层，时间文字避开盾牌。受限值交给原生控件控制透明度 |

普通施法、引导和蓄力分别尝试 `UnitCastingDuration`、`UnitChannelDuration` 和 `UnitEmpoweredChannelDuration("player", true)`。`Cast:Begin` 把同一计时对象传给主条与遮罩的 `SetTimerDuration`。读条和蓄力用 `ElapsedTime`，引导用 `RemainingTime`。只有可读的起止时间才用于数值回退和延迟色块。施法时间是毫秒，GCD 起点和时长是秒，换算位置见 `CastView.lua`。

收到延迟、引导更新或蓄力更新时重读施法。结束与失败事件优先匹配 `castBarID`，可读的施法 GUID 作后备，避免上一发的 STOP 误关新读条。蓄力分隔线累加 `UnitEmpoweredStagePercentages` 的各段占比，包含最大蓄力保持段。当前 `Cast:Finish` 直接隐藏，成功或失败都没有独立尾动画。

游戏中的施法条根框体使用 HIGH 图层，驭空术条保持 MEDIUM，面板内的预览继承设置窗口的图层。首次蓄力时创建并复用白芯黑边分隔线，置于流光和进度火花之上、文字之下。未填充区域沿用原有黑底。

默认开启 `empowerStages`。单次施法共用同一组累计比例来定位分隔线和切换阶段。优先读取计时器的 `GetElapsedPercent()`，受限或无效时仅使用可读的起止时间。每次跨线时将 `bar.fill` 的两端设成同一种颜色，暗红起步，进入最高阶段保持段时立即亮绿。隐藏时间文字后仍更新阶段。关闭变色或无法确定进度时使用 `empowerColor`，阶段比例不可用时隐藏分隔线。

图标外圈使用 `UI-HUD-ActionBar-Proc-Loop-Flipbook`，6 行 × 5 列，30 帧循环 1 秒。三类粒子模型见下表。模型框远大于图标是为了容纳四周粒子。表中位置相对图标中心，最后一项为传给 `SetPosition(0, 0, z)` 的 z。

| 模式 | 文件 ID | 容器宽 × 高 | X, Y, z |
| --- | ---: | --- | --- |
| 读条 | 2318728 | 150 × 150 | 0, 0, 0 |
| 读条 | 586204 | 200 × 200 | 0, 0, 0 |
| 读条 | 1658082 | 250 × 250 | 0, 0, 0 |
| 引导 | 4507705 | 300 × 300 | −4, 25, −1 |
| 引导 | 3595322 | 50 × 95 | 0, −45, 0 |
| 蓄力 | 5142696 | 200 × 200 | 0, 50, −0.7 |
| 蓄力 | 4529357 | 330 × 330 | 0, 0, 0 |

### 两条共用的流光

`Visuals.lua` 的 `V.flow` 是唯一的主条流光实现。`V.clip` 把裁剪框绑定到 `bar:GetStatusBarTexture()`，启用 `SetClipsChildren(true)`。模型框跟随填充区伸缩，亮边直接锚在填充纹理右端。这样不必在每帧从 Lua 读取进度再计算裁剪宽度。请在客户端特别检查进度接近 0、引导收尾、快速连读时有无越界。

| 叠层 | 模型文件 ID | 不透明度 |
| --- | ---: | --- |
| 底层 | 328500 | `0.60 × flow` |
| 上层 | 2006342 | `1.00 × flow` |

两条固定使用这两个模型。施法开始即启用流光，驭空术速度条需要 `fast` 为真且有填充。`/skycast flow 0` 关闭条内流光，图标粒子可以保留。`/skycast models` 在三维模型和两组轻量平移扫光之间切换。关闭三维模型也会停用外围粒子，图标的 Proc 循环动画仍可独立工作。

`V.scene` 按需创建 `PlayerModel` 并加载文件 ID。创建或配置明确失败时，`V.flow` 会使用轻量扫光。若客户端接受调用但模型没有像素输出，离线测试和这条回退逻辑都可能看不出来。重复检查时注意 `slot.failed` 会缓存失败，`/reload` 可以重新初始化。

### 驭空术

主条 320 × 27，紫色过渡到青色。原始前进速度单位为码/秒，文本百分比为 `speed × 100 / 7`。以显示百分比计算填充，默认范围为 0% 至 10000/7%，110% 时填充 7.7%。`flightMinSpeed` 和 `flightMaxSpeed` 控制比例尺，流光和高速数字颜色在每秒 60 码时启用。

| 状态 | 来源 | 1.0.1 显示逻辑 |
| --- | --- | --- |
| 是否显示 | `C_PlayerInfo.GetGlidingInfo()` | 可滑翔或正在滑翔时显示。空中约 50 ms 一次、地面恢复中约 150 ms 一次。充能和冷却按事件更新，活跃时每秒复查。落地静止且全部就绪时停掉轮询 |
| 共享充能 | 冲刺 372608，爬升 372610 后备 | `C_Spell.GetSpellCharges` 读取当前与上限，最多画六格。数据受限时显示横线 |
| 回旋疾冲 | 361584 | 金色圆点锚在速度条顶部正中，冷却从下向上填充。外圈和内芯同心，复苏之风保留横向填充 |
| 复苏之风 | 425782 | 三个紫色圆点，下一层以局部填充显示恢复进度，`SPELL_UPDATE_CHARGES` 触发刷新 |

### 受限数据与设置

- `FlightDriver.lua` 会在相应接口可用时检查 `C_Secrets`、`issecretvalue` 和 `canaccesstable`。遇到受限值时清空相应可用标志，不保留旧层数。对于施法名称、图标和时间，能直接交给原生控件显示的值尽量不在 Lua 里做运算或判断。
- `SkyCastDB` 是账号级 SavedVariables。默认开启两条、GCD、延迟区、模型与隐藏系统玩家施法条。流光强度 `flow=1`，图标发光边框 `proc=1`，图标外围粒子 `glow=0.7`。相对屏幕中心，施法默认 (0, −265)，飞行默认 (0, −132)。两条默认缩放均为 1，可调范围 0.5 至 2。
- `stockBar` 在非战斗、非编辑模式下管理系统玩家施法条。若 EllesmereUI 提供 `SetPlayerCastBarSuppressed`，SkyCast 使用独立的名称参与共用隐藏逻辑。单独运行时使用隐藏父框，布局改变后延迟一次复查。关闭「隐藏系统施法条」或停用自定义施法条时释放控制。
- 制造和订单会借用 `OverlayPlayerCastingBarFrame`，结束时重新开启普通玩家条。SkyCast 仅隐藏 `ProfessionsFrame.CraftingPage` 与 `ProfessionsFrame.OrdersPage.OrderView` 各自的 `OverlayCastBarAnchor`。测试时检查连续制作、中途取消、提前关闭专业窗口、完成订单后的普通施法以及开关还原。保留宠物条、其他窗口的覆盖条和第三方独立施法条。
- 接口变更时可从 [暴雪界面源码镜像的生成文档](https://github.com/Gethe/wow-ui-source/tree/live/Interface/AddOns/Blizzard_APIDocumentationGenerated) 查 `UnitDocumentation.lua`、`SimpleStatusBarAPIDocumentation.lua`、`LuaDurationObjectAPIDocumentation.lua` 和 `SpellSharedDocumentation.lua`。`live` 会移动，修复时按实际客户端构建核对。TOC 中列出的接口号只表示目标范围。

## 离线复现与打包

以下命令在仓库根执行。动态测试仅依赖 Lua 标准库和仓库中的模拟器。静态检查另需 Python 3、Bison、Flex 和 C 编译器，可在带相应工具的 POSIX 环境或 Windows 的 WSL 里运行。检查工具只在开发时使用。

`tests/commands.lua` 返回命令测试函数，依赖冒烟测试传入的模拟器、插件实例和断言函数。下面先检查模块入口，再通过完整冒烟测试执行命令和快捷面板的断言。仅驱动模式跳过该组断言。

```sh
lua -e "assert(type(dofile('tests/commands.lua')) == 'function')"
lua tests/smoke.lua
lua -e "TEST_DRIVERS=true" tests/smoke.lua
lua -e "NO_MODELS=true" -e "NO_ATLAS=true" tests/smoke.lua
python3 tests/check.py
lua tests/layout.lua
lua tests/empower.lua
lua tests/settings.lua
lua tests/pool.lua
lua tests/idle.lua
lua tests/crafting.lua
lua tests/stockbar.lua
lua tests/cast_audit.lua
lua tests/flight_audit.lua
lua tests/settings_audit.lua
lua tests/preview_audit.lua
lua tests/swipe.lua
lua tests/perf.lua
python tools/package.py
python tools/package.py --check dist/SkyCast-1.0.1.zip
```

1.0.1 使用 Lua 5.1 离线模拟。三组冒烟测试的断言有重叠，实际数量以脚本输出为准。

| 检查 | 当前基线 |
| --- | --- |
| 默认完整模拟 | 检查两个模型的文件 ID 与透明度、施法、充能和快捷面板 |
| 仅驱动 | 检查技能事件、受限数据和卸载监听。飞行模块跟踪回旋疾冲冷却，无增益查询 |
| 同时模拟模型和图集不可用 | 检查轻量扫光和图集缺失时的显示 |
| 设置页 | 2 个主标签、2 个字体与配色子页、68 个唯一字段、5 种预览，覆盖共用字段、选色、字体、坐标、拖动、战斗保护和撤销 |
| 安装包 | 核对 `dist/SkyCast-1.0.1.zip` 内 11 个文件与插件目录逐字节一致 |

`tools/package.py` 按 TOC 版本生成安装包。ZIP 根目录只有 `SkyCast/`，内含 8 个 Lua 脚本、`SkyCast.toc`、`README.md` 和 128 × 128 的 `SkyCast/Icon.tga`。正式服与 XPTR 使用同一份 ZIP。图标由 TOC 元数据引用，不列入 Lua 加载顺序。新增脚本时同步调整 TOC、`tests/check.py` 和 `tests/smoke.lua`。正式发布时核对版本号、标签、文档与安装包文件名。

## 内存与刷新测试

驭空术视图在首次显示时创建。实战和设置预览各自维护一套，关闭预览后不运行演示更新。共享充能条只有一处恢复亮边，随恢复格改变锚点。设置面板最多复用 24 行控件，控件回调在点击时读取当前字段。弹出菜单和选色器保留创建时的目标，切页时不能把旧值写到其他字段。

在取色器连续调整同一项目时，`ApplyColor(key)` 只更新相应的颜色。切换到不同的预览场景时，面板会重新布置预览。主条、计时器和坐标保持独立。施法图标的发光动画和流光模型容器首次使用时创建。双层模型有一层无法加载时，两层一起隐藏，改用轻量扫光。

`tests/perf.lua` 在独立 Lua 5.1 进程中测量模拟器创建的界面对象、回收后的 Lua 堆增量和一段时间内的技能查询次数。计数包含模拟控件本身，不能作为游戏客户端实际内存或显存。游戏内可在相同场景分别执行 `/skycast mem`，手动抽样。运行文件里没有定时内存检查或主动垃圾回收。

## 实机验收与故障定位

| 场景 | 预期与优先排查位置 |
| --- | --- |
| 登录、重载、打开设置 | `/skycast` 可以打开面板。若命令不存在，先看插件目录层级、TOC、加载时的第一条错误 |
| 预览有条无流光 | 在施法条页选读条或在驭空术页选高速，确认流光强度非零，再关闭三维模型。若轻量扫光正常，重点查 `V.scene`、文件 ID、镜头位置及裁剪父框 |
| 图标有光但不跟进度走 | 核对 `Cast:Begin` 中两个 `SetTimerDuration` 的对象与方向。分开检查上下裁切、像素吸附、填充遮罩与模型层级 |
| 预览正常但真实施法不正常 | 先查 `CastDriver.lua` 的事件参数、起止时间单位和状态匹配。验证急速变化、连续读条、移动打断与瞬发 GCD |
| 真实引导或蓄力 | 观察苦修黄绿色读条与遮罩同时回退。使用能蓄力的角色检查提前释放、满蓄保持及阶段分隔 |
| 飞行资源 | 起飞后使用一次冲刺和爬升，确认消耗同一组充能，并观察下一格恢复。高速与低速来回切换，落地和下坐骑分开验证 |
| 进入战斗 | 预览与拖动框自动退出。检查不可打断提示和受限值，确认无脚本报错、界面污染或残留时间 |
| 不同 UI 包与缩放 | 拖动两条、单独缩放、重载并比对位置。原生界面与整合包分开测试，确认是否有重复施法条 |

建议为每个实机问题保留客户端构建号、职业和法术、触发步骤、是否仅战斗复现、`models / flow / proc / glow` 设置、截图或首条错误，以及修复后复查结果。确认模型尺寸前优先改视图参数，真实事件异常优先改驱动。不要用预览截图作为正式服测试通过的证据。
