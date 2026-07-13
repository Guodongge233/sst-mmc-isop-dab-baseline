# Codex 任务书：v003 面向 AI 任务负载的鲁棒、多时间尺度 MMC–ISOP-DAB 预测能量协调控制

## 0. 任务身份与仓库

- 仓库：`Guodongge233/sst-mmc-isop-dab-baseline`
- 参考成果：PR #1，v002 all-MPC + MMC task-energy preview
- 新分支：`paper/v003-robust-task-energy-mpc`
- 最终目标：把当前“有改善的仿真现象”升级为可复现、可约束、可部署、可用于期刊论文的方法学成果。
- 不要直接把旧 PI 控制器重新包装为新方法。v002 只能作为参考和基线，v003 的核心必须是新写的任务能量预测协调器。
- 不得修改或覆盖 v002 历史结果；所有 v003 文件使用新名字、新目录、新结果清单。
- 不得在未满足验收门槛时写“paper-ready”“TPEL-ready”或“validated”。

---

# 1. 最终方法定义

拟形成的方法名称：

> **Robust Task-Oriented Multi-Timescale Predictive Energy Coordination for MMC–ISOP-DAB SSTs**

中文：

> **面向 AI 任务负载的鲁棒多时间尺度 MMC–ISOP-DAB 预测能量协调控制**

方法必须同时包含以下三项，而不是单纯的预测前馈：

1. **任务功率预测到能量需求的转换**

   \[
   E_{\mathrm{req}}(k)
   =
   \max_{d\in\mathcal D_k}
   \sum_{i=0}^{N_p-1}T_s
   \left[
   \hat P_L(k+i)+d_i-\hat P_g(k+i)
   \right]_+
   \]

2. **多储能单元受约束分配**

   将所需能量显式分配到：
   - 20 kV MVDC 电容；
   - 132 个 FBSM 电容的总能量；
   - 24 个 DAB 原边电容；
   - 800 V LVdc 电容仅承担极短残差，不作为任务级主要储能。

3. **预测误差下的安全约束管理**

   至少包括：
   - `792 V <= Vlv <= 808 V`；
   - FBSM 单体电压上下限；
   - Vpri 单体电压上下限及离散度；
   - MMC 网侧电流和桥臂电流；
   - MMC 取能功率及爬坡率；
   - DAB 相移、相移变化率、功率能力；
   - MVDC 电压和可用能量；
   - MPC 不可行率、松弛量和饱和率。

---

# 2. 不可违反的工程约束

## 2.1 端口与拓扑

保持现有物理端口及其顺序不变：

- `iAP/iAL/iBP/iBL/iCP/iCL`：标量，上到下为正；
- `VaP/VaL/VbP/VbL/VcP/VcL`：`1x22`；
- `Vpri/Vdc/VdcL/IdcL`：`1x24`；
- `Vabc/Iabc`：`1x3`；
- FBSM PWM 和 DAB PWM 输出顺序不得重排；
- `DBG` 可以扩展，但必须固定维度；
- 如需增加任务预测输入，只能追加在现有函数签名末尾，不能插入或重排已有输入。

## 2.2 物理目标

- 输入：三相 10 kV MVac；
- MMC/MVDC：20 kV；
- DAB：24 个 ISOP 模块；
- 输出：800 V；
- 负载：2.4 MW CPL；
- 正常调节窗口内：`792–808 V`，不是 ±2%；
- 全过程不得通过忽略前 2 ms、裁剪波形或改分析窗口隐藏过流/过压；
- 不允许通过增大电容、减慢负载、降低功率等方式偷偷改善 proposed case；
- 所有基线和 proposed case 必须使用相同 plant、初态、负载真值、采样时间和参数。

## 2.3 论文诚信

- 负载真值和预测值必须来自两个独立信号源；
- `oracle preview` 必须明确标记为理论上界，不能作为可部署 proposed 方法；
- 调参只允许在 training traces 上进行；
- validation/test traces 只运行冻结参数；
- 失败工况必须保存并分类，不能只提交成功图；
- 不得手填或冻结对比数字，所有表格必须由 MAT 结果自动生成。

---

# 3. 建议目录与文件

新建：

