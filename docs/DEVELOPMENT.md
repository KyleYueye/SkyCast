# SkyCast 制作过程与开发交接

基线为 [KyleYueye/SkyCast](https://github.com/KyleYueye/SkyCast) 的 1.0.0，目标是《魔兽世界》正式服 12.x。插件独立运行，无需 WeakAuras。**首次游戏客户端验收尚未进行。** 当前证据包括原配置参数、离线语法检查、事件与控件模拟、ZIP 内容校验。

## 游戏电脑上的第一轮工作

1. 在克隆后的仓库根目录打开 Codex。检查 `git status --short` 和 `SkyCast/SkyCast.toc`，记录游戏的实际版本与插件加载路径。游戏内可用 `/dump GetBuildInfo()` 查看版本、构建号和接口号。
2. 将仓库内层 `SkyCast/` 放到 `_retail_/Interface/AddOns/` 下。游戏最终读取的文件应为 `_retail_/Interface/AddOns/SkyCast/SkyCast.toc`。如果已有同名目录，先核对版本和差异，保留本地改动与设置。修改仓库副本后要同步到客户端实际读取的目录。
3. 进入游戏后在非战斗状态输入 `/skycast test`。先观察一个完整的 9 秒循环，依次检查惩击、苦修、火焰吐息。每段演示时间为 3 秒，预览从第一段开始后约 0.7 秒切入。上方飞行条持续模拟高速状态。
4. 保持同一 UI 缩放，分别测试 `/skycast style`、`/skycast flow 0.6` 和 `/skycast models`。每次只改一个选项。先确认两条共用流光，再看图标光效和遮罩。用 `/skycast lock` 退出演示。切换命令会写入设置，结束时可以用面板恢复原选项。
5. 实际读条、引导、打断、蓄力并骑乘飞行。演示通过只能证明视图能画出来，真实事件、受限值、实际模型加载和特定天赋还要分别核验。

若排错时需要显示 Lua 异常，先用 `/dump GetCVar("scriptErrors")` 记下原值，临时用 `/console scriptErrors 1` 并 `/reload`。记录最先出现的错误及堆栈，结束后恢复原值。不要把整份个人配置、聊天、角色或账号信息提交到仓库。

## 需求如何确定

最早的参照是牧师主播于笙在 2025 年视频中使用的施法界面。惩击的左图标有金色爆闪，苦修换成青色光效。图标比主条高，独立于主条，原始方图上下有裁切，图标内还有一条与主条同步的进度边界。这几项组合比单看橙蓝配色更容易认出目标。

后来在 [NGA 原帖，tid 40699197](https://bbs.nga.cn/read.php?tid=40699197) 找到了施法和驭龙术两组效果。实现时将配置按数据读取，比较了以下四份导出。原帖也列出了 [施法条的 Wago 参考](https://wago.io/9IMoSQ1oP) 和 [驭龙术的 Wago 参考](https://wago.io/nFopWlIoQ/13)。

| 配置 | 子部件数 | 用途 |
| --- | ---: | --- |
| `CAST` | 19 | 读取图标、进度层、三类模型、主条和公共冷却条参数 |
| 早期 `Liroo - Dragonriding` | 33 | 比较初始速度条模型与后续版本 |
| 楼主 11 月版 `馭龍術狀態欄` | 50 | 作为紫青渐变、金属饰件、飞行光效和资源布局的参照 |
| [356 楼修订版](https://bbs.nga.cn/read.php?tid=40699197&topid=850250467&page=18#pid850250467Anchor) | 38 | 参考共享充能和替换后的第二层流光 |

最后一项明确的设计改动是**把驭龙术速度条内的双层动态流光也用到施法条上**。原施法配置的第一层有偏移和旋转，本版选择两条共用飞行参数。保留读条的橙金底色、引导的蓝色及蓄力分段，不把施法条染成飞行条的紫青色。两条的缩放与位置可以分别调整。

网页曾用于比较动效方向，使用程序绘制的近似效果。实机对照应以原帖动图、上述参数和游戏截图为准。仓库不含网页、第三方 WA 串、原始录像或客户端资源。插件通过文件 ID 和图集名请求客户端资源，Lua 逻辑独立编写。原 WA 另有鼠标跟随圆环和主手攻击计时，1.0.0 未移植这两项。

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
| 2 | [CastView.lua](../SkyCast/CastView.lua) | `effects`、`colors`、`setupStages`、`Cast:Begin`、`Cast:GCD` 控制施法外观和时间显示 |
| 3 | [FlightView.lua](../SkyCast/FlightView.lua) | `crest`、`vigorBand`、`windBand`、`charges`、`timers`、`Flight:Flight` 绘制资源和装饰 |
| 4 | [CastDriver.lua](../SkyCast/CastDriver.lua) | `readCast`、`matches`、`readGCD` 处理玩家施法事件和公共冷却 |
| 5 | [FlightDriver.lua](../SkyCast/FlightDriver.lua) | `charges`、`aura`、`readFlight`、`refresh` 负责飞行状态、充能、光环和冷却 |
| 6 | [Core.lua](../SkyCast/Core.lua) | `defaults`、`stockBar`、`anchor`、`live`、`previewFrame`、`options` 和聊天命令 |

事件流为“游戏事件 → Driver 读取客户端 → View 更新控件”。预览时 `live` 暂停将真实状态送到视图，`previewFrame` 直接提供演示数据，真实驱动仍跟踪游戏。退出时重新读取客户端，进战斗时自动收起设置与拖动框。不要用演示数值修补真实驱动。

### 施法与图标遮罩

尺寸为 UI 逻辑单位。以玩家施法主条中心为原点，X 向右、Y 向上。

| 元素 | 尺寸与位置 | 实现要点 |
| --- | --- | --- |
| 主条 | 240 × 25，中心 (0, 0) | 左边法术名，右边剩余时间与总时间，正常读条为橙色，引导为蓝色 |
| 独立图标 | 48 × 36，中心 (−160, 0) | 图标右缘与主条左缘相距 16。`SetTexCoord(0.075, 0.925, 0.18125, 0.81875)` 保持宽高比例 |
| 图标内遮罩 | 48 × 34，与图标同中心 | 半透明渐变叠加，亮边跟随填充端点 |
| 公共冷却 | 220 × 2，中心 (0, −25) | 追踪法术 61304，总时长和剩余时间分别显示在两边 |
| 不可打断提示 | 35 × 45，中心 (137.5, −2) | 白边和 `UI-CastingBar-Shield`，与普通黑边区分 |

普通施法、引导和蓄力分别尝试 `UnitCastingDuration`、`UnitChannelDuration` 和 `UnitEmpoweredChannelDuration("player", true)`。`Cast:Begin` 把同一计时对象传给主条与遮罩的 `SetTimerDuration`。读条和蓄力用 `ElapsedTime`，引导用 `RemainingTime`。只有可读的起止时间才用于数值回退和延迟色块。施法时间是毫秒，GCD 起点和时长是秒，换算位置见 `CastView.lua`。

收到延迟、引导更新或蓄力更新时重读施法。结束与失败事件优先匹配 `castBarID`，可读的施法 GUID 作后备，避免上一发的 STOP 误关新读条。蓄力分隔线累加 `UnitEmpoweredStagePercentages` 的各段占比，包含最大蓄力保持段。当前 `Cast:Finish` 直接隐藏，成功或失败都没有独立尾动画。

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

| 叠层 | 模型文件 ID | 透明度 |
| --- | ---: | --- |
| 两个版本共用底层 | 328500 | `0.60 × flow` |
| 楼主版第二层，默认 | 2006342 | `1.00 × flow` |
| 356 楼版第二层 | 4703548 | `1.00 × flow` |

两个第二层互斥。施法开始即启用流光，飞行速度条需要 `fast` 为真且有填充。`/skycast flow 0` 关闭条内流光，图标粒子可以保留。`/skycast models` 关闭三维模型，改用两组平移扫光。`/skycast style` 在关闭模型时先重新启用模型，再次执行才切换版本。

`V.scene` 按需创建 `PlayerModel` 并加载文件 ID。创建或配置明确失败时，`V.flow` 会使用轻量扫光。若客户端接受调用但模型没有像素输出，离线测试和这条回退逻辑都可能看不出来。重复检查时注意 `slot.failed` 会缓存失败，`/reload` 可以重新初始化。

### 驭龙术

主条 320 × 27，紫色过渡到青色。原始前进速度单位为码/秒，文本百分比为 `speed × 100 / 7`。填充比例等价于把 `(speed − 20) / 80` 限制到 0 至 1。低速时有数字而填充为空是原刻度的结果。无读数时先区分静止、低速、数据受限和未进入驭龙术状态。

| 状态 | 来源 | 1.0.0 显示逻辑 |
| --- | --- | --- |
| 是否显示 | `C_PlayerInfo.GetGlidingInfo()` | 可滑翔或正在滑翔时显示。空中约 50 ms 一次、地面骑乘约 150 ms 一次，不活跃时移除轮询 |
| 共享充能 | 冲刺 372608，爬升 372610 后备 | `C_Spell.GetSpellCharges` 读取当前与上限，最多画六格。数据受限时显示横线 |
| 重新振作 | 425782 | 三个紫球，下一层以局部填充显示恢复进度 |
| 快意翱翔、贴地飞掠 | 377234、404184 | 控制加速边框、双层流光、下沿光效和花纹 |
| 静电能量 | 418590 | 最多十颗菱形，配合旋转急冲冷却控制提示 |
| 旋转急冲 | 361584 | 以可读冷却时间显示箭头与秒数 |
| 青铜时间锁 | 375585 光环、374990 冷却 | 优先显示已生效光环的剩余时间，否则看冷却 |
| 向上爬升 | 372610 施法成功事件 | 当前使用固定 3 秒的演示性提示时长，实机应核对 |

### 受限数据与设置

- `FlightDriver.lua` 会在相应接口可用时检查 `C_Secrets`、`issecretvalue` 和 `canaccesstable`。遇到受限值时清空相应可用标志，不保留旧层数。对于施法名称、图标和时间，能直接交给原生控件显示的值尽量不在 Lua 里做运算或判断。
- `SkyCastDB` 是账号级 SavedVariables。默认开启两条、GCD、延迟区、模型与隐藏系统玩家施法条。`flow=1`、`alternate=false`，两个缩放都是 1。相对屏幕中心，施法默认 (0, −265)，飞行默认 (0, −132)。缩放范围 0.5 至 2。
- `stockBar` 只在非战斗状态调整 `PlayerCastingBarFrame`。保留系统飞行界面和第三方 UI 的独立施法条。出现两根条时先定位另一根的来源。
- 接口变更时可从 [暴雪界面源码镜像的生成文档](https://github.com/Gethe/wow-ui-source/tree/live/Interface/AddOns/Blizzard_APIDocumentationGenerated) 查 `UnitDocumentation.lua`、`SimpleStatusBarAPIDocumentation.lua`、`LuaDurationObjectAPIDocumentation.lua` 和 `SpellSharedDocumentation.lua`。`live` 会移动，修复时按实际客户端构建核对。TOC 中列出的接口号只表示目标范围。

## 离线复现与打包

以下命令在仓库根执行。动态测试仅依赖 Lua 标准库和仓库中的模拟器。静态检查另需 Python 3、Bison、Flex 和 C 编译器，可在带相应工具的 POSIX 环境或 Windows 的 WSL 里运行。检查工具只在开发时使用。

```sh
lua tests/smoke.lua
lua -e "TEST_DRIVERS=true" tests/smoke.lua
lua -e "NO_MODELS=true" -e "NO_ATLAS=true" tests/smoke.lua
python3 tests/check.py
python tools/package.py --check packages/SkyCast-1.0.0.zip
python tools/package.py
```

本次在隔离的 Fengari 环境中按仓库路径执行模拟脚本，另用 Lua 5.1 语法检查器检查源码。下列数字来自不同运行，覆盖有重叠。

| 检查 | 当前基线 |
| --- | --- |
| 默认完整模拟 | 266 项断言通过，含模型 ID、强度、计时方向、状态切换和 17 个面板按钮 |
| 仅驱动 | 55 项断言通过 |
| 同时模拟模型和图集不可用 | 214 项断言通过 |
| 静态语法与 TOC | 6 个插件 Lua 文件、3 个模拟 Lua 文件及加载顺序通过 |
| 安装包 | `packages/SkyCast-1.0.0.zip` 内 8 个文件与插件目录逐字节一致 |

`tools/package.py` 读取 TOC 版本、脚本清单和插件说明，生成 `dist/SkyCast-<版本>.zip`。修改源码后，历史包与工作树可能不同。先决定是否发布新版本，再更新版本号、文档与对应安装包。`tests/check.py` 同时核对固定的脚本加载顺序，新增文件时同步调整它和 `tests/smoke.lua`。

## 实机验收与故障定位

| 场景 | 预期与优先排查位置 |
| --- | --- |
| 登录、重载、打开设置 | `/skycast` 可以打开面板。若命令不存在，先看插件目录层级、TOC、加载时的第一条错误 |
| 预览有条无流光 | 确认强度非零，分别切换样式和模型。若轻量扫光正常，重点查 `V.scene`、文件 ID、镜头位置及裁剪父框 |
| 图标有光但不跟进度走 | 核对 `Cast:Begin` 中两个 `SetTimerDuration` 的对象与方向。分开检查倾斜裁切、填充遮罩、模型层级 |
| 预览正常但真实施法不正常 | 先查 `CastDriver.lua` 的事件参数、起止时间单位和状态匹配。验证急速变化、连续读条、移动打断与瞬发 GCD |
| 真实引导或蓄力 | 观察苦修蓝条与遮罩同时回退。使用能蓄力的角色检查提前释放、满蓄保持及阶段分隔 |
| 飞行资源 | 起飞后使用一次冲刺和爬升，确认消耗同一组充能，并观察下一格恢复。高速与低速来回切换，落地和下坐骑分开验证 |
| 进入战斗 | 预览与拖动框自动退出。检查不可打断提示和受限值，确认无脚本报错、界面污染或残留时间 |
| 不同 UI 包与缩放 | 拖动两条、单独缩放、重载并比对位置。原生界面与整合包分开测试，确认是否有重复施法条 |

建议为每个实机问题保留客户端构建号、职业和法术、触发步骤、是否仅战斗复现、`models / alternate / flow` 设置、截图或首条错误，以及修复后复查结果。确认模型尺寸前优先改视图参数，真实事件异常优先改驱动。不要用预览截图作为正式服测试通过的证据。
