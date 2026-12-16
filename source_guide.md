# 圣弥村遭遇战开发与验证

Godot 4.7.2，兼容渲染器，固定模拟步长 0.1 秒。唯一主场景为 `game/main.tscn`。菜单镜头只观察初始队员，点击开始后才推进模拟。运行中的队伍、目标和救护均由同一个模拟实例维护。

- `game/src/simulation.gd` 的 `start` 直接按两方各四个单位创建编制。三班步兵收到村口目标，第四个单位由 `aid_follow.gd` 和 `relief.gd` 接管。
- `coordination.gd` 在每次移动之前读取双方在队人员位置。以目标分组，决定各班何时跟进、停下和交接，单独下达的目标可独立执行。每方只有一个突入名额。队长资格、成员状态、友班进度和目标争夺都会影响决定，路线受阻时会撤销突入。
- `contact.gd` 与移动间距分开判断目标是否可见。近距离也走 `shot_landing.gd` 的落点判定。地图距离和概率都是游戏参数。
- `roadside.gd` 给石墙和柴垛提供共用的位置数据。`behavior.gd` 索引可达位置，`cover_corner.gd` 预留墙角侧移所需的空间，管理贴墙、侧移、探身和收回，以及树旁、低掩体的姿态和方向遮挡。开火前再次检查实际位置与视线。
- `partner_motion.gd` 从正在交替移动的班里选择一对队员，保存示意和回应的时间。动作可被受伤、救护、避弹或队伍重整中断。`posture.gd` 采样动作，`ranks.gd` 将插值后的姿态传给近景和远景着色器。
- C 键跟拍只读取本方队员正在进行的动作。跟拍切换当前选中的班组，不消耗模拟随机数，不覆盖目标。
- `area_order.gd`、`squad_relay.gd` 和 `near_miss.gd` 管理区域任务、人员轮换和避弹反应。相机与播放速度不干预这些计算。
- `main.gd` 和 `hud.gd` 处理输入、视角及对局读数。重开会创建新模拟，同一开局与同一输入可重现结果。新一局使用下一个随机种子。
- `make_map.py` 和 `make_winter.py` 生成村庄与冬季场景数据，导入工程时无需运行。保留的独立车辆素材和制作工具没有接入遭遇战。

## 射击、散开和翻墙

- `shot_pose.gd` 根据已经发生的接触、位移、姿态和掩体选取全身动作。用同一时钟混合骨架、特写镜头和视觉起点。Z 和 C 只切换观察对象。
- `contact_spread.gd` 处理行进中的新接触，结合现有掩体预约和相邻队员的去向调整个人目的地。原始目标在分散期间保留。
- `low_wall.gd` 管理围墙位置、顶面和翻越通道。原有石墙的高度表 `wall_caps.gd` 跟随 `make_map.py` 生成，路边石墙和柴垛使用 `roadside.gd` 的位置。柴垛可依托，翻越只适用于落点可用的低墙。
- `infantry_action_test.gd` 在无玩家输入的完整对局中核对六个班的分散、各姿势实际开火、翻越时禁火、墙顶高度、移动和穿墙。原有避弹、救护和占领测试保留。

## 从源码验证

在工程根目录执行以下命令。完整对局检查包含开局编制、班组轮换、实际占领、医疗组转运、重开一致性和胜负结算。

```sh
godot --headless --path game --import
godot --headless --path game --script res://src/verify.gd
for name in encounter_ui_test infantry_action_test cover_test coordination_test objective_test near_miss_test landing_test balance_test footing_test passage_test
do
    godot --headless --path game --script "$PWD/$name.gd"
done
```

`cover_test.gd` 验证墙角通道、位置互斥、低掩体方向遮挡、担架遇阻改道，以及一局中双方的探身、收回、射击视线和交接动作。`encounter_ui_test.gd` 还会核对 C 键切换镜头前后的目标、时钟与随机状态。

医疗组可能在原地救护。每个种子均要求双方医疗组接到任务、双方均有成功救护，另在多局中检查双方都完成过担架转运并救回伤员。独立测试还会检查双方在畅通路面上的担架转运与归队。

`coordination_test.gd` 验证缺少班长时持续保持距离、副班长接任与撤销、近处遭遇时自主分开、遮挡与打偏、救护完毕后恢复跟随，并运行一场无输入的完整遭遇战。测试中的局部初始状态只用于检查，不会创建额外的游戏场景。

## 导出

使用与编辑器版本相同的导出模板，按需选择 Linux 或 Web 预设。Web 使用单线程构建并通过 HTTP 服务加载。Linux 导出包可以在有图形环境时运行 `./West1944.x86_64 -- --check-install` 进行启动与镜头切换检查。
