# 霓驰 NEON DRIFT

[进入网页版](https://ct-yx.github.io/neon-drift/) · [B 站 UP 主盒子姬的原视频与置顶评论](https://www.bilibili.com/video/BV1K5Sgz7Ef6/?#reply324341901969) · [署名与许可](https://ct-yx.github.io/neon-drift/credits/)

网页版改动源码公开，允许按 [PolyForm Noncommercial 1.0.0](LICENSE) 非商业使用。该协议仅适用于 ct-yx 有权授权的新增和修改代码。商业使用这部分代码需要另行授权。原工程、配乐、语音、字体、引擎与其他第三方内容保留各自授权。

## 操作

首次根据设备选择触屏或键鼠，已连接的手柄优先。设置里可选择自动、键鼠、触屏或手柄。自动模式跟随当前输入。

| 操作 | 键鼠 | 手机横屏 | Xbox / PlayStation |
|---|---|---|---|
| 转向 | A / D | 左右箭头 | 左摇杆或方向键 |
| 加速 | W | 按住油门 | RT / R2 |
| 氮气 | 空格 | 按住油门上滑 | X / □ |
| 制动 | S | 刹车 | LT / L2 |
| 暂停 | Esc | 右上角 | Start / Options |

对手难度默认中档。弱档保留少量追赶和让速。中档按正常车速独立比赛。强档会提前避障、更积极利用加速带，并选择出弯时机喷射氮气。中、强档均不按玩家速度补偿。领航提示沿用原版节奏。

首次进入菜单时自动测试渲染清晰度。普通屏幕以 45 FPS 为目标，高刷新率优先尝试 120 FPS。目标用于选档，实际帧率随场景和设备而变。手动清晰度优先。

## 构建与发布

本仓库提供网页版改动文件。由上方原视频置顶评论取得原工程，在含有 NeonDrift 与许可目录的工程根目录合并本仓库文件。保留原工程的其他文件和资源。使用 Godot 4.7.1 及对应 Web 导出模板。

```sh
mkdir -p Build/Web
godot --headless --path NeonDrift --editor --import
godot --headless --path NeonDrift --export-release Web "$PWD/Build/Web/index.html"
python3 tools/split_web.py Build/Web
python3 -m http.server 8776 --bind 127.0.0.1 --directory Build/Web
```

访问 http://127.0.0.1:8776/ 。分包脚本只对全新导出运行一次。基础包保留共用模型、纹理、音效、对白及菜单音乐。九个赛段按需加载配乐和可视化数据，终章包含结尾，无尽模式共用逐风外环包。部署使用 HTTPS。

将 Web 目录内容压缩为 `neon-drift-web.zip` 上传至 Release，再运行「发布试玩版」工作流并选择标签。也支持按字典序拼接的 `neon-drift-web.zip.part-*` 和校验文件 `neon-drift-web.zip.sha256`。

## 本机进度与驾驶引导

同一浏览器、同一站点下，网页版用 IndexedDB 保存章节解锁、成绩、连续闯关得分与用时、设置和引导确认。章节选择里标有「继续」的赛段从起点恢复，未完成赛段的临时得分不计入。另选赛段会开始新的连续闯关，已解锁章节和历史最佳成绩保留。清除站点数据会删除存档。

触屏与手柄首次启用时分别显示引导。左上角小地图在所有模式下显示附近路线，直道最多显示身后 300 米和前方 1000 米，弯道平滑放大至最多 1.35 倍。

## 时间回溯

驾驶中或撞毁后进入结算前按 R，回到本赛段约 3 秒前。连续驾驶不足 3 秒时使用最早的可用记录。回溯后重新积累记录，不能跨越赛段或读档。结算页的 R 仍用于重试。
