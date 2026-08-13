# v003 E6 无 4 mF 失稳根因与静态修复

## 状态

E6 并未卡住。它从 0 连续运行到 0.9 s，耗时 43,447.55 s（12.07 h）后正常
结束，但性能判定失败。批处理结束后残留的两个 MATLAB 进程在 10 s 复核期
内 CPU 完全不增长，结果文件时间戳也不再变化，因此不是仍在推进的仿真。

本轮遵守“失败后不再反复跑 12 h 全模型”的约束，只进行全量源码审计、历史
数据分析、单元测试和编译级快速检查。

## 失败顺序

| 事件 | 首次时间 |
|---|---:|
| `sum(Vpri)` 离开 19–21 kV | 0.387549 s |
| LVdc 离开 792–808 V | 0.434929 s |
| Vpri 模块标准差超过 150 V | 0.451167 s |
| 单模块 Vpri 越过 0.7/1.3 pu | 0.451903 s |

总 C1 端电压先下降，LVdc 随后失稳，模块间离散最后出现。因此根因不是负载
电流、LVdc C2 或 DAB 模块均压首先失效，而是 MMC 到 C1 串联端的总能量通道
先失去恢复作用。

## 根因

第一次无 4 mF 静态修复使用：

```matlab
VhalfPhysical = 0.5*sum(abs(Vpri));
vArmUpper = VhalfPhysical - vAc + vCirc;
vArmLower = VhalfPhysical + vAc + vCirc;
```

代入公共电流驱动项可得：

```text
Vdc - vArmUpper - vArmLower = -2*vCirc
```

这使实际 C1 总电压相对 20 kV 的偏差不再产生恢复作用。改回标称 C1 端参考：

```text
Vdc - vArmUpper - vArmLower = Vdc - 20000 - 2*vCirc
```

注意：`Vdc` 仍是 `sum(Vpri)`，20 kV 也是 C1 串联端的物理工作点。这里没有
使用已删除的并联 4 mF 电容，没有重建其能量状态，也没有加入 PI。

## 修复范围

1. 桥臂公共中心、AC 电压候选限幅、环流候选限幅、均压限幅和启动斜率初值
   统一使用 `VhalfCommand=10000 V`。
2. 实际 `sum(Vpri)` 继续进入物理功率、C1 能量、公共电流前馈和桥臂候选的
   电路方程。
3. 保留 E6 已证明有效的 raw arm-current constraint-first guard；E6 正式全采样
   raw peak 为 1167.46 A，小于 1.2 kA。
4. DAB `pBal` 改为严格零和且逐模块有界的投影。该算法已在独立 24 模块
   全开关模型的 C2=720 uF 和 420 uF 工况通过。
5. 不修改 MPC 权重，不修改 C1/C2，不恢复专用 MVDC 电容，不启动新长仿真。

## 快速验证

修复后的控制器已同步进生产无 4 mF 模型。源码与 Stateflow 主体 SHA-256 均为
`a1fb188067eaf4cb3e3bd743975d39da2c751b0f5f631f4188be08fe46f7019e`。

- 相关 MATLAB 测试：31 passed，0 failed，0 incomplete。
- 250 us 连续编译烟雾测试：49.49 s 完成，raw arm peak 183.94 A，DAB 尚未
  接通，故只证明模型和内嵌控制器可执行。
- 退役变量静态审计：活动源码命中 0，模型专用电容块 0，Stateflow 遗留参数 0。
- powergui 仍报告 `RCOND=9.77e-18` 与 `1.72e-17` 的病态矩阵警告；该数值风险
  未解决，不能隐藏。

## 4 mF 退役核查

活动控制器、任务能量管理器、初始化、plant 配置和 runner 中下列变量命中均
为零：

```text
FF_MvdcBufferCap, Cmvdc, wMvdc, dEMvdc, VdcRefTask, pGridVdcCtrl
```

模型中 `MVDC_Buffer_Capacitor` 块数为零。`DBG(64)` 与 `DBG(225)` 仅保留零值
日志占位，不参与控制或指标判定。

## 当前证据边界

E1 证明无专用 4 mF 拓扑在固定 20 kV 公共中心下可以保持 LVdc 约
797.917–802.124 V，但其正式 raw arm peak 为 1222.86 A。E6 证明新 guard 可将
raw peak 降至 1167.46 A，但实时 C1 中心会使系统失稳。当前静态修复组合了
两者中有证据支持的部分，尚未经过新的 0.9 s 全模型动态验证，不能称为基线
或 paper-ready。

LVdc C2 的独立 DAB 全开关结果为：720 uF 时 798.164–801.501 V，420 uF 时
797.652–802.426 V，均满足 792–808 V。完整 SST 的最小 C2 仍未确定。
