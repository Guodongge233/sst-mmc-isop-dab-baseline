# Codex 总任务书：连续修复完整 MMC–ISOP-DAB SST，并形成 FF 明显优于 no-FF 的公平创新结果

## 0. 任务性质：从现在起禁止“检查完就停”

当前分支已经证明：

- `Vabc` 原来是 `[Vab,Vbc,Vca]`，却被当成 `[Va,Vb,Vc]`；
- AC 功率真值链已修正；
- operating-point resume 目前不连续；
- 从零连续启动仍有约 `2.46 kA @ 2 us`；
- MMC 无预测基线仍有 FBSM 总能量下降、三相电流不平衡；
- 旧 B0/B3 都不是可用于论文的合格控制器。

从本任务开始，所有 gate 都是 **repair-loop gate**，不是 stop gate：

```text
FAIL
  -> 自动定位最小复现
  -> 修改
  -> 短仿真
  -> 保留/回退
  -> 再运行
  -> 直到 PASS
```

除非发现物理拓扑本身无法传输额定功率并给出能量守恒证据，否则不得以“gate 未通过”为理由停止。不得要求用户逐阶段批准。

最终必须交付：

1. 一个从 `t=0` 连续运行、无预测也能稳定工作的强 no-FF 基线；
2. 一个同内层、同 plant、同初态，仅开启任务预测能量储备后明显优于 no-FF 的 FF 版本；
3. 启动、满载、下降、任务取消、预测误差下全部可验证；
4. 所有对比使用真实 P/Q/能量测量，不能使用旧伪功率；
5. 自动生成论文对比表、图和 claim-evidence matrix。

---

# 1. 当前已确认事实，不要重复浪费时间

以下结论已经成立，后续直接采用：

## 1.1 AC 电压修复

生产控制器必须固定使用：

```matlab
Va = (Vab - Vca)/3;
Vb = (Vbc - Vab)/3;
Vc = (Vca - Vbc)/3;
```

并且：

```matlab
PgridTrue = Va*iA + Vb*iB + Vc*iC;
```

不得再保留 legacy Vll-as-phase 路径作为生产选项。诊断 A0–A3 文件可以归档，但正式 controller 只保留正确路径。

## 1.2 OP resume 不是当前主线阻塞项

已确认 OP 恢复伪影来自 controller 内部滤波/PR 状态、arm reference、NLM gate 与电气状态不一致。

在 OP 修复完成之前：

```text
所有正式性能和论文结果必须从 t=0 连续运行。
```

OP resume 修复并行推进，但不得阻塞：

- 启动修复；
- MMC 总能量修复；
- DAB 修复；
- no-FF/FF 对比。

不得再用坏 OP 产生性能指标。

## 1.3 两类电流尖峰分开处理

```text
2.46 kA @ 2 us       = 连续从零启动问题，必须物理修复
2.52 kA @ OP resume  = OP 恢复伪影，正式结果暂时用连续运行规避
```

不能混在同一个 raw peak 指标中。

---

# 2. 分支、文件和版本

从当前远端 `fix/v003-physical-baseline` 的 HEAD 继续，不创建新的互相分叉版本森林。

生产文件新建：

```text
models/
  TFFMMC_fullMMC_ISOPDAB_v003_repaired.slx

controllers/
  SST_Controller_v003_repaired.m

init/
  init_v003_repaired_defaults.m

scripts/
  sync_v003_repaired.m
  run_v003_repaired_case.m
  run_v003_repair_loop.m
  run_v003_final_matrix.m
  build_v003_final_comparison.m

configs/
  v003_repaired_plant.m
  v003_repaired_constraints.m
  v003_repaired_cases.m
```

旧文件保留为证据，不再继续往 `v003_acdiag_v001` 堆生产逻辑。

一个生产 controller 同时支持 no-FF 和 FF：

```text
V003_TaskPreviewEnable = 0 / 1
```

禁止复制两个 controller 后分别调参。除 preview 能量管理路径外，所有代码和参数必须相同。

DBG 固定为 `200x1` 或更大固定维度，并建立通道表。

---

# 3. 总执行顺序

Codex 必须连续执行以下 Workstream，不等待人工批准：

