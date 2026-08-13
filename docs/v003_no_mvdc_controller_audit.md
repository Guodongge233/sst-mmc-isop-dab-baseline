# v003 无专用 4 mF 电容控制器审计

## 审计结论

当前生产路径已经切换为：

- 模型：`models/TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap.slx`
- 控制器：`controllers/SST_Controller_v003_repaired.m`
- 初始化：`init/init_v003_repaired_defaults.m`
- 任务能量管理器：`controllers/v003_no_mvdc_task_energy_manager_core.m`

在这条实际执行路径中，专用 `MVDC_Buffer_Capacitor` 块数为 0，Stateflow
遗留参数数为 0，`FF_MvdcBufferCap/Cmvdc/wMvdc/dEMvdc/VdcRefTask/`
`pGridVdcCtrl` 的有效源码命中数为 0。`DBG(64)` 和 `DBG(225)` 仅作为兼容旧
日志宽度的零值墓碑，不参与任何候选代价、参考值或性能门槛。

这意味着被删除的 4 mF 电容已无法通过参数、能量目标、反馈电压或评估指标
影响当前模型。

## 不能删除的真实量

`vdcEst=sum(abs(Vpri))` 仍然保留。它不是已删除 4 mF 电容的电压，而是 24 个
DAB 原边 C1 串联后的真实 20 kV 端电压。对应真实储能为：

```text
W_Vpri = sum(0.5*C1*Vpri_j^2), C1 = 720 uF/module
```

同理，`FF_LvCapEstimate=24*C2` 是 24 个并联 LVdc C2 的等效电容。模型实际
映射已经核对并修正掩码文字：

| 参数 | 实际连接 | 标称值 |
|---|---|---:|
| C0 | 每个 FBSM 电容 | 1.8 mF |
| C1 | 每个 DAB 原边电容 | 720 uF |
| C2 | 每个并联 LVdc 电容 | 720 uF |
| 专用 MVDC 并联电容 | 已物理删除 | 0 |

因此，删除 `Vpri/wVpri` 会把真实 C1 储能误删，反而产生错误控制。

## 全控制器阅读发现的问题与修复

### 1. C1 串联端公共电压中心

第一次静态修复把六个桥臂中心改成了实时 `sum(abs(Vpri))/2`。历史 E4 的
单步反事实确实显示瞬时公共残差变小，但它没有包含闭环后的 C1 电压运动，
因此不能用于判断稳定性。E6 的 0.9 s 连续仿真已经否定了这个改法：

```text
实时中心：Vdc - (vu* + vl*) = -2*vCirc
标称中心：Vdc - (vu* + vl*) = Vdc - 20000 - 2*vCirc
```

实时中心把维持 C1 串联端约 20 kV 所需的恢复项直接消掉了。E6 中
`sum(Vpri)` 在 0.387549 s 先离开 19–21 kV，LVdc 在 0.434929 s 才越界，
Vpri 模块标准差在 0.451167 s 才超过 150 V，因果顺序与该机理一致。

修复后桥臂公共中心恢复为 `VhalfCommand=10000 V`，而实际端电压仍由
`vdcEst=sum(abs(Vpri))` 进入桥臂电流预测、能量测量和功率平衡。这个 20 kV
参考约束的是仍然真实存在的 C1 串联端，不是已删除的 4 mF 电容，也没有恢复
`Cmvdc/wMvdc/dE_MVDC` 或任何 PI 环节。

### 2. 耦合桥臂电抗器

模型参数证据为 `L=5 mH, M=4.998 mH`。旧代码将六个绕组当作独立 5 mH
计算磁能，并在不同控制层使用 6/15 us 等不一致泄漏电感。

现在统一为：

```text
L_circ_voltage = L-M = 2 uH
L_common_drive = 2(L-M) = 4 uH
W_pair = 0.5*L*(iu^2+il^2)-M*iu*il
```

历史 E4 的六桥臂磁能均值由错误公式的 287.93 J 修正为 64.14 J，峰值由
2969.05 J 修正为 218.60 J。磁能同时加入测量值和目标值，因此不再被当成
待充电的虚构电容储备。

### 3. AC 电流预测模型

由模型块参数推导：

```text
L_ac = Lo + (L+M)/2 = 3.3 mH + 4.999 mH = 8.299 mH
R_ac = 1 Ohm
```

joint alpha-beta MPC 和桥臂候选器现在都使用同一组 `8.299 mH/1 Ohm`，替换
了旧代码互相冲突的 `10 mH/0.25 Ohm` 与 `13 mH/0.25 Ohm`。

### 4. 桥臂候选安全约束

桥臂上、下插入数改为联合候选；在电流接近限制时允许扩大一档总插入数，
并对 `4/6/8 us` 共模等效电感做鲁棒预测。候选首先按 960 A guard 的硬违反
量排序，再按电流跟踪、环流、上下臂能量和动作量排序。未修改 MPC 权重来
掩盖故障。

### 5. 任务能量管理

新的 manager 只分配 FBSM 与 C1/Vpri 两个真实缓冲区：

```text
dE_task = dE_FBSM + dE_Vpri
```

DAB 仍是独立的 50 us 电压导向 FCS-MPC，任务长预测不直接注入 DAB 相移。
LVdc 电容只进入 DAB 电压能量预测，并由 runner 强制同步物理 C2 与
`FF_LvCapEstimate`，避免模型电容和控制器电容不一致。

