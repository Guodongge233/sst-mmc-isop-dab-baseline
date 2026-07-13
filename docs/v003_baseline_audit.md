# v003 Phase 0/1 Baseline Audit

生成日期：2026-07-13（Asia/Shanghai）

分支：`paper/v003-robust-task-energy-mpc`

冻结基点：`785ae30c63de6f221e5989f8fd4faba2fea73347`，标签 `v002-pr1-reference`

## 1. Gate status

| Gate | 状态 | 说明 |
| --- | --- | --- |
| v002 冻结与独立 v003 分支 | PASS | 原模型、controller 和历史结果未覆盖 |
| Phase 0 参数一致性脚本 | PASS | 230 行参数审计，无数值不一致 |
| Phase 0 参数依据闭环 | OPEN | `fs_DAB=1.5 kHz`、37 ms、0.72、40 ms、120 ms、60 kJ、0.80 均缺少可信辨识或设计依据 |
| Phase 1 公共 operating point | PASS | preview 关闭，分叉早于预测动作，SHA256 固定 |
| Phase 1 B0/B3 公平性与复现 | PASS | 只有 `previewEnable` 不同；预测动作前所有被比较波形完全相同 |
| Phase 1 电气硬约束 | **FAIL** | B0、B3 均有 FBSM 越限和 raw arm-current 越限 |
| Paper-ready | **NO** | 不得将当前 B3 表述为 validated 或 paper-ready |

因此，本轮实现与审计已经执行完毕，但 **Phase 0 的依据 gate 尚未闭合，Phase 1 的硬验收未通过，不能声称 Phase 完成**。

## 2. Required conclusions

| 问题 | 严格结论 |
| --- | --- |
| 原 13.7% LVdc Vpp 改善是否仍成立 | **不成立。**相同旧窗口 `0.25-0.35 s` 下，B0 为 `12.585618 V`，B3 为 `13.377928 V`，B3 恶化 `6.295356%`。完整正常窗 `0.25-0.70 s` 仅改善 `0.309328%`。 |
| 桥臂电流代价是否仍约 30.9% | **不成立。**全程 raw peak 两者均为 `2521.894567 A`，代价 `0%`；负载上升窗 B3 相对 B0 增加 `15.024025%`；完整正常窗 B3 反而降低 `45.538408%`。窗口选择会改变结论。 |
| noFF 的 FBSM 低能量来自哪里 | **不是初态不公平。**B0/B3 分叉初值完全相同且健康，为 `1061.805888-1078.862245 V`。B0 之后降至全程最低 `638.342508 V`、末 20 ms 最低 `778.043931 V`，说明 no-preview 基线的总能量调节/恢复存在缺陷。B3 有真实预充作用，但仅把最低值提高 `22.730935 V`，自身仍低至 `661.073443 V` 且冲高到 `1218.833510 V`，不能把这个差异作为有效预测收益。 |
| `VdcRefTask`、`pMmcPreview` 是否参与实际控制 | **不直接参与。**二者各只有“赋值 + DBG”两处用途，分别是 DBG57 和 DBG56。真正进入 `mmc_task_energy_fcs_mpc` 的预测量是 `eMmcPreviewTarget`。冻结 controller 未重命名，但所有 v003 图表均标为 diagnostic-only。 |
| 37 ms、0.72、40 ms、120 ms 是否有可信依据 | **没有。**37 ms 是 controller 内硬编码；0.72、40 ms、120 ms 来自 initializer。仓库没有辨识数据、误差拟合、硬件延迟测量或文献映射。旧平均模型还同时含 PI 和 10 倍 `Clv` 错误，不能作为依据。 |
| raw 2.38 kA 启动峰值是否解决 | **没有。**公共预运行从 `t=0` 统计到 `0.12 s` 的峰值为 `2463.361746 A @ 2 us`；恢复公共 OP 后两 case 都出现 `2521.894567 A @ 0.120002 s`。后者还提示 operating-point 恢复处存在额外离散/代数重初始化冲击，需单独诊断。 |
| FBSM 1219 V 越限是否解决 | **没有。**B3 全程最大 `1218.833510 V`，高于上限 `1206.7 V`；同时最低 `661.073443 V`。 |

## 3. Step-by-step execution record

### Step 1 - Freeze v002

- 修改文件：
  - `docs/CODEX_TASKBOOK_v003.md`
  - `models/TFFMMC_fullMMC_ISOPDAB_v003_phase01_baseline.slx`
  - `controllers/MPC_PR_DAB_Controller_v003_phase01_v002_baseline.m`
  - `scripts/capture_v003_environment.m`
  - `results/paper_v003/manifests/environment.json`
