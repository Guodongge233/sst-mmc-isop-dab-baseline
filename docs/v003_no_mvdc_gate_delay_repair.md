# v003 无 4 mF 桥臂门极延迟根因修复

## 结论

本轮没有修改电容、MPC 权重、负载或 DAB 控制。根因是桥臂候选 MPC 按“候选电压立即生效”预测电流，但 Stateflow 到电气网络存在一个 `1 us` 门极执行周期。对 `4 uH` 公共驱动模态而言，一个约 `1.1 kV` 模块电压可在一拍内改变约 `275 A`，因此这个输入延迟不能忽略。

修复后，控制器先使用上一拍已排队的上下臂插入电压预测执行时刻状态，再评价当前候选。预测同时覆盖：

- 线电流；
- 公共环流；
- 上、下桥臂原始电流峰值；
- 上、下桥臂 FBSM 能量。

候选排序仍保持“电流硬约束、能量硬约束、跟踪代价”的原有顺序，没有通过调权重掩盖问题。

## 4 mF 排除证据

生产路径为：

- 模型：`models/TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap.slx`
- 控制器：`controllers/SST_Controller_v003_repaired.m`
- 候选核心：`controllers/v003_phase_arm_pair_candidate_core.m`

`audit_v003_no_mvdc_controller(false)` 结果：

| 检查项 | 结果 |
|---|---:|
| 专用 MVDC 电容块 | 0 |
| 有效源码中的退役 4 mF 变量命中 | 0 |
| Stateflow 退役参数 | 0 |
| C1 原边电容 | 720 uF/模块 |
| C2 LVdc 电容 | 720 uF/模块 |
| 控制器与嵌入 Chart body | 一致 |

`vdcEst=sum(abs(Vpri))` 和 `wVpri=sum(0.5*C1*Vpri.^2)` 是仍然存在的 24 个 C1 串联端口测量，不是被删除的 4 mF 支路。

## 根因证据

### 公共能量指令没有被执行

E24 的 `30–50 ms` 窗口中：

| 量 | 数值 |
|---|---:|
| 公共环流参考均值 | 4.9944 A |
| 1 ms 环流观测值均值 | 0.00855 A |
| 观测值到参考 RMS 误差 | 10.285 A |
| 参考对应的预测 MMC DC 功率 | -301.5 kW |
| 实际 MMC DC 功率 | +10.1 kW |

因此上层能量 MPC 已经输出最大 `+5 A` 修正，但底层开关候选没有执行它。该问题先于任何能量权重调整。

### 电抗器与输入延迟

模型 `get_param` 证据为 `L=5 mH`、`M=4.998 mH`。上下桥臂正电流穿过两绕组的方向相反，因此控制器采用：

```text
L_circ_voltage = L-M = 2 uH
L_common_drive = 2(L-M) = 4 uH
```

