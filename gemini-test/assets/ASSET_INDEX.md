# 美术资产目录索引（`res://assets/`）

> 由原 `asset/` 目录整理归档而成。原始动画 `.zip` 压缩包与 HTML 动效参考已备份至 `assets_src/`（已添加 `.gdignore`，Godot 不会扫描导入）。

## 目录结构与映射表

### 1. 场景背景（`assets/bg/`）
| 文件 | 原文件名 | 说明 |
| :--- | :--- | :--- |
| `bg_layer1_greenhouse.png` | `bg1.png` | 第 1 层（仿真生态温室）战斗背景 |

### 2. 角色与敌人静态立绘（`assets/sprites/`）
| 文件 | 原文件名 | 说明 |
| :--- | :--- | :--- |
| `hero_no37.png` | `gril.png` | 主角：第 37 号美少女 |
| `proxy_k00.png` | `robot.png` | 战斗替身：旧式护卫机 K-00 |
| `boss_flora.png` | `grand.png` | 第 1 层层主：首席园丁·芙洛拉 |
| `enemy_drone_orb.png` | `A1.png` | 球形悬浮观测/侦察无人机 |
| `enemy_saw_gardener.png` | `A2.png` | 独轮圆锯修剪园丁机 |
| `enemy_bio_pod.png` | `A3.png` | 悬浮温室培养舱怪 |
| `enemy_spider_pruner.png` | `A4.png` | 蒸汽发条蜘蛛剪刀机 |
| `enemy_cannon_tank.png` | `A5.png` | 披红布履带炮塔战车机 |
| `enemy_reanimated.jpg` | `暴走机骸.jpg` | 备份重启怪（暴走机骸）— *注：`.jpg` 无透明通道，接入前需去底转 PNG* |

### 3. 角色序列帧图集（`assets/sprites/anim/`）
每个子目录均已解压出 `spritesheet_1.png`、`spritesheet_1.json` 与 `spritesheet_1.godot.tpsheet`：
* 主角：`girl_idle/`、`girl_hit/`、`girl_work/`
* 替身 K-00：`robot_idle/`、`robot_atk/`、`robot_hit/`
* 层主芙洛拉：`boss_flora_idle/`、`boss_flora_atk/`

### 4. UI 与卡牌组件（`assets/ui/`）
* `panel_frame_9slice.jpg`（原 `panel_frame_9slice.png.jpg`，已修复双后缀）
* `button.jpg`、`card_frame.png`（原 `card.png`）、`ui_clean_ref.png`（原 `ui/简洁界面.png`）
* `card_cost_badge.svg`、`tag_opener.svg`、`tag_unique.svg`
* `map/`：`node_sheet.jpg`（原 `node.jpg`）、`road.jpg`
* `battle/`：共 21 个战斗 SVG 图标（能量球、牌堆、大招框/光晕、护盾、金币、5 类意图、7 类状态、水/火计数）

### 5. 遗物与芯片图标（`assets/relics/`）
* `chip_sheet.jpg`（原 `芯片.jpg`）
* `plugin_sheet.jpg`（原 `扩展插件.jpg`）
* `relic_icons.svg`（原 `遗物.svg`）