```text
W0 生产化 AC 修复
W1 OP 显式状态修复（并行，不阻塞正式连续运行）
W2 从零安全启动
W3 三相电流环与相序修复
W4 全链路功率/能量真值
W5 MMC DC 环流、总能量、相间/上下臂能量修复
W6 DAB 频率、相移更新、真功率和 Vpri 均衡修复
W7 强 no-FF 基线
W8 通道辨识
W9 任务预测能量协调器
W10 公平调参与压力测试
W11 最终 full-switching 对比与论文材料
```

每个 Workstream 失败时进入内部修复循环，不停工。

---

# 4. W0：把 AC 修复并入正式生产模型

## 4.1 固定正确路径

将 A2 修复合入：

```text
SST_Controller_v003_repaired.m
TFFMMC_fullMMC_ISOPDAB_v003_repaired.slx
```

删除正式 controller 中：

```text
V003_AcVoltageMode
legacy Vll-as-phase branch
analytical-phase production branch
phase-to-ground production branch
```

保留独立 P/Q block 和日志。

## 4.2 生产断言

每次仿真自动检查：

```matlab
abs(PgridTrue) <= 1.02*sqrt(3)*VllRms*IlineRms
abs(PF) <= 1.02
abs(PgridTrue-PgridBlock) <= max(0.02*abs(PgridBlock),20e3)
abs(PgridTrue-PgridClarke) <= max(0.005*abs(PgridTrue),5e3)
```

违反即记录 failure，但 runner 继续保存结果和诊断。

## 4.3 提交

```text
fix: promote corrected AC voltage and power path to repaired plant
```

---

# 5. W1：显式控制器状态，彻底修复 OP resume

此工作与 W2–W7 并行。正式结果在 W1 完成前继续使用连续运行。

## 5.1 根因处理原则

不要继续依赖 MATLAB Function 内部多个 local `persistent` 自动被 operating point 正确恢复。

将所有动态状态外部化为一个固定向量：

```text
zCtrl
```

由 controller subsystem 内部的 `Unit Delay` / `Discrete State-Space` 保存。

建议状态至少包括：

```text
MMC:
  pHold
  pGridFilt
  supervisory tick/counter
  previous power command

circulating control:
  six resonant states
  previous time/tick
  optional DC current state

DAB:
  phiActive[24]
  phiNext[24]
  switching phase accumulator or period counter
  LV filter state
  previous measured DAB power

AC truth filters:
  vllSq
  vphaseSq
  ilineSq
  pFilt
  qFilt

startup:
  startupState
  stateTimer
  breaker/gate ramp states
```

最终生产 controller core 改成纯函数形式：

```matlab
[gates,dbg,zNext] = controller_core(inputs,parameters,zPrev);
```

模型内部：

```text
zPrev <- Unit Delay <- zNext
```

外部 SST 物理端口不变。

## 5.2 恢复验收

连续：

```text
0 -> 0.20 s
```

分段：

```text
0 -> 0.12 s save
0.12 -> 0.20 s resume
```

要求 branch 后至少一个 50 Hz 周期：

```text
six-arm current max difference < 1% normal ripple
Iabc difference < 1%
FBSM energy difference < 1%
Vpri difference < 1%
LVdc difference < 1%
PWM Hamming distance at same sample = 0 or only explained sorting-equivalent difference
```

若仍失败，正式结果继续 continuous，但必须继续修复，不得阻塞主线。

提交：

```text
fix: externalize controller states for deterministic OP resume
```

---

# 6. W2：从零安全启动，解决 2.46 kA @ 2 us

## 6.1 不允许通过“忽略前 2 ms”解决

必须保留 raw waveform，修改物理启动过程。

## 6.2 高分辨率首 200 us 日志

增加：

```text
source Va/Vb/Vc
Vab/Vbc/Vca
Iabc
iAP/iAL/iBP/iBL/iCP/iCL
vArmRef six arms
actual inserted arm voltage six arms
nAP/nAL/nBP/nBL/nCP/nCL
all gate vectors
FBSM min/max/mean
MVDC physical voltage
startup state
breaker command
modulation ramp
current-limit flag
```

## 6.3 启动状态机

必须实现：