```text
controllers/
  MPC_PR_DAB_Controller_v003_task_energy_mpc.m
  Task_Energy_Supervisor_v003.m
  DAB_LV_FCS_MPC_v003.m

init/
  init_v003_task_energy_defaults.m

loads/
  Actual_Load_Trace_v003.m
  Forecast_Load_Trace_v003.m

scripts/
  sync_v003_controller.m
  audit_v003_parameters.m
  make_v003_common_operating_point.m
  run_v003_case.m
  run_v003_experiment_matrix.m
  identify_v003_power_paths.m
  fit_v003_energy_model.m
  build_v003_forecast_scenarios.m
  compute_v003_metrics.m
  plot_v003_paper_figures.m
  build_v003_paper_tables.m
  benchmark_v003_controller_runtime.m
  validate_v003_codegen.m

configs/
  v003_plant_config.m
  v003_constraint_config.m
  v003_trace_catalog.m
  baselines/
    B0_no_preview_mpc.m
    B1_realtime_load_ff.m
    B2_direct_dab_preview.m
    B3_v002_task_energy_preview.m
    B4_proposed_robust_task_energy_mpc.m
    B5_oracle_upper_bound.m

tests/
  test_v003_port_dimensions.m
  test_v003_parameter_consistency.m
  test_v003_common_initial_state.m
  test_v003_energy_equations.m
  test_v003_forecast_separation.m
  test_v003_constraint_metrics.m
  test_v003_reproducibility.m

docs/
  v003_baseline_audit.md
  v003_model_derivation.md
  v003_identification_report.md
  v003_controller_spec.md
  v003_experiment_protocol.md
  v003_results_report.md
  v003_claim_evidence_matrix.md
  v003_hil_plan.md

results/paper_v003/
  manifests/
  identification/
  averaged_screening/
  switching_selected/
  figures/
  tables/
  failures/
```

不要把大型 `.mat` 文件提交到 Git；提交 CSV、JSON/YAML manifest、PNG/PDF 图、Markdown 报告和必要的小型测试数据。

---

# 4. Phase 0：冻结 v002、审计仓库和参数

## 4.1 创建分支与冻结基线

执行：

```bash
git checkout main
git pull
git checkout -b paper/v003-robust-task-energy-mpc
git tag -f v002-pr1-reference
```

记录：

- 当前 commit SHA；
- MATLAB/Simulink 版本；
- 操作系统；
- 模型 SHA256；
- controller SHA256；
- 所有关键 workspace 参数；
- powergui 步长；
- Solver；
- CPU 信息；
- 仿真耗时。

输出：

- `results/paper_v003/manifests/environment.json`
- `results/paper_v003/manifests/v002_parameter_dump.csv`
- `docs/v003_baseline_audit.md`

## 4.2 自动参数审计

编写 `scripts/audit_v003_parameters.m`，至少检查：

```text
Nmmc = 22
Ndab = 24
C0 = 1.8e-3 F
C1 = 720e-6 F
C2 = 720e-6 F
Clv_eq = 24*C2 = 17.28e-3 F
Cmvdc = 4e-3 F
Vlv_ref = 800 V
Vlv hard band = 792..808 V
Vcap_nom = 1097 V
Vpri_nom = 833 V
Ts_ctrl
powergui sample time
fs_DAB
L_DAB
turns ratio
load start/ramp/step parameters
```

必须专门处理以下问题：

1. 当前平均模型中可能存在 `720e-5*24`，应与真实 `720e-6*24` 核对并修复；
2. 当前 DAB `fs=1.5 kHz` 与项目原始设计目标是否一致；
3. 若最终坚持 1.5 kHz，必须给出器件、磁件、相移工作区间和功率能力依据；
4. 若改为其他频率，必须重新设计/校验 `Ldab`、相移范围、采样周期和功率公式，不能只改一个数字；
5. 当前用户目标为 ±1%，所有脚本中的 ±2% 判据必须统一改为 ±1%。

验收：

- 参数不一致时脚本必须 `error`，不能只 `warning`；
- 生成 `docs/v003_baseline_audit.md`，列出“模型值、控制器值、脚本值、论文拟用值”。

## 4.3 审计当前控制叙述与实际代码

在报告中明确标记：

