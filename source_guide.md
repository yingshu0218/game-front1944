# 圣弥村遭遇战开发与验证

Godot 4.7.2，兼容渲染器，固定模拟步长 0.1 秒。唯一主场景为 `game/main.tscn`。菜单镜头只观察初始队员，点击开始后才推进模拟。运行中的队伍、目标和救护均由同一个模拟实例维护。

- `game/src/simulation.gd` 的 `start` 直接按两方各四个单位创建编制。三班步兵收到村口目标，第四个单位由 `aid_follow.gd` 和 `relief.gd` 接管。
- `coordination.gd` 在每次移动之前读取双方在队人员位置。以目标分组，决定各班何时跟进、停下和交接，单独下达的目标可独立执行。每方只有一个突入名额。队长资格、成员状态、友班进度和目标争夺都会影响决定，路线受阻时会撤销突入。
- `contact.gd` 与移动间距分开判断目标是否可见。近距离也走 `shot_landing.gd` 的落点判定。地图距离和概率都是游戏参数。
- `area_order.gd`、`squad_relay.gd` 和 `near_miss.gd` 管理区域任务、人员轮换和避弹反应。相机与播放速度不干预这些计算。
- `main.gd` 和 `hud.gd` 处理输入、视角及对局读数。重开会创建新模拟，同一开局与同一输入可重现结果。新一局使用下一个随机种子。
- `make_map.py` 和 `make_winter.py` 生成村庄与冬季场景数据，导入工程时无需运行。保留的独立车辆素材和制作工具没有接入遭遇战。

## 从源码验证

在工程根目录执行以下命令。完整对局检查包含开局编制、班组轮换、实际占领、医疗组转运、重开一致性和胜负结算。

```sh
godot --headless --path game --import
godot --headless --path game --script res://src/verify.gd
for name in encounter_ui_test coordination_test objective_test near_miss_test landing_test balance_test footing_test passage_test
do
    godot --headless --path game --script "$PWD/$name.gd"
done
```

`coordination_test.gd` 验证缺少班长时持续保持距离、副班长接任与撤销、近处遭遇时自主分开、遮挡与打偏、救护完毕后恢复跟随，并运行一场无输入的完整遭遇战。测试中的局部初始状态只用于检查，不会创建额外的游戏场景。

## 导出

使用与编辑器版本相同的导出模板，按需选择 Linux 或 Web 预设。Web 使用单线程构建并通过 HTTP 服务加载。Linux 导出包可以在有图形环境时运行 `./West1944.x86_64 -- --check-install` 进行启动与镜头切换检查。