```text
S0 PARAM_CHECK
  gates blocked; verify initial capacitor voltages

S1 CONTROLLER_PRIME
  AC breaker open
  controller calculates phase, arm references and initial NLM states
  no current path

S2 ARM_VOLTAGE_MATCH
  hold/ramp insertion counts so arm terminal voltages match instantaneous grid-side requirement
  current reference = 0

S3 AC_CONNECT
  close breaker at a defined grid phase and only after voltage mismatch is below threshold

S4 MMC_CURRENT_RAMP
  limit |di_ref/dt|
  limit arm insertion-count change per control step
  limit arm voltage-reference slew

S5 MMC_ENERGY_SETTLE
  establish nominal circulating DC component and FBSM/MVDC energy

S6 DAB_ZERO_TRANSFER
  all DAB modules connected
  both bridges switch at phi=0

S7 DAB_POWER_RAMP
  phase-shift limit ramps at switching-period boundaries

S8 LOAD_RAMP
  enable CPL only after LVdc/MVDC/FBSM/Vpri are settled

S9 NORMAL
```

## 6.4 必须加入的斜率限制

初始候选，可通过短仿真调整：

```text
dPgrid_ref/dt
di_abc_ref/dt
di_circ_ref/dt
dvArmRef/dt
delta insertion count per Ts
delta phi per DAB period
```

限制必须有 DBG 和饱和统计。

## 6.5 启动验收

临时工程 gate：

```text
continuous raw arm peak < 1.2 kA
```

最终 gate应根据器件脉冲电流确定，但在没有器件依据前不得放宽。

同时：

```text
FBSM remains within 0.9..1.1 pu
no unexplained MVDC/LVdc jump
no gate runt pulse
three phases symmetrical
```

失败时自动继续调整状态机和斜率，不停工。

提交：

```text
feat: add synchronized current-limited full-SST startup
```

---

# 7. W3：修复三相电流不平衡和当前环结构

A2 已显示：

```text
iRef RMS = [8.91,8.91,8.91] A
Iabc RMS = [1.68,10.22,11.38] A
```

必须修复。

## 7.1 相序和方向真值

自动检查：

```matlab
iA_from_arms = iAL-iAP;
iB_from_arms = iBL-iBP;
iC_from_arms = iCL-iCP;
```

与顶层 `Iabc` 做：

```text
correlation
gain
phase lag
sign
permutation search over 6 phase orders and 8 sign combinations
```

找到唯一物理映射。若顶层 Iabc 不是同一正方向，统一 controller 内定义并记录转换。

## 7.2 联合 alpha-beta 电流预测控制

不要继续三个相各自选择候选、最后再减零序。这样每相最优解经零序处理后不再是联合最优。

实现联合 vector controller：

1. abc -> alpha-beta；
2. 计算下一拍电网电压或使用当前测量；
3. 连续 deadbeat base：

\[
\mathbf v_{base}
=
\mathbf e
-
R\mathbf i
-
\frac{L}{T_s}
(\mathbf i_{ref}-\mathbf i)
\]

4. 以 alpha-beta 为整体生成候选；
5. 同时评价 A/B/C 三相；
6. 对 `L={0.7,1.0,1.3}Lest` 做 minimax；
7. 电压限幅必须保留向量方向，不能逐相独立 clipping；
8. alpha-beta -> abc，零序固定为零。

Cost 至少：

```text
three-phase tracking error
negative-sequence current
voltage-command movement
available arm-voltage margin
```

## 7.3 电流参考

使用真实相电压与 P/Q reference，支持：

```text
P_ref
Q_ref = 0
```

计算后验证：

```text
sum(iRef)=0
equal RMS
correct phase
PF near 1
```

## 7.4 验收

在无负载、0.3 MW、1.2 MW、2.4 MW：

```text
phase RMS mismatch < 2%
negative-sequence current < 2%
PF > 0.99
Q within chosen limit
actual current tracks reference without one-phase collapse
```

提交：

```text
fix: replace per-phase current candidate selection with joint alpha-beta MPC
```

---

# 8. W4：建立全链路真实功率和能量账本

这一步不得再使用 `sum(VdcL.*IdcL)` 作为 DAB 传输功率。

## 8.1 真实功率传感器