这与互感块按绕组正端定义互感符号的方程一致。参考资料：[MathWorks Mutual Inductor equations](https://www.mathworks.com/help/sps/ref/mutualinductor.html)。

原候选只计算：

```text
i(k+1) = i(k) + Ts/Lz * u_candidate(k)
```

真实执行时序需要计算：

```text
i(k+2) = i(k) + Ts/Lz * (u_queued(k) + u_candidate(k))
```

其中 `u_queued=Vdc-vUpperQueued-vLowerQueued`。

### 离线反事实回放

平衡 `20 kV / 1097 V / 4 uH / 1 us` 量化植物，环流参考为 `5 A`：

| 回放 | 平均环流 | RMS 误差 | 峰值 |
|---|---:|---:|---:|
| 无输入延迟 | 4.977 A | 79.17 A | 142 A |
| 一拍延迟、旧预测 | -36.736 A | 138.24 A | 279 A |
| 一拍延迟、排队输入补偿 | 4.977 A | 79.17 A | 142 A |

简单线性电流外推会进一步恶化偏置；有效修复必须显式建模排队开关输入。

## E21-E25 公平同窗比较

全部比较使用连续启动的 `30–50 ms` 窗口。E21、E23、E24 是历史诊断，E25 是当前修复。

| 指标 | E21 原始严格公平 | E23 观测器+宽公平 | E24 观测器+严格公平 | E25 延迟补偿 |
|---|---:|---:|---:|---:|
| raw arm peak, 0–50 ms | 364.51 A | 375.13 A | 307.12 A | 130.16 A |
| 相能量差 RMS | 1186.6 J | 1017.1 J | 982.45 J | 8.392 J |
| 上下臂能量差 RMS | 1473.3 J | 1773.2 J | 1627.0 J | 11.301 J |
| 六臂能量差 RMS | 1690.8 J | 1891.1 J | 1843.3 J | 13.742 J |
| 模块内最大标准差 | 14.142 V | 23.281 V | 15.142 V | 0.0544 V |
| FBSM min/max | 1054.4/1143.5 V | 1059.2/1154.5 V | 1056.0/1150.1 V | 1096.6/1097.4 V |
| 候选电流越限 | 0 A | 0 A | 0 A | 0 A |
| 候选能量越限 | 0 J | 0 J | 0 J | 0 J |
| Hamming 最大值 | 1 | 2 | 1 | 1 |

E25 相比 E24：原始桥臂峰值下降 `57.6%`，相能量差 RMS 下降 `99.15%`，上下臂能量差 RMS 下降 `99.31%`。

## E25 验证

Case：`E25_no_mvdc_delay_comp_50ms`

| 指标 | 结果 |
|---|---:|
| 仿真范围 | continuous 0–0.05 s |
| DAB/负载 | off/off |
| runtime | 143.56 s |
| raw arm peak | 130.155 A at 0.206 ms |
| 正常窗桥臂采样峰值 | 1.347 A |
| 三相 RMS 不平衡率 | 0.113% |
| 负序比 | 0.818% |
| FBSM min/max | 1096.6/1097.4 V |
| 相能量差 | 8.165 J |
| 上下臂能量差 | 11.243 J |
| FBSM 能量斜率 | -3.189 kW |
| C1 串联端电压均值 | 19.746 kV |
| C1 串联端电压 Vpp | 4.675 V |
| LVdc | 798.890–799.334 V |
| 硬约束 | PASS |
| 总 case pass | FAIL，仅空载 PF assertion |

空载时 `Iline_rms=0.0679 A`、`Pgrid=143.6 W`，PF 门槛没有性能判别意义。该 case 的物理硬约束、功率边界、功率账本和电流平衡均通过。

## 测试与哈希

```text
audit_v003_no_mvdc_controller(false): PASS
related MATLAB tests: 43 passed, 0 failed, 0 incomplete
controller SHA-256: 403005db6d610cbe306021570f7ead72d086f8698cea725e7dcecbc08775f123
model SHA-256:      75b49b87c9e8f6567cb8e4458ee00daaffb92b524202562af6848cdedecb40be
chart SHA-256:      662ea783dc42492ca3d25e157148a81c8897c33220340ee0c82396a0db5f8405
```

## 结果路径

- `results/repaired_v003/E25_no_mvdc_delay_comp_50ms/`
- `results/repaired_v003/no_mvdc_observer_fairness_isolation/observer_fairness_isolation.csv`
- `results/repaired_v003/no_mvdc_observer_fairness_isolation/observer_fairness_isolation.png`
- `results/repaired_v003/no_mvdc_circulating_execution/`

## 未解决问题

- E25 仅验证到 `50 ms`，且 DAB 与负载关闭，不能称为完整 no-4mF 基线。
- 需要一次 `0–0.12 s` 连续运行，确认能量误差不会在更长时间重新积累。
- 通过 0.12 s gate 后，才允许恢复 DAB/负载并冻结 720 uF 基线。
- 720 uF 基线冻结前，不开始 LVdc C2 的 100 uF 步进全模型验证。
- SPS 网络仍报告 `RCOND=9.77e-18` 与 `1.72e-17`，这是尚未消除的数值风险。