- `VdcRefTask` 是否真正进入控制律，还是只用于 DBG；
- `pMmcPreview` 是否真正进入控制律，还是只用于 DBG；
- 当前真正生效的量是 `eMmcPreviewTarget` 还是其他量；
- `eTarget=60 kJ` 的来源；
- 当前 `0.80*energyDelta` 分配系数的物理依据；
- 当前 `tauGrid=37 ms`、`gain=0.72` 的来源；
- DAB 相移是否在开关周期中途更新；
- `pCmdSatRatio` 是否真实反映正负功率、相移和模块功率饱和。

如果变量只是“等效显示量”，重命名，不要在论文中声称其直接参与控制。

---

# 5. Phase 1：建立严格公平、完全可复现的实验框架

## 5.1 公共 operating point

当前不能让 FF 和 noFF 使用不同 operating-point 文件。

实现：

```matlab
make_v003_common_operating_point(branchTime)
```

要求：

- `branchTime` 必须早于任何预测动作开始；
- 建议在 MMC、MVDC 已稳定但任务预充尚未启动时分叉；
- operating point 中 preview 必须关闭；
- 保存 plant state、控制器 persistent state、Stateflow state、时间戳；
- 为状态生成 SHA256/hash；
- 所有 case 加载同一个文件；
- 仿真恢复后仅允许 case config 中列出的控制开关不同。

输出：

```text
results/paper_v003/manifests/common_op.mat
results/paper_v003/manifests/common_op_hash.txt
```

测试：

```matlab
test_v003_common_initial_state
```

验收：

- 每个 case 的初始状态 hash 完全一致；
- 预览开关是 proposed 与 no-preview 之间唯一方法变量；
- 禁止一个 case 从 0 s 跑、另一个从 0.2 s 续跑后直接比较。

## 5.2 统一 case runner

实现：

```matlab
[result,data,manifest] = run_v003_case(caseConfig, traceConfig, forecastConfig)
```

runner 必须：

- 自动调用参数审计；
- 自动同步 controller；
- 自动加载公共 OP；
- 自动设置 actual trace 与 forecast trace；
- 自动保存完整配置和 commit SHA；
- 自动记录运行时间；
- 自动调用 metrics；
- 自动保存失败分类；
- 禁止读取手填“frozen noFF”数字。

## 5.3 仿真时间窗

当前 0.35 s 在负载刚到 2.4 MW 时结束，不足以证明稳态和下降过程。

每个完整 case 至少包含：

1. 稳定初态；
2. 预测预充段；
3. 负载上升；
4. 满载平台；
5. 负载下降或任务结束；
6. 任务取消或预测失败；
7. 能量恢复段。

建议总时长至少覆盖到 `0.65–0.80 s`，具体由 trace 决定。

---

# 6. Phase 2：重建时间尺度识别和能量模型

## 6.1 禁止继续使用旧 PI 平均模型作为 v003 理论依据

新识别必须基于：

- 当前 v003 plant；
- 当前 active inner controller；
- 实际 `C/L/fs/Ts`；
- 相同的运行点和限制；
- full switching 或经过 full switching 校准的平均模型。

## 6.2 识别通道

至少识别：

```text
MMC power command -> measured grid power
MMC power command -> MVDC energy
MMC power command -> total FBSM energy
DAB phi command -> physical DAB power
DAB power -> LVdc energy/voltage
load power -> LVdc voltage
```

在至少三个工作点运行：

```text
0.3 MW
1.2 MW
2.4 MW
```

扰动使用：

- 小阶跃；
- PRBS；
- 上升和下降两方向；
- 多个幅值。

## 6.3 模型形式

优先拟合：

\[
P_{g,k+1}=a_gP_{g,k}+b_gu_k
\]

\[
P_{d,k+1}=a_dP_{d,k}+b_d\phi_k
\]

\[
E_{mv,k+1}=E_{mv,k}+T_s(\eta_gP_{g,k}-P_{d,k}-P_{loss,mv})
\]

\[
W_{sm,k+1}=W_{sm,k}+T_s(P_{sm,in}-P_{sm,out}-P_{loss,sm})
\]

\[
E_{lv,k+1}=E_{lv,k}+T_s(\eta_dP_{d,k}-P_{L,k})
\]

其中：

```text
E_mv = 0.5*Cmvdc*Vmvdc^2
W_sm = sum(0.5*C0*Vsm_j^2)
W_pri = sum(0.5*C1*Vpri_j^2)
E_lv = 0.5*(24*C2)*Vlv^2
```

