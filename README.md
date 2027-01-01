<p align="center">
  <img src="docs/skycast-0def94f0.png" width="100" height="100" alt="SkyCast 蓝紫双翼环抱金色星芒">
</p>

<h1 align="center">SkyCast · 施法条与驭空术</h1>

<p align="center">
  施法时看进度与蓄力阶段，飞行时看速度和技能冷却。
</p>

<p align="center">
  <a href="https://github.com/KyleYueye/SkyCast/releases/latest"><strong>下载最新版</strong></a> ·
  <a href="SkyCast/README.md">使用说明</a> ·
  <a href="CHANGELOG.md">更新记录</a> ·
  <a href="https://github.com/KyleYueye/SkyCast/issues">反馈问题</a>
</p>

SkyCast 是《魔兽世界》的独立插件。正式服 12.1.7 和 XPTR 12.2 共用一个安装包，无需 WeakAuras。两条可以分别开启，位置、大小、字体和颜色都能在游戏里调整。

## 安装

1. 下载 [SkyCast-1.0.1.zip](https://github.com/KyleYueye/SkyCast/releases/download/v1.0.1/SkyCast-1.0.1.zip) 并解压。
2. 将 `SkyCast` 文件夹放入正式服的 `_retail_/Interface/AddOns/` 或 XPTR 的 `_xptr_/Interface/AddOns/`。确认插件路径为 `AddOns/SkyCast/SkyCast.toc`。
3. 进入游戏，输入 `/skycast` 或打开 **Esc → 选项 → 插件 → SkyCast**。首次安装后如果插件列表里没有显示，重启客户端。

## 调整两条的位置

在 **施法条** 或 **驭空术** 的 **位置与尺寸** 中填写 X、Y 坐标。以屏幕中心为原点，向右和向上为正。也可以点 **拖动定位**，将两条移到合适的位置，再点 **锁定并返回设置**。

| 标签 | 显示内容 | 预览 |
| --- | --- | --- |
| **施法条** | 蓝紫读条、黄绿引导、逐阶段变亮的蓄力条、图标进度、不可打断盾牌、延迟区和公共冷却 | 读条、引导、蓄力 |
| **驭空术** | 从 0% 起算的速度条、六格充能、下方三颗复苏之风圆点和上方回旋疾冲冷却 | 低速 110%、高速 |

在各自页面点 **字体与配色** 可调整文字和渐变色。两页底部的 **三维模型** 和 **流光强度** 为共用设置。输入 `/skycast test` 在实际位置预览两条，输入 `/skycast lock` 退出。

## 验证与反馈

制造时重复显示施法条的问题已在游戏内验证修复。安装包已通过 Lua 5.1 离线模拟及文件校验。战斗中的蓄力换色、飞行充能恢复和模型效果仍需在游戏内核验。反馈问题时请附上客户端版本、复现步骤和首条 Lua 错误，隐去账号和角色信息。

[全部命令与外观致谢](SkyCast/README.md) · [开发与测试](docs/DEVELOPMENT.md)