增加并记录：

```text
P_ac_true / Q_ac_true
P_mmc_dc
V_mvdc_physical
I_mvdc_physical
P_dab_primary
P_dab_secondary
P_load
```

### DAB 功率

优先加入每模块 DC 端电流测量：

```matlab
P_dab_primary = sum(Vpri .* Ipri_dc);
P_dab_secondary = sum(Vsec .* Isec_dc);
```

若模型难以直接测量，则记录桥方波端口电压：

```matlab
Ppri_j = moving_cycle_average(vBridgePri_j*iL_j);
Psec_j = moving_cycle_average(vBridgeSec_j*iL_j);
```

`VdcL*IdcL` 只记录为：

```text
DAB inductor stored-energy derivative
```

## 8.2 储能

计算：

```matlab
W_FBSM = sum(0.5*C0*Vsm.^2);
W_MVDC = 0.5*Cmvdc*Vmvdc^2;
W_Vpri = sum(0.5*C1*Vpri.^2);
W_LV   = 0.5*(24*C2)*Vlv^2;
W_armL = sum(0.5*Larm*iarm.^2);
W_dabL = sum(0.5*Ldab*iL.^2);
```

## 8.3 能量残差

按整数开关周期平均后：

\[
r_P
=
P_{ac,true}
-
P_{load}
-
\frac{dW_{total}}{dt}
-
P_{loss,known}
\]

分别生成：

```text
AC/MMC residual
MVDC/DAB-primary residual
DAB primary-secondary residual
LVdc/load residual
whole-SST residual
```

## 8.4 验收

正常稳态：

```text
whole-system residual RMS < 3% rated power
mean residual < 2% rated power
signs are physically consistent
```

瞬态 peak residual必须解释来源。

提交：

```text
test: add full-chain physical power and energy conservation
```

---

# 9. W5：修复 MMC DC 环流与 FBSM 总能量

这是当前 FBSM 掉到 638–661 V 的核心控制修复。

## 9.1 当前结构必须被替换

当前：

```matlab
iCircRefA = KphaseEnergy*(ePhA-ePh0)+...
```

只能做相间平衡，不能提供额定 DC power 所需的共同环流，也不能恢复三相共同掉电。

额定 2.4 MW、20 kV 的 DC 电流量级：

\[
I_{dc}\approx 2.4\text{MW}/20\text{kV}=120\text{A}
\]

每相共同环流量级约：

\[
I_{z,dc}\approx I_{dc}/3\approx40\text{A}
\]

具体符号必须通过真功率和小扰动识别。

## 9.2 分解四个能量控制目标

必须分别控制：

```text
1. total FBSM/MVDC energy
2. phase-to-phase energy balance
3. upper/lower arm energy balance
4. individual module sorting
```

定义：

```matlab
W_AP,W_AL,W_BP,W_BL,W_CP,W_CL
W_phase_A = W_AP+W_AL
...
W_total_sm = sum(all six)
W_ul_A = W_AP-W_AL
...
```

## 9.3 DC/common circulating-current reference

构造：

```text
iZ_common_ff
iZ_total_energy
iZ_phase_balance_A/B/C
iZ_ref_A/B/C
```

### Feedforward

使用真实 downstream DC power：

```matlab
Idc_ff = P_dab_primary_measured / max(Vmvdc_physical,1);
```

或在 DAB 未启用时使用 measured DC terminal power。

每相：

```matlab
iZ_common_ff = signIdentified * Idc_ff/3;
```

### 总能量修正

定义 nominal：

```matlab
WsmRef = 132*0.5*C0*VcapNom^2;
WmvRef = 0.5*Cmvdc*VmvdcRef^2;
```

no-FF 基线储备参考：

```text
Ereserve = 0
```

总能量控制最终必须是有限候选/预测控制，而不是把旧 PI 原样搬回。调试期间允许建立一个仅用于符号验证的低带宽 proportional truth controller，但不得作为最终论文 controller。

### 相间平衡

相间修正必须零和：

```matlab
delta_iZ_phase = Kphase * (Wphase_avg-Wphase_j)
delta_iZ_phase -= mean(delta_iZ_phase)
```

具体功率耦合符号通过每相小扰动确认。