不要默认 `80%` 能量进入 MVDC。应由识别结果或物理方程得到。

## 6.4 时间尺度定量指标

对每个通道计算：

\[
E_{\mathrm{deficit}}
=
\int [\Delta P_{\mathrm{load}}-\Delta P_{\mathrm{source}}(t)]_+dt
\]

\[
T_E=E_{\mathrm{deficit}}/\Delta P_{\mathrm{load}}
\]

输出：

- delay10；
- rise10–90；
- settling；
- static gain；
- energy-equivalent lead；
- 95% 置信区间；
- 不同工作点变化。

预测 horizon 不得继续硬编码为 120 ms；应由识别结果、通信延迟和 forecast error 联合选择。

## 6.5 模型验收

在未用于辨识的扰动上：

- grid power prediction NRMSE <= 10%；
- DAB power prediction NRMSE <= 10%；
- MVDC energy prediction误差 <= 可用能量余量的 10%；
- LVdc 一步/多步预测误差需给出分布；
- 若达不到，先改善模型，不得直接进入 proposed 调参。

输出：

- `docs/v003_identification_report.md`
- `results/paper_v003/identification/*.csv`
- 拟合模型参数文件。

---

# 7. Phase 3：分离真实负载与预测负载

## 7.1 独立信号源

新建：

```text
Actual_Load_Trace_v003
Forecast_Load_Trace_v003
```

actual 与 forecast 不得调用同一个解析函数并使用同一组参数。

固定大小 forecast 接口建议追加：

```matlab
PredTime      % 1xNpredMax
PredPower     % 1xNpredMax
PredSigma     % 1xNpredMax
PredN         % scalar
PredValid     % scalar
PredTimestamp % scalar
TaskCancel    % scalar
```

保留已有物理输入顺序，只能追加。

## 7.2 预测类型

实现三类：

1. `oracle`：只作为上界；
2. `scheduler-informed`：
   - 已知任务预计开始时间；
   - GPU 数量；
   - 模型/任务类别；
   - 预计平均/峰值功率；
3. `causal forecast`：
   - 只使用当前及历史测量；
   - 不读取未来真值。

## 7.3 误差模型

至少支持：

```text
amplitude bias: ±5%, ±10%, ±20%
random amplitude noise
start-time error: ±1, ±5, ±10, ±20 ms
communication delay: 0, 1, 5, 10, 20 ms
packet dropout
stale forecast
task cancellation
unexpected task insertion
predicted load fall but actual remains high
predicted rise but task never starts
```

每个 forecast 输出置信区间或误差上界 `PredSigma/errorBound`。

测试：

```matlab
test_v003_forecast_separation
```

验收：

- oracle 与 actual 可相同，但必须显式标记；
- proposed 主结果不得只用 oracle；
- 当 forecast 无效或过期时，控制器安全退化到 no-preview 模式；
- 退化过程不得引起功率跳变。

---

# 8. Phase 4：实现真正的鲁棒任务能量 MPC

## 8.1 状态

监督层至少使用：

```text
x1 = MVDC energy deviation
x2 = total FBSM energy deviation
x3 = total/average Vpri energy deviation
x4 = measured grid power or identified grid-power lag state
x5 = optional measured DAB power state
```

保留每相/每臂能量平衡和模块排序控制作为内层，不把全部 132 个电容直接塞入监督 MPC。

## 8.2 可用储能

每拍计算：

```matlab
Ehead_mv_up/down
Ehead_sm_up/down
Ehead_pri_up/down
Ehead_total
```

基于实时最小/最大电容电压，而不是只基于平均值。

定义安全系数：

```matlab
Eusable = rhoReserve * Ehead_total
```

`rhoReserve` 初始可设 0.70–0.85，但必须通过训练集调参并固定。禁止像 v002 一样把 60 kJ 固定目标推到全部储能上限附近。

## 8.3 需求能量

实现上升和下降两方向：

```matlab
Ereq_up
Ereq_down
```

上升时提前储能；下降/取消时提前减小取能或释放储备，避免过压。

最坏情况需求：

```matlab
Pworst_up = PredPower + kSigma*PredSigma
Pworst_down = PredPower - kSigma*PredSigma
```