- 执行命令：
  - `git worktree add ... -b paper/v003-robust-task-energy-mpc origin/main`
  - `git tag v002-pr1-reference 785ae30`
  - `matlab -batch "capture_v003_environment"`
- commit：`abda278 chore: freeze v002 for paper v003`
- 测试结果：模型和 controller 的冻结副本 SHA256 与 v002 完全相同。
- 精确哈希：模型 `fbb2d6bddcae0af2430c359bba44f85dcab1171c3df9cbe5c9066b2b9c12d8b5`；controller `4d054a98289d3115561bfa09d49946601bb9f6a06d36dc72b476bab758268fef`。
- 结果路径：`results/paper_v003/manifests/environment.json`
- 未解决：历史 v002 case 本身不公平，只作为历史记录，不能作为 v003 数值基线。

### Step 2 - Parameter, interface, constraint, and average-model audit

- 修改文件：`configs/*`、`init/init_v003_phase01_defaults.m`、`loads/Actual_Load_Trace_v003_phase01.m`、`scripts/audit_v003_parameters.m`、`scripts/sync_v003_phase01_baseline.m`、`scripts/run_v003_separated_average_response_audit_only.m`、`tests/test_v003_*.m` 和 v003 模型副本。
- 执行命令：`matlab -batch "sync_v003_phase01_baseline(true); run_v003_phase01_static_tests"`
- commit：`e1557e2 test: audit v003 baseline parameters and interfaces`
- 测试结果：参数审计 PASS（230 行）；端口审计 PASS（49 行）；actual/forecast 分离 PASS；792-808 V 约束 PASS；无 frozen noFF runner 数字。
- 结果路径：
  - `results/paper_v003/manifests/v002_parameter_dump.csv`
  - `results/paper_v003/manifests/v002_control_law_audit.json`
  - `results/paper_v003/manifests/v003_port_audit.csv`
- 未解决：1.5 kHz 和预测能量模型参数缺少设计依据；`pCmdSatRatio` 覆盖不完整。

### Step 3 - Common operating point

- 修改文件：`scripts/make_v003_common_operating_point.m`、`scripts/v003_sha256_file.m`、`scripts/v003_logged_signal.m`、`tests/test_v003_common_initial_state.m`。
- 执行命令：`matlab -batch "make_v003_common_operating_point(0.12,true); test_v003_common_initial_state"`
- commits：`55e9269 feat: add preview-off common operating point`；`4b8494c test: capture v003 common initial state`。
- 测试结果：PASS。`branchTime=0.120000 s < previewStart=0.130000 s`，preview 最大值为 0。
- 精确状态哈希：`0fbb36422726c1040e97c7f87dfa850fe16bc2c6b3e6c393be53f2395db30b38`。
- 仿真耗时：`2333.260559 s`。
- 结果路径：
  - `results/paper_v003/manifests/common_op.mat`（本地大型文件，不提交 Git）
  - `results/paper_v003/manifests/common_op_hash.txt`
  - `results/paper_v003/manifests/common_op_manifest.json`
- 未解决：恢复点首个离散步产生 `2521.894567 A` 峰值；公平性不受影响，但物理启动问题未解决。

### Step 4 - Fair runner and hard metrics

- 修改文件：`scripts/run_v003_case.m`、`scripts/compute_v003_metrics.m`、`tests/test_v003_runner_contract.m`。
- 执行命令：`matlab -batch "run_v003_phase01_static_tests"`
- commit：`d95f6a6 feat: add fair v003 case runner and hard metrics`
- 测试结果：runner 自动审计、同步、加载同一 OP、保存 SHA/config/runtime/metrics/failure；不存在手填 noFF 数字。
- 结果路径：case manifest、CSV、PNG 和本地 MAT 均由 runner 自动生成。
- 未解决：`pCmdSatRatio` 仍是 controller 原始、不完整的诊断量，本轮未改 controller。

### Step 5 - B0 no-preview run

- 修改文件：仅自动生成结果文件，无控制参数改动。
- 执行命令：`matlab -batch "tr=v003_trace_catalog('phase01_nominal'); run_v003_case(B0_no_preview_mpc(),tr,tr.forecast)"`
- commit：`e1bab31 test: record fair B0 no-preview baseline`
- 测试结果：复现/配置 PASS；电气硬约束 **FAIL**。
- 仿真耗时：`9757.569800 s`。
- 结果路径：
  - `results/paper_v003/switching_selected/B0_no_preview_mpc_metrics.csv`
  - `results/paper_v003/manifests/B0_no_preview_mpc_manifest.json`
  - `results/paper_v003/failures/B0_no_preview_mpc_failure.json`