### 上下臂平衡

从 arm-power equations 推导或通过小信号识别，生成所需 fundamental/2w component；禁止继续无依据地使用：

```matlab
(vUpper-vLower)*sin(2theta)
```

## 9.4 预测式环流电压控制

根据：

\[
2L_z\frac{di_z}{dt}
=
V_{dc}
-
v_u-v_l
-
2R_z i_z
\]

构造联合/逐相预测控制，输出 `vCircA/B/C`。

必须含：

```text
DC reference tracking
100 Hz suppression
voltage headroom
slew limit
```

## 9.5 监督 MMC 能量 MPC

状态至少：

```text
Pgrid true lag state
W_FBSM
W_MVDC
W_Vpri or P_DAB_primary
```

真实能量方程：

\[
W_{buf,k+1}
=
W_{buf,k}
+
T_s
(\eta_gP_{grid,k}-P_{dab,pri,k}-P_{loss})
\]

不要再写：

```text
eGrid - Pload*H
0.80*energyDelta
```

候选 power command 应受：

```text
grid current
arm current proxy
dP/dt
MVDC voltage
FBSM voltage/headroom
```

约束。

## 9.6 MMC-only / staged验收

按顺序：

```text
M0 DAB off, load off
M1 DAB phi=0
M2 DAB no-load regulation
M3 0.3 MW
M4 1.2 MW
M5 2.4 MW steady
M6 0->2.4 MW ramp
M7 2.4->1.6/0 MW fall
```

每组必须：

```text
FBSM no long-term drift
phase energy spread bounded
upper/lower spread bounded
circulating current physically reasonable
P_ac_true closes energy balance
```

提交：

```text
fix: restore MMC DC power flow and hierarchical capacitor-energy control
```

---

# 10. W6：DAB 物理控制完整修复

## 10.1 频率决策

当前 1.5 kHz 只能作为 forensic 参数。

必须核对物理设计目标。若采用 20 kHz，联合重新设计：

```text
fs
Lsigma
phi rated
transformer flux
peak/RMS current
ZVS
loss
Ts_ctrl
```

对每模块 100 kW：

\[
P
=
\frac{V_p nV_s}{2f_sL_\sigma}
d(1-d)
\]

计算全电压容差和 L 容差下的 phi。

不得只把 `fs=1500` 改成 `20000` 后直接跑。

## 10.2 周期同步更新

最终：

```text
phiNext 每个控制拍可计算
phiActive 只在 DAB switching-period boundary latch
```

如果 `fs=20 kHz`、`TsCtrl=50 us`，一拍一周期。

24 模块 carrier interleaving保留。

## 10.3 DAB FCS-MPC 状态

至少使用：

```text
measured primary power
measured secondary power
LVdc energy
Vpri per-module energy
previous phi
```

模型中加入已识别的一拍/功率延迟，不再只用理想静态 SPS 模型。

## 10.4 Vpri 主动均衡

实现零和分配：

```matlab
deltaPj = Kpri*(Wpri_j-Wpri_avg);
deltaPj = deltaPj-mean(deltaPj);
```

总功率不变。

记录：

```text
per-module P
phi
phi slew
power saturation
Vpri error
```

## 10.5 DAB 启动

所有模块保持 ISOP 电气连接：

```text
gate sync at phi=0
establish carrier state
latch phi at period boundary
ramp phi limit
then enable load
```

不得逐模块断开。

## 10.6 验收

```text
startup LVdc transient no longer 104 Vpp
792 <= Vlv <= 808 in normal operation
P_model vs P_primary_measured error < 5%
P_primary vs P_secondary consistent with losses
Vpri min/max/std bounded
no mid-cycle phi update
```

提交：

```text
fix: make ISOP-DAB cycle-synchronous, measurable, and balanced
```

---

# 11. W7：建立强 no-FF 基线，不得故意调差

新 case：

```text
R0_repaired_no_preview
```

必须使用：

```text
V003_TaskPreviewEnable = 0
```

但保留：

```text
real-time measurements
normal total-energy regulation
real-time DAB LV control
all current/voltage constraints
```

## 11.1 完整连续场景

至少：