## 8.4 多储能分配器

求解：

\[
\min_{\Delta E_{mv},\Delta W_{sm},\Delta W_{pri}}
\sum_j \alpha_j
\left(
\frac{\Delta E_j}{E_{j,\mathrm{head}}}
\right)^2
+
\beta_I I_{\mathrm{arm,pred}}^2
+
\beta_L P_{\mathrm{loss,pred}}
\]

约束：

\[
\Delta E_{mv}+\Delta W_{sm}+\Delta W_{pri}
\ge E_{\mathrm{req}}
\]

以及各自上下界。

输出：

```text
Eref_mv
Wref_sm
Wref_pri
reserve_infeasible flag
reserve_slack
```

若需求超过储能能力：

- 不得继续强行预充；
- 设置 `reserve_infeasible=1`；
- 饱和到安全可用能量；
- 保留接口用于未来请求 workload scheduler 限坡/错峰；
- 在结果中统计不可行率。

## 8.5 多步监督 MPC

当前单拍 13 个候选不足以构成强方法。实现固定计算量、codegen-safe 的多步候选 MPC：

建议：

- supervisory sample：由识别确定，初始候选 `1–5 ms`；
- prediction horizon：由识别确定，初始候选 `40–160 ms`；
- control horizon：4 个 block；
- 每个 block 的增量候选 `{-ΔP,0,+ΔP}`；
- 共 `3^4=81` 个候选序列；
- 每个序列在完整预测 horizon 上传播能量和功率状态；
- 硬约束违反的序列直接判 infeasible；
- 从可行序列中选最小 cost；
- 若无可行序列，调用安全 fallback，并记录 slack。

cost 至少包括：

```text
reserve tracking
MVDC voltage deviation
FBSM energy deviation
Vpri energy deviation
grid power tracking
grid power move/ramp
predicted arm-current proxy
energy headroom utilization
forecast uncertainty
terminal reserve error
constraint slack
```

输入：

```text
u = MMC grid-power command or its increment
```

不要把长时任务预测直接送入 DAB。

## 8.6 约束

必须显式进入 candidate feasibility：

```text
Vlv: 792..808 V
Vmvdc: 由 plant 设计确定，例如 19.6..20.4 kV
FBSM each: 0.9..1.1 pu，或最终设计限制
Vpri each: 论文中明确给定的设计限制
Pgrid command
Pgrid ramp
grid current
arm current proxy + measured hard guard
energy headroom
DAB available input power
```

最终 measured hard guard 可以覆盖模型误差，但不能代替 MPC 约束。

## 8.7 DBG

将 DBG 扩展到固定 `120x1`，至少记录：

```text
Ereq_up/down
Eusable
Eref_mv/sm/pri
Eactual_mv/sm/pri
forecast nominal/high/low
forecast age
MPC best cost
feasible candidate count
infeasible flag
slack
Pgrid command/current candidate
predicted grid power
predicted arm current
constraint margins
task cancellation state
fallback state
```

建立 `docs/v003_controller_spec.md`，列出每一通道含义、单位和符号。

---

# 9. Phase 5：修正 DAB FCS-MPC 的可实现性

## 9.1 相移更新时刻

当前如果 `Ts_ctrl < 1/fs_DAB`，不能在一个开关周期中多次无条件修改 `phiHold`。

实现以下之一：

1. 仅在 DAB 开关周期边界更新相移；
2. 使用连续相位累加器并确保脉冲连续；
3. 明确的倍频采样保持逻辑。

验收：

- 无 runt pulse；
- 无一个周期中途突变；
- 相移更新率与硬件实现一致；
- 记录 `phi_update_event`。

## 9.2 DAB 预测模型

将一步理想 SPS 功率模型升级为：

- 带已识别功率通道延迟/惯性的模型；
- 或加入 measured DAB power state；
- 包含实际 `Vpri_j`、`Vlv`、`Ldab`、`fs`；
- 对模型误差做在线增益修正或鲁棒权重。

## 9.3 饱和指标

重新实现：

```text
phi saturation
phi slew saturation
per-module power saturation
total DAB power saturation
negative-power saturation
candidate infeasible rate
```

不能只检查 `pModel > Pmax`。

## 9.4 Vpri 平衡

当前 `KpriBal=0` 时不能声称具有主动 Vpri 均衡。