### 6. DAB 模块功率再分配

生产控制器原先先逐模块限幅 `pBal_j`，再减去均值。减均值后可能再次突破
逐模块限幅。现改为与独立 24 模块开关验证相同的严格投影：

```text
sum(pBal_j) = 0
abs(pBal_j) <= Pbal_limit
```

该投影已在独立模型的 720 uF 与 420 uF C2 工况通过；它不会改变总 DAB
功率命令，只修正各模块之间的 C1 能量再分配。

## 验证记录

### E6 长仿真结果与停止条件

`E6_no_mvdc_current_controller_full_720uF` 连续运行 0–0.9 s，耗时
43,447.55 s（12.07 h），结果为 FAIL。按约定，此后不再用全模型长仿真试错。

| 指标 | E1 历史稳定无 4 mF | E6 实时中心失败 |
|---|---:|---:|
| task LVdc min/max | 797.917 / 802.124 V | 43.563 / 1159.909 V |
| task MVDC min/max | 19.618 / 20.510 kV | 8.422 / 25.835 kV |
| task Vpri std max | 28.16 V | 1847.58 V |
| AC 电流跟踪 RMS | 1.231 A | 56.999 A |
| raw arm peak（正式全采样指标） | 1222.86 A | 1167.46 A |

E6 说明新桥臂电流 guard 的确把正式 raw peak 压到 1.2 kA 内，但以实时 C1
中心运行时总电压先失稳，不能作为基线。当前修复只接受静态、单元和编译级
快速验证，尚未声明动态通过。

### 静态和单元测试

执行：

```matlab
audit_v003_no_mvdc_controller(true)
runtests({...no-MVDC, W0, W4, W5, W8, W9...})
```

上一版结果为 45 passed，0 failed，0 incomplete；当前根因修复完成后必须重新
运行并记录，不沿用该数字作为新版本通过声明。

核心证据：

| 检查项 | 结果 |
|---|---:|
| 有效源码退役变量命中 | 0 |
| 专用 4 mF 模型块 | 0 |
| Stateflow 遗留参数 | 0 |
| 控制器与内嵌 Chart body hash | 一致 |
| C1/C2 实际连接与掩码文字 | 一致 |

### 250 us 编译烟雾测试

Case：`E5_no_mvdc_static_repair_compile_smoke_250us`

结果：模型成功编译并连续执行；运行 38.92 s；负载和 DAB 尚未接入；raw arm
peak 为 183.94 A。此测试只证明当前模型/Stateflow 可执行，不代表满载性能。

SPS 在删除直流并联支路后仍报告病态矩阵：`RCOND=9.77e-18` 与
`1.72e-17`。既有 0.9 s 无 4 mF 仿真曾在相同拓扑下完成，但该警告仍是未
消除的数值风险，不能隐藏。

## LVdc C2 离线筛选

在启动下一次长仿真前，使用无专用 MVDC 状态的平均模型按每模块 100 uF
步进测试 `720,620,...,20 uF`。它复现当前 DAB 50 us 单模块一档候选、
1 ms LVdc 测量滤波、SPS 功率方程，并使用 E1 识别得到：

- DAB 路径增益 0.99266；
- 10-90% 上升时间 0.735 ms；
- 延迟 35.25 us；
- DAB 到 LV 能量增益 0.97348。

720 uF 标称点与已有 E1 全开关 LVdc 的校准 RMSE 为 0.936 V，残差范围为
`[-2.996,+3.641] V`。把这一区间作为保守残差包络后：

| C2/模块 | 等效 Clv | 平均模型 LVdc min/max | 残差包络 min/max | 1% 稳健判定 |
|---:|---:|---:|---:|---:|
| 720 uF | 17.28 mF | 797.77 / 802.18 V | 794.77 / 805.82 V | PASS |
| 620 uF | 14.88 mF | 797.51 / 802.92 V | 794.52 / 806.56 V | PASS |
| 520 uF | 12.48 mF | 797.38 / 802.70 V | 794.38 / 806.34 V | PASS |
| 420 uF | 10.08 mF | 796.48 / 803.66 V | 793.48 / 807.30 V | PASS |
| 320 uF | 7.68 mF | 795.59 / 804.67 V | 792.59 / 808.31 V | FAIL |
| 220 uF | 5.28 mF | 790.96 / 808.05 V | 787.96 / 811.69 V | FAIL |

因此，当前离线证据选择 **420 uF/模块** 作为唯一值得做全开关验证的边界点。
320 uF 只超出 0.31 V，说明它不是物理上确定失败，而是没有足够模型余量；
在没有全开关验证前，不能把 420 uF 写成最终最小值。

## 当前状态与下一步

当前修复可以提交到实验分支，但不得把它声明为动态基线。720 uF 的 E6 已按
约定触发停止长仿真的条件；在得到新的必要验证窗口前，只做代码审计、历史
数据反事实、独立 DAB 或编译级快速检查。LVdc C2 的 420 uF 仅为独立 DAB
全开关通过且离线筛选推荐的边界点，不是完整 SST 已验证的最小值。

## 结果路径

- `results/repaired_v003/no_mvdc_controller_audit/`
- `results/repaired_v003/no_mvdc_identification/`
- `results/repaired_v003/no_mvdc_lv_cap_screening/`
- `results/repaired_v003/E5_no_mvdc_static_repair_compile_smoke_250us/`