```text
0.00-0.05 startup preparation
0.05-0.15 MMC startup/settle
0.15-0.22 DAB zero-power/start
0.22-0.30 0.3 MW
0.30-0.38 1.2 MW
0.38-0.48 ramp to 2.4 MW
0.48-0.68 2.4 MW plateau
0.68-0.72 fall to 1.6 MW
0.72-0.90 recovery
```

时间可按修复后的动态调整，但必须有长满载平台和下降恢复。

## 11.2 硬门槛

```text
continuous raw arm peak < 1.2 kA
phase RMS mismatch < 2%
PF > 0.99
792 <= Vlv <= 808 normal
FBSM 0.9..1.1 pu
Vpri selected design range
MVDC selected design range
no energy drift over final 100 ms
no hidden persistent saturation
energy residual pass
```

R0 不通过就继续内部修复循环，不能直接进入最终比较。

---

# 12. W8：对修复后的通道重新辨识

删除生产 controller 中旧的：

```text
tauGrid = 37 ms
gain = 0.72
execution horizon = 40 ms
preview horizon = 120 ms
allocation = 0.80
reserve = 60 kJ
```

除非新辨识重新得到相近值。

## 12.1 辨识通道

```text
uMMC -> PgridTrue
uMMC -> W_FBSM
uMMC -> W_MVDC
iZ_common -> W_FBSM
phi -> P_dab_primary
P_dab -> E_LV
```

工作点：

```text
0.3,1.2,2.4 MW
```

扰动：

```text
small up/down step
PRBS
multiple amplitudes
```

## 12.2 输出

```text
delay10
rise10-90
settling
gain
NRMSE
confidence interval
energy-equivalent lead
```

从数据决定：

```text
supervisory sample
execution horizon
preview horizon range
```

提交：

```text
feat: identify repaired MMC-DAB power and energy paths
```

---

# 13. W9：任务导向型预测能量协调器

FF 的创新不得是简单 `Ppred*Kff`。

## 13.1 两个独立信号源

```text
Actual load truth
Forecast load trajectory
```

forecast 接口：

```text
PredTime[1xN]
PredPower[1xN]
PredSigma[1xN]
PredN
PredValid
PredTimestamp
TaskCancel
```

## 13.2 双向鲁棒任务能量

上升：

\[
E_{req}^{up}
=
\int
[\hat P_L+k_\sigma\sigma-P_{source,pred}]_+dt
\]

下降/取消：

\[
E_{req}^{down}
=
\int
[P_{source,pred}-(\hat P_L-k_\sigma\sigma)]_+dt
\]

必须防止任务取消后的过充。

## 13.3 实时可用 headroom

逐拍计算：

```text
Ehead_MVDC_up/down
Ehead_FBSM_up/down
Ehead_Vpri_up/down
```

必须由实际 min/max 模块电压决定。

```matlab
Eusable = rhoReserve * (headroom sum)
```

`rhoReserve` 保留安全余量，不能用 96% 理论上限。

## 13.4 多缓冲分配

分配：

```text
DeltaE_MVDC
DeltaW_FBSM
DeltaW_Vpri
```

目标：

```text
min headroom utilization
min predicted arm current
min loss
min imbalance
min terminal reserve error
```

约束：

```text
sum reserve >= robust task energy
individual buffer voltage limits
Pgrid and dPgrid/dt
arm current
DAB input-power capability
```

## 13.5 多步候选 MPC

codegen-safe：

```text
4 control blocks
candidate increment {-dP,0,+dP}
81 sequences
```

完整 horizon 预测：

```text
Pgrid
W_FBSM
W_MVDC
W_Vpri
arm current proxy
constraint margins
```

无可行序列：

```text
infeasible flag
safe saturation
slack
scheduler curtailment request
```

## 13.6 FF/no-FF 唯一区别

R0 与 proposed R5：

```text
同一 controller
同一权重
同一 plant
同一启动
同一内环
同一实时负载测量
```

只改变：

```text
EreserveTask(t) = 0       no-FF
EreserveTask(t) = robust forecast-derived trajectory   FF
```

---

# 14. W10：让 FF 优势清晰，但禁止作弊

“FF 明显优于 no-FF”必须来自物理上合理的 task-announcement advantage，不得故意把 no-FF 调差。