实现并比较：

- 无主动平衡；
- 零和功率偏置平衡；
- 能量差 cost；
- 对总 DAB 功率零影响的投影。

验收：

- 24 模块 Vpri std 和 min/max 受控；
- 不牺牲总功率跟踪；
- 不出现某模块功率长期饱和。

---

# 10. Phase 6：启动过程安全重构

不得采用逐模块断开/重接的方式破坏 ISOP 输入串联约束。

实现全模块同步、保持串联关系的状态机：

```text
S0: blocked / parameter validation
S1: MMC and MVDC precharge
S2: MVDC/FBSM settle
S3: all DAB bridges synchronized at zero-transfer state
S4: phase-shift or effective duty soft ramp
S5: LVdc regulation enabled
S6: load enable
S7: normal task-energy MPC
S8: fault/fallback
```

可测试方法：

- 所有模块同时保持电气连接；
- 同步零相移开通；
- 相移限幅逐渐放宽；
- 在载波边界切换状态；
- 必要时研究 variable-dead-time soft start，但不要先改变 steady-state 方法。

启动验收：

- 不再忽略最初 2 ms；
- raw arm-current peak 不超过设计限制；
- DAB 开通后 LVdc 过冲/跌落满足单独定义的 startup band；
- FBSM 全程在设计范围内；
- Vpri 不塌陷；
- 无模块断开导致的输入串联能量失配；
- 输出 `startup_state` 和各状态持续时间。

---

# 11. Phase 7：建立严格基线和消融

必须实现并冻结：

## B0：no-preview all-MPC

- 与 proposed 相同内环和约束；
- 只关闭 forecast/energy reserve；
- 必须先调到可稳定维持 MVDC、FBSM、Vpri 和 LVdc；
- 如果 B0 本身 FBSM 能量持续掉到 0.72 pu，先修 B0，不能拿坏基线衬托 proposed。

## B1：real-time measured load feedforward

- 只使用当前实测负载；
- 无未来信息；
- 调参预算与 proposed 相同。

## B2：direct preview to DAB

- 复现“预测直接送 DAB”；
- 用于证明为什么会与 LVdc 环或小电容能量约束冲突；
- 参数不能故意调差。

## B3：v002 deterministic task-energy preview

- 保留 PR #1 的聚合能量方案；
- 使用修复后的公平 runner；
- 明确它仍是 deterministic/oracle-style 方法。

## B4：proposed robust multi-buffer task-energy MPC

- 主方法。

## B5：oracle upper bound

- 用真实未来轨迹；
- 只表示上界；
- 不参与“可部署方法优越性”的主结论。

## 公平调参

建立训练 trace 集，给每种方法相同的：

- 参数个数预算；
- 仿真次数预算；
- 目标函数；
- 约束；
- 训练时间。

冻结参数后再跑 validation/test。

输出：

- `configs/baselines/*.m`
- `docs/v003_experiment_protocol.md`
- 每种方法的 frozen config hash。

---

# 12. Phase 8：工作负载与预测实验矩阵

## 12.1 Trace 类型

至少三类：

1. **训练任务**
   - 已知开始时间；
   - 20 ms、50 ms、100 ms 上升；
   - 稳定平台；
   - 正常结束。

2. **推理突发**
   - 多个短 burst；
   - 随机到达；
   - 上升/下降不对称；
   - 重叠 burst。

3. **任务取消/插入**
   - 已预充但任务取消；
   - 无预告的任务突然插入；
   - 预测时间偏移。

真实公开 GPU trace 可用于任务级包络；若采样率仅 0.1 s，不能声称它验证了 1–3 ms 变换器动态。毫秒级验证需要更高分辨率实测、合理的子周期模型或专门实验。

## 12.2 Forecast 维度

```text
horizon: 10, 20, 40, 80, 120, 160 ms
amplitude error: 0, 5, 10, 20%
timing error: 0, 1, 5, 10, 20 ms
communication delay: 0, 1, 5, 10, 20 ms
dropout: 0, 5, 10, 20%
cancellation probability
```

## 12.3 Plant 敏感性

```text
Cmvdc: 0.5x, 1.0x, 2.0x
C0: 0.8x, 1.0x, 1.2x
C1/C2: 0.8x, 1.0x, 1.2x
Lac: ±30%
Ldab: ±20%
grid voltage: ±10%
load power: 0.3..3.0 MW
```