- 未解决：FBSM 低能量和 raw arm-current 越限。

### Step 6 - B3 v002 preview run

- 修改文件：仅自动生成结果文件，无控制参数改动。
- 执行命令：`matlab -batch "tr=v003_trace_catalog('phase01_nominal'); run_v003_case(B3_v002_task_energy_preview(),tr,tr.forecast)"`
- commit：`8c0bd5b test: record fair B3 v002 preview baseline`
- 测试结果：复现/配置 PASS；电气硬约束 **FAIL**。
- 仿真耗时：`10136.586323 s`。
- 结果路径：
  - `results/paper_v003/switching_selected/B3_v002_task_energy_preview_metrics.csv`
  - `results/paper_v003/manifests/B3_v002_task_energy_preview_manifest.json`
  - `results/paper_v003/failures/B3_v002_task_energy_preview_failure.json`
- 未解决：FBSM 上下限和 raw arm-current 越限；原 13.7% Vpp claim 不可复现。

### Step 7 - Pairwise comparison and reproducibility test

- 修改文件：`scripts/build_v003_phase01_comparison.m`、`tests/test_v003_reproducibility.m`、比较 CSV/JSON/PNG。
- 执行命令：`matlab -batch "build_v003_phase01_comparison; test_v003_reproducibility"`
- commit：`5739cdf test: compare fair B0 and B3 baselines`
- 测试结果：公平性 PASS；B0/B3 case acceptance FAIL。
- 精确公平性指标：common-op/model/controller/initializer/actual/forecast 均 identical；预测动作前 `Vlv`、`VdcBus`、arm envelope 最大差均为 `0`；FBSM 初值差为 `0`。
- 结果路径：
  - `results/paper_v003/tables/v003_phase01_B0_vs_B3_metrics.csv`
  - `results/paper_v003/manifests/v003_phase01_comparison_summary.json`
  - `results/paper_v003/figures/v003_phase01_B0_vs_B3.png`
  - `results/paper_v003/figures/v003_phase01_B0_vs_B3_constraints.png`
- 未解决：两 case 都不满足 FBSM/raw-current 硬约束，不能进入 proposed controller 重写。

## 4. Environment and plant audit

| Item | Audited value |
| --- | ---: |
| MATLAB / Simulink | R2024b / 24.2 |
| OS / CPU | Windows 11 x64 / AMD64 Family 26 Model 68, 16 logical processors |
| Solver | `ode23t`, variable-step |
| powergui | Discrete, `2e-6 s`, Tustin/Backward Euler |
| MMC modules per arm | 22 |
| DAB modules | 24 |
| FBSM `C0` | `1.8e-3 F` |
| DAB primary `C1` | `720e-6 F` |
| DAB secondary `C2` | `720e-6 F` |
| LV parallel equivalent | `24*C2 = 17.28e-3 F` |
| Dedicated MVDC capacitor | `4e-3 F`, no added resistor |
| FBSM nominal voltage | `1097 V` |
| Vpri nominal | model `833 V`; controller `20000/24 = 833.333333 V` |
| LVdc reference / normal band | `800 V` / `792-808 V` |
| Controller sample time | `50 us` |
| DAB frequency / period | `1.5 kHz` / `666.666667 us` |
| DAB equivalent inductance | model leakage sum `13.225347e-6 H`; controller `13.22e-6 H` |
| Turns ratio | model rating `833/800=1.04125`; controller `25/24=1.0416667` |
| DAB phase limit | `0.30*pi rad` |

### 4.1 Clv mismatch correction

- 冻结 v002 平均模型原表达式：`720e-5*24 = 0.1728 F`，比真实值大 10 倍。
- v003 审计模型表达式：`720e-6*24 = 0.01728 F`。
- v003 平均模型被明确标记为 `retired_audit_only`，因为其内部仍是旧 PI 平均控制；调用仿真路径会主动报错，不能被误用为 Phase 2 理论依据。
- 历史 v002 文件未修改，以满足“冻结 v002”。所有激活的 v003 metric/plot 判据均为 `792-808 V`；历史 v002 图中的 `784/816 V` 只保留为不可复用档案。

### 4.2 DAB 1.5 kHz audit

冻结 controller 使用的 SPS 模型为：

```text
A = Vpri*(n*Vlv)/(2*fs*L)
P = sign(phi)*A*d*(1-d), d=|phi|/pi
```

按 `Vpri=833 V`、`Vlv=800 V`、`n=25/24`、`fs=1.5 kHz`、`L=13.22 uH` 计算：

