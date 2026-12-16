# 圣弥村遭遇战开发与验证

Godot 4.7.2，兼容渲染器，固定模拟步长 0.1 秒。唯一主场景为 `game/main.tscn`。菜单镜头只观察初始队员，点击开始后才推进模拟。运行中的队伍、目标和救护均由同一个模拟实例维护。

- `game/src/simulation.gd` 的 `start` 直接按两方各四个单位创建编制。三班步兵收到村口目标，第四个单位由 `plan_aid` 和 `relief.gd` 接管。
- `area_order.gd`、`squad_relay.gd` 和 `near_miss.gd` 管理区域任务、人员轮换和避弹反应。相机与播放速度不干预这些计算。
- `main.gd` 和 `hud.gd` 处理输入、视角及对局读数。重开会创建新模拟，同一开局与同一输入可重现结果。新一局使用下一个随机种子。
- `make_map.py` 和 `make_winter.py` 生成村庄与冬季场景数据，导入工程时无需运行。保留的独立车辆素材和制作工具没有接入遭遇战。

## 从源码验证

在工程根目录执行以下命令。完整对局检查包含开局编制、班组到达、医疗组转运、重开一致性和胜负结算。

```sh
godot --headless --path game --import
godot --headless --path game --script res://src/verify.gd
for name in encounter_ui_test objective_test near_miss_test landing_test balance_test footing_test passage_test
do
    godot --headless --path game --script "$PWD/$name.gd"
done
```

## 导出

使用与编辑器版本相同的导出模板，按需选择 Linux 或 Web 预设。Web 使用单线程构建并通过 HTTP 服务加载。Linux 导出包可以在有图形环境时运行 `./West1944.x86_64 -- --check-install` 进行启动与镜头切换检查。