## 14.1 方法组

```text
R0 repaired no-preview
R1 real-time measured-load feedforward
R2 direct predicted power to DAB
R3 old aggregate fixed-cap preview
R4 deterministic headroom-aware preview
R5 proposed robust multi-buffer task-energy MPC
R6 oracle upper bound
```

## 14.2 训练和测试分离

```text
training traces:
  only for weight/horizon tuning

validation/test traces:
  frozen parameters
```

所有方法调参预算相同。

## 14.3 清晰优势场景

同时运行：

### Nominal

```text
2.4 MW standard ramp
```

### Fast task ramp

```text
1.2 -> 2.4/3.0 MW in 5,10,20 ms
task announced 40..120 ms before start
```

### Reduced-storage design sweep

```text
Cmvdc = 1.0,0.75,0.5,0.25 x
C0 = 1.0,0.85,0.7 x
C1/C2 = 1.0,0.85,0.7 x
```

### Forecast errors

```text
amplitude ±5/10/20%
timing ±1/5/10/20 ms
delay 0/1/5/10/20 ms
dropout
task cancellation
unexpected insertion
```

## 14.4 预先固定的“明显优于”门槛

在硬约束全部满足的 selected task-transient set 上，R5 相对最佳可部署 baseline（R0或R1）至少满足以下之一，并同时满足代价约束：

### 路径 A：动态性能

```text
LVdc RMS error improvement >= 25%
LVdc IAE improvement >= 25%
max |Vlv-800| improvement >= 20%
recovery time improvement >= 20%
```

至少三项成立。

### 路径 B：功率密度/储能

```text
minimum Cmvdc needed for pass reduced >= 25%
或 total buffer capacitance/energy reduced >= 20%
```

### 路径 C：任务承载能力

```text
maximum admissible load ramp increased >= 30%
或 maximum step size increased >= 25%
```

### 代价限制

```text
arm RMS increase <= 5%
arm transient peak increase <= 10%
estimated loss increase <= 2% rated power or <= 10% relative
no extra hard-constraint violation
```

若 nominal plant 过于宽裕、R0 与 R5 都几乎不波动，不要通过调差 R0 制造差异；使用预先定义的 reduced-storage 或 fast-ramp design sweep，报告“minimum required storage”或“maximum admissible ramp”。

## 14.5 优化目标

统一复合目标：

\[
J =
w_v J_{LV}
+w_e J_{energy}
+w_i J_{current}
+w_s J_{saturation}
+w_l J_{loss}
+w_c J_{constraint}
\]

所有方法相同 hard constraints；不得给 R5 更宽限制。

---

# 15. W11：最终 full-switching 结果

## 15.1 筛选层次

为避免每次 3 小时：

```text
Level 1 unit tests / algebraic model
Level 2 repaired average model
Level 3 short full-switching subsystem tests
Level 4 selected complete full-switching runs
```

平均模型必须由 W8 的 full-switching identification 校准。

可使用 `parsim`/并行进程，但每个 worker 独立模型副本。

## 15.2 正式结果全部 continuous

在 OP equivalence 完全通过前：

```text
所有 final figures/tables 只用 t=0 continuous runs。
```

即使 OP 修复成功，也必须至少抽查 continuous 等价。

## 15.3 最终图

```text
1 topology and hierarchy
2 startup waveform
3 AC P/Q/PF and current symmetry
4 whole-SST energy closure
5 strong R0 baseline
6 R0/R1/R2/R3/R4/R5/R6 LVdc comparison
7 MVDC/FBSM/Vpri energy trajectories
8 task cancellation
9 forecast error robustness
10 minimum capacitance pass map
11 maximum ramp pass map
12 LV error–arm current–loss Pareto
13 controller execution time
```

## 15.4 最终表

```text
hard constraints
LVdc metrics
energy metrics
current/PF/THD
saturation/infeasible rate
loss
runtime
required capacitance
admissible ramp
```

---

# 16. 自动修复循环

新建：

```text
scripts/run_v003_repair_loop.m
```

逻辑：