- `A = 17.502942 MW/module`；
- `phi=0.30*pi` 时理论 `Pmax = 3.675618 MW/module`，24 模块为 `88.214826 MW`；
- `100 kW/module` 对应 `phi = 0.0180527 rad = 1.03434 deg`；
- B3 实测最大 `phi = 0.0217759 rad`。

这只能说明公式上的功率裕量很大，**不能证明器件电流、磁件磁通、ZVS 区域和损耗可行**。两篇用户提供文献也不能支持本参数：Robust MMC 论文的 5 kHz 是 MMC carrier；2017 MMC-SST 论文的隔离级是 10 kHz HFT 的 LC 谐振开环 ISOP，且 MMC PWM 为 1 kHz，并非当前 SPS-DAB。故 1.5 kHz 暂记 `OPEN_EVIDENCE`。

## 5. Controller and interface audit

### 5.1 Ports and dimensions

| Group | Dimension | Connection result |
| --- | --- | --- |
| `iAP/iAL/iBP/iBL/iCP/iCL` | scalar | PASS；均接 SST，合同正方向为上到下 |
| `VaP/VaL/VbP/VbL/VcP/VcL` | `1x22` | PASS |
| 24 groups `PWMAP...PWMCL` | each `1x22` | PASS；1/2/3/4 映射左上/右上/左下/右下 |
| `DABPWM1/2/3/4` | each `1x24` | PASS；均接 SST |
| `Vpri/Vdc/VdcL/IdcL` | each `1x24` | PASS；`VdcL/IdcL` 已接 controller |
| `Vabc/Iabc` | `1x3` | PASS |
| `ILoad` | scalar | PASS；接 LV current measurement |

运行验证：`Vdc` 24 元素最大 spread 为 `0 V`，与公共 LVdc 最大误差 `4.547e-13 V`；`ILoad*Vlv` 正功率比例为 `1.0`，因此公共并联 LVdc 和负载电流方向均符合模型合同。

### 5.2 Actual control path

```text
forecast trace
  -> pTaskEnergyMmc
  -> eMmcPreviewTarget
  -> mmc_task_energy_fcs_mpc(...)
  -> pGridToMmc
  -> current references / MMC switching
```

- `VdcRefTask`：只计算并写入 `DBG(57)`，不进入 FCS-MPC 参数列表。
- `pMmcPreview`：只计算并写入 `DBG(56)`，不与 `pGridToMmc` 相加。
- `eMmcPreviewTarget`：实际控制量，进入 MMC 上层能量候选 MPC。
- DAB：只使用实时 `ILoad` 和 LVdc 的 phi-candidate FCS-MPC，不使用 task preview。
- DAB phi 每 `Ts_ctrl=50 us` 可更新一次，而开关周期为 `666.667 us`，即理论上每周期 `13.333` 次；当前确实允许周期中途修改 `phiHold`。
- `pCmdSatRatio` 仅在 `pModel > PmaxTotal*pwmStage+1` 时置 1；没有覆盖负功率、模块功率、phi slew 和双向限幅，不能当作完整饱和率。

## 6. Fair experiment protocol

| Segment | Time |
| --- | --- |
| Common preview-off stabilization | `0-0.12 s` |
| Preview precharge window | `0.13-0.25 s` |
| DAB enable | `0.20 s`，ramp `50 ms` |
| Load rise | `0.25-0.35 s` |
| Full 2.4 MW platform | `0.35-0.50 s` |
| Task cancellation / load fall | `0.50-0.52 s` |
| 1.6 MW recovery | `0.52-0.70 s` |

实际负载由 `V003_Actual*` 参数驱动；forecast 由 `FF_Task*` 驱动。两者在 nominal case 数值相同但信号源独立。B0 与 B3 都从同一 `common_op.mat` 恢复，唯一方法变量是 `previewEnable=0/1`。没有任何 case 读取手填的 frozen noFF 数字。

## 7. Exact switching-model results

正常 LVdc 指标窗口为 `0.25-0.70 s`；raw arm-current 指标为 `0-0.70 s`，包含前 2 ms 和 OP 恢复首步。

