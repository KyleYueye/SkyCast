# SkyCast

魔兽世界正式服 12.x 的独立玩家施法条和驭龙术条。沿用同一套双层流光，读条时图标发金光，引导时切换为青色，蓄力时显示红色光效和阶段刻度。无需 WeakAuras。

**当前版本 1.0.0** 已通过离线模拟，游戏内画面和战斗行为待实测。

## 开始使用

1. 打开 [SkyCast-1.0.0.zip](packages/SkyCast-1.0.0.zip)，点击下载原始文件。解压至游戏目录的 `_retail_/Interface/AddOns/`。
2. 确认文件路径为 `_retail_/Interface/AddOns/SkyCast/SkyCast.toc`。如果下载的是整个仓库，只需复制含 TOC 的内层 [SkyCast](SkyCast/) 文件夹。
3. 进游戏输入 `/skycast test` 同时预览两条。输入 `/skycast` 打开设置面板，或用 `/skycast unlock` 拖动、`/skycast lock` 锁定并退出预览。

[使用说明与全部命令](SkyCast/README.md) · [制作过程与开发交接](docs/DEVELOPMENT.md) · [Codex 入口](AGENTS.md)

## 在另一台电脑继续开发

克隆私有仓库后，在仓库根目录打开 Codex。先读 `AGENTS.md` 和 `docs/DEVELOPMENT.md`。第一次实机验证优先看图标遮罩、双层流光的裁剪和真实飞行充能。

```sh
git clone https://github.com/KyleYueye/SkyCast.git
cd SkyCast
```

| 目录 | 内容 |
| --- | --- |
| `SkyCast/` | 插件运行文件、TOC、使用说明 |
| `docs/` | 原配置取舍、实现路线、模型参数和实机调试清单 |
| `tests/` | 模拟客户端、事件回放、交互检查与静态语法检查 |
| `tools/` | 本地 WA 外观参数检查和安装包构建工具 |
| `packages/` | 已打包的安装版本 |

```sh
lua tests/smoke.lua
python tools/package.py
```

打包脚本只读取 TOC 中列出的 Lua 文件、TOC 本身和插件说明，写入 `dist/`。游戏运行不需要 Python 或独立 Lua 解释器。原始 WA 导入串、网页预览及游戏美术资源不随仓库分发。