## 12.4 两级仿真

由于 full-switching 单次耗时高：

1. 平均/降阶模型跑完整矩阵和随机种子；
2. full switching 只跑预先定义的代表点：
   - nominal；
   - worst forecast error；
   - task cancellation；
   - minimum capacitance；
   - maximum load ramp；
   - best/worst Pareto 点。

筛选规则必须在看 test 结果前写入 protocol。

## 12.5 重复与统计

- 随机 forecast case：平均模型至少 20 seeds；
- selected full switching：至少 3–5 seeds 或确定性重复；
- 报告 mean、std、median、95th percentile、worst case；
- 对主要指标给 bootstrap confidence interval；
- 不只报最好一次。

---

# 13. Phase 9：指标、图表和硬性验收

## 13.1 电压指标

```text
Vlv min/max
Vlv pp
max |Vlv-800|
RMS error
IAE
ITAE
time outside 792..808 V
recovery time
startup transient
load-rise transient
load-fall transient
```

## 13.2 电流与功率质量

```text
grid phase current RMS/peak
six arm-current raw peak
circulating current RMS/peak
100 Hz circulating component
THD
power factor
active/reactive power
Pgrid command/actual
Pdab model/physical
```

## 13.3 能量与电容

```text
MVDC energy/headroom
FBSM total energy
FBSM min/max/std
phase/arm energy spread
Vpri min/max/std
LVdc energy
reserve tracking error
headroom utilization
```

## 13.4 控制约束

```text
phi min/max
phi slew
module power saturation
MPC feasible candidate count
MPC infeasible rate
slack magnitude
fallback duration
forecast age
```

## 13.5 代价

```text
arm-current penalty
extra grid energy used for precharge
estimated losses
switching activity
controller mean/max execution time
memory usage
```

## 13.6 最终硬门槛

Nominal regulated operation：

- `792 <= Vlv <= 808 V`；
- FBSM 全程满足设计范围；
- Vpri 全程满足设计范围；
- raw arm current 不超过设计限制；
- 预测控制无持续不可行；
- 无未报告饱和；
- 满载平台达到真实稳态，而不是刚结束 ramp；
- 任务结束/取消后无明显过压和储能滞留。

Bounded forecast-error set：

- proposed 不得出现硬约束违反；
- 若使用 slack，必须报告最大值和发生条件；
- proposed 相对最佳可部署 baseline 应在 LVdc 误差、约束违反率或恢复时间上形成统计显著改善；
- 电流/损耗代价必须纳入 Pareto，不能只展示 13.7% Vpp 改善。

如果 proposed 不优于最佳基线，不得继续调 test set；写出失败诊断并回到模型/权重设计。

---

# 14. Phase 10：实时性、HIL 和实验准备

## 14.1 Codegen

运行：

```matlab
validate_v003_codegen
```

要求：

- 固定数组；
- 无动态内存；
- 无不支持 codegen 的优化器；
- 候选数量和循环次数固定；
- 所有 persistent state 可重置；
- 支持 operating point 恢复。

## 14.2 运行时间

`benchmark_v003_controller_runtime.m` 输出：

```text
mean execution time
99th percentile
worst case
deadline miss count
memory
```

控制器必须在目标 sample deadline 内完成；否则降低 horizon/候选结构并记录折中。

## 14.3 HIL/PHIL 准备

生成：

- `docs/v003_hil_plan.md`
- I/O map；
- 标幺和缩比规则；
- ADC/PWM 延迟；
- 通信延迟注入；
- 电子负载 trace replay；
- 故障与急停；
- 需要记录的波形；
- 同一 baselines/proposed 配置。

如果没有立即可用硬件，至少完成：

- controller-HIL；
- 实时代码执行；
- 延迟/量化/采样抖动仿真；
- 可编程负载接口脚本。

---

# 15. Phase 11：论文材料自动生成

生成：

```text
docs/v003_model_derivation.md
docs/v003_claim_evidence_matrix.md
docs/v003_results_report.md
results/paper_v003/figures/
results/paper_v003/tables/
```

## 15.1 必备论文图