```matlab
while ~allHardPass && iteration < maxIterations
    run static tests
    run current subsystem case
    classify failures by priority:
        AC truth
        startup
        current symmetry
        energy closure
        FBSM/MVDC energy
        DAB
        LVdc
        saturation
    patch only one root cause family
    run minimal reproducer
    if objective and hard-margin improve:
        commit candidate
    else
        revert candidate
    end
end
```

Codex 不能在每次失败后只写报告。报告之后必须立即进入下一次 patch/run。

每次保留：

```text
iteration config
commit SHA
metrics
failure class
decision keep/revert
```

---

# 17. 运行结果报告格式

每个大的 Workstream 完成后回复：

```markdown
## Completed repairs
- actual code changes
- equations
- physical interpretation

## Iterations performed
- number of attempts
- kept/reverted changes

## Exact results
- continuous startup
- P/Q/S/PF
- currents
- voltages
- energies
- saturation
- runtime

## Remaining work already started
- next running/implemented item

## Commits and artifacts
```

禁止用：

```text
gate failed，因此停止
等待批准后继续
```

应该写：

```text
gate failed，已进入对应 repair loop；以下是修复迭代和当前结果
```

---

# 18. 第一轮必须立即做的事

本轮不再做泛化审计，直接实施：

## 18.1 生产化 AC 修复

将 A2 合入正式 repaired controller/model。

## 18.2 official runner 改为 continuous

所有性能 case 暂时不加载 OP。

## 18.3 启动状态机最小版本

先实现：

```text
AC breaker open
controller prime
arm voltage match
synchronized breaker close
current-reference ramp
```

目标先把 `2.46 kA @ 2 us` 降到 `<1.2 kA`。

## 18.4 三相电流映射和联合控制

执行 phase/sign permutation truth test；实现 joint alpha-beta current MPC。

## 18.5 DC 环流前馈最小修复

在 DAB/load-off 和小负载下验证 DC common circulating reference：

```text
iZ_common_ff ≈ ±Pdc/(3*Vdc)
```

通过小扰动自动识别符号。

不要先做完整 FF。先得到：

```text
startup pass
balanced current
FBSM no-load no drift
```

## 18.6 第一轮不得停止于某一项失败

若 startup 仍失败，继续调整 breaker time、voltage matching、slew 和 insertion count，直到改善并给出最优结果。

第一轮结束最低交付：

```text
production repaired model/controller
continuous runner
startup current显著下降
actual current balance显著改善
common DC circulating-current path已生效
FBSM no-load drift显著收敛
```

---

# 19. 给 Codex 的直接执行提示

```text
完整阅读 docs/CODEX_TASKBOOK_v003_EXECUTE_TO_RESULT.md。

从现在开始，gate 失败不能作为停止理由；失败必须自动进入 repair loop。不得等待我逐阶段批准。

立即从当前 fix/v003-physical-baseline 分支继续：

1. 将已验证的 A2 线电压重构正式合入 repaired production model/controller；
2. 所有正式性能运行暂时从 t=0 continuous，禁止使用当前坏 OP；
3. 实现 AC-breaker + controller-prime + arm-voltage-match + synchronized close + current-reference ramp 的启动状态机，连续迭代直到 2 us 约2.46 kA尖峰降到1.2 kA以内；
4. 验证 Iabc 与 iAL-iAP 等 arm-derived currents 的 phase/sign/permutation；
5. 将三个独立相候选电流控制改为 joint alpha-beta predictive current controller，解决实际三相不平衡；
6. 新增 DC/common circulating-current reference，先用真实 DC power / (3*Vdc) 生成 feedforward，并用小扰动自动确认符号；
7. 将 total FBSM energy、phase energy、upper/lower energy 分开，不得继续只用 ePh-ePh0；
8. 在 DAB/load-off 和 0.3 MW 小负载下运行连续短 case，直到 FBSM 不再共同下降、三相电流平衡、AC功率真值闭合；
9. 不要开始最终 FF 前馈调参，但完成上述修复后自动继续任务书 W4-W11，不要停下来要求批准；
10. 最终必须交付同一 repaired controller 下 V003_TaskPreviewEnable=0/1 的公平对比，并满足任务书定义的明显优势门槛。

每次失败后必须继续 patch/run；回复中不得出现“gate失败所以停止”。
```