| Metric | B0 no-preview | B3 v002 preview |
| --- | ---: | ---: |
| VdcBus mean / pp | `19848.467708 / 554.749973 V` | `19906.709990 / 340.081893 V` |
| LVdc mean / pp | `799.321849 / 13.881969 V` | `799.670108 / 13.839028 V` |
| LVdc min / max | `792.507069 / 806.389038 V` | `792.873459 / 806.712487 V` |
| LVdc old-window pp, `0.25-0.35 s` | `12.585618 V` | `13.377928 V` |
| LVdc RMS error / IAE | `2.136815 V / 0.773130 Vs` | `1.949310 V / 0.697035 Vs` |
| LVdc precharge pp | `104.107019 V` | `104.713709 V` |
| LVdc full-load plateau pp | `11.921600 V` | `12.088153 V` |
| LVdc recovery pp | `13.881969 V` | `12.812035 V` |
| iA RMS / peak | `122.063683 / 207.536193 A` | `115.667245 / 203.109593 A` |
| iB RMS / peak | `122.185447 / 208.334440 A` | `115.800882 / 203.811020 A` |
| iC RMS / peak | `122.500151 / 207.973109 A` | `116.005012 / 203.439572 A` |
| raw arm-current full peak | `2521.894567 A @ 0.120002 s` | `2521.894567 A @ 0.120002 s` |
| arm peak, normal window | `1602.964389 A` | `872.999933 A` |
| arm peak, load-rise window | `608.137116 A` | `699.503789 A` |
| FBSM initial min / max | `1061.805888 / 1078.862245 V` | `1061.805888 / 1078.862245 V` |
| FBSM full min / max | `638.342508 / 1119.409964 V` | `661.073443 / 1218.833510 V` |
| FBSM final 20 ms min / max / std | `778.043931 / 916.049488 / 39.393844 V` | `782.489332 / 929.330681 / 38.728661 V` |
| Vpri full min / max / std | `760.401254 / 906.108930 / 13.769430 V` | `762.109587 / 913.751517 / 12.470743 V` |
| Full-load Pload | `2.399857 MW` | `2.399925 MW` |
| Full-load DAB ref / model | `2.588403 / 2.588403 MW` | `2.496601 / 2.496601 MW` |
| phi min / max | `-0.002878 / 0.022322 rad` | `-0.002824 / 0.021776 rad` |
| phi saturation ratio | `0` | `0` |
| reported Pcmd saturation ratio | `4.754212%` | `0.280888%` |
| Hard result | **FAIL** | **FAIL** |

### 7.1 What improved and what did not

- B3 把 20 kV bus Vpp 降低 `38.696%`，LVdc RMS error 降低 `8.775%`，IAE 降低 `9.843%`，恢复段 Vpp 降低 `7.707%`。
- B3 在原用于 13.7% claim 的负载上升窗口中反而使 LVdc Vpp 增大 `6.295%`，满载平台 Vpp 增大 `1.397%`。
- B3 在负载上升窗使 arm peak 增大 `15.024%`；完整正常窗因 B0 后期出现更大电流，B3 的 peak 反而低 `45.538%`。所以“固定 30.9% 代价”不成立。
- B3 的预充是实际发生的：预测动作前 B0/B3 完全相同，动作后 B3 提前提高 MMC 取能和中压/FBSM 储能。但其分配和恢复没有满足 FBSM 约束，且没有形成 LVdc Vpp 的主要窗口收益。

## 8. Failure classification

### B0

1. `raw arm current above 1.2 kA`：`2521.894567 A`；
2. `FBSM outside nominal +/-10%`：最低 `638.342508 V < 987.3 V`；
3. 正常 LVdc `792.507-806.389 V` 通过 792-808 V，但 DAB 启动段有 `104.107 Vpp`，不构成启动通过。

### B3

1. `raw arm current above 1.2 kA`：`2521.894567 A`；
2. `FBSM outside nominal +/-10%`：`661.073443-1218.833510 V`，上下限都失败；
3. 正常 LVdc `792.873-806.712 V` 通过 792-808 V，但 DAB 启动段有 `104.714 Vpp`；
4. 旧 13.7% Vpp claim 未复现。

## 9. Unresolved issues and next exact task

本轮按要求停止在 Phase 0/1，没有重写 proposed controller，也没有调参。下一轮若获批准，进入任何 proposed 方案前必须先：

1. 解释并消除 `t=2 us` 和 OP 恢复首步的 raw arm-current 峰值；
2. 单独验证 B0 总 FBSM 能量方程、功率符号、`pGridMeasured` 标定和恢复轨迹，使 no-preview 基线自身满足 FBSM 约束；
3. 用当前 MPC plant 重新辨识 MMC power path，给出 37 ms、0.72 和 40 ms 的数据依据，旧 PI 平均模型不得复用；
4. 根据任务预测误差和实际通信延迟确定 preview horizon，而不是继续固定 120 ms；
5. 重新定义完整 DAB 饱和/可行性指标，并处理一个开关周期内多次修改 phi 的问题；
6. 完成 1.5 kHz 下器件、磁件、ZVS、RMS/peak current 和损耗校核。

在上述问题解决前，不应开始 B4 proposed controller 的调参或论文 claim 编写。