1. topology + control hierarchy；
2. task forecast → robust energy request → multi-buffer allocation；
3. identified MMC/DAB timing；
4. energy headroom diagram；
5. nominal waveform；
6. noFF / realtime FF / direct DAB preview / v002 / proposed；
7. forecast error；
8. task cancellation；
9. capacitance sensitivity；
10. LVdc–arm current Pareto；
11. FBSM/Vpri envelope；
12. real-time execution time。

## 15.2 Claim-evidence matrix

每个 claim 必须对应：

```text
claim
equation/theory
code location
test case
figure/table
limitation
```

建议主贡献只写三条：

1. 把任务预测转为受约束的能量储备，而不是直接功率前馈；
2. 根据识别的 MMC/DAB 时间尺度，在 MVDC/FBSM/Vpri 之间进行多时间尺度协调；
3. 在预测误差、延迟和任务取消下，通过鲁棒约束管理保持 SST 安全运行。

不要把“MMC、DAB、MPC、无 PI”单独写成创新。

## 15.3 文献核验

建立：

```text
paper/references_verified.bib
paper/references_unverified.md
```

只有满足以下条件才进 verified：

- DOI/出版社页面可核验；
- 标题、作者、年份一致；
- 已阅读摘要或正文；
- 明确与本工作的差异。

任何无法核验的 `workload-aware SST` DOI 暂放 unverified，不能据此写“已有完全相同工作”。

---

# 16. 自动测试

至少实现：

```matlab
test_v003_port_dimensions
test_v003_parameter_consistency
test_v003_common_initial_state
test_v003_energy_equations
test_v003_forecast_separation
test_v003_constraint_metrics
test_v003_reproducibility
```

`run_all_tests_v003.m` 必须：

- 任一失败返回非零/抛错；
- 生成 JUnit 或 Markdown summary；
- 在每次 full switching run 前运行静态测试；
- 在提交 PR 前运行全部测试。

---

# 17. 执行顺序和提交策略

按阶段提交，禁止一次提交全部：

```text
chore: freeze v002 and add reproducibility manifest
test: add parameter and common-state audits
fix: correct capacitance and timing identification
feat: separate actual and forecast load interfaces
feat: add robust energy request and headroom allocator
feat: add multi-step task-energy supervisory MPC
fix: align DAB phase updates with switching periods
feat: add safe full-ISOP startup state machine
test: add fair baselines and experiment protocol
feat: add averaged screening matrix
feat: add selected full-switching validation
perf: benchmark v003 controller runtime
docs: add claim-evidence matrix and paper figures
```

每个阶段结束：

1. `git status -sb`
2. 运行对应 tests；
3. 保存结果摘要；
4. 写明失败项；
5. 不得在测试失败时继续宣称该阶段完成。

---

# 18. Codex 每轮回复格式

每轮必须按以下格式报告：

```markdown
## Completed
- files changed
- equations/logic implemented
- commits

## Verification
- commands executed
- tests passed/failed
- exact metrics
- result artifact paths

## Findings
- bugs or model inconsistencies found
- whether they invalidate previous claims

## Remaining blockers
- unresolved constraints
- failed cases
- next exact task
```

禁止只回复“已完成”而不给验证证据。

---

# 19. 第一轮立即执行的工作

第一轮只完成 Phase 0 和 Phase 1，不要直接开始大规模调参：

1. 创建 `paper/v003-robust-task-energy-mpc`；
2. 冻结 v002；
3. 完成参数/控制叙述审计；
4. 修复 ±1% 判据；
5. 创建公共 operating point；
6. 重写公平 case runner；
7. 从同一公共状态运行 B0 和 v002 preview；
8. 仿真延长到包含满载平台和下降；
9. 生成 `docs/v003_baseline_audit.md`；
10. 明确回答：
    - 原 13.7% 改善是否在严格公平实验下仍成立；
    - 桥臂电流代价是否仍为约 31%；
    - noFF 的 FBSM 低能量是否来自初态不公平、基线控制缺陷或真实 preview 收益；
    - `VdcRefTask/pMmcPreview` 是否是死变量；
    - 37 ms、0.72、40 ms、120 ms 是否有可信依据；
    - 当前启动 raw peak 和 FBSM 越限是否被真实修复。

第一轮验收通过后，再进入 Phase 2 的识别和 v003 方法实现。
