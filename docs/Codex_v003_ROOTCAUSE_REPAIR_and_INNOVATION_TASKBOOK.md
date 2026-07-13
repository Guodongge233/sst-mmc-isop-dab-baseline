# Codex 完整任务书：v003 物理基线根因定位、修复与任务导向型预测控制创新对比

## 0. 任务目标

当前 PR #2 已经完成公平初态审计，但它暴露出的结果不能直接解释为“任务预测无效”。本任务的目标是按严格顺序完成：

1. 找出并修复 AC 电压语义、功率标定、控制端口含义和 operating-point 恢复问题；
2. 建立一个在 **无任何任务预测** 时也能独立满足电气约束的强基线；
3. 修复 MMC 总能量、相间能量、上下桥臂能量和环流控制；
4. 修复 DAB 的物理频率、相移更新、多模块功率测量和启动逻辑；
5. 用经过识别的模型重建任务能量控制；
6. 在同一物理基线、同一初态、同一约束和同一调参预算下，形成可发表的创新对比。

不得跳过物理基线直接调 proposed。不得把 broken B0 当作最终论文基线。不得通过忽略前 2 ms、手填 noFF 数字、改变电容或使用不同 OP 来制造改善。

---

# 1. 当前最优先的根因假设

## H1：Vabc 语义错误——phase-to-phase 被当作 phase-to-neutral

在此前上传的 `.slx` 中，顶层：

```text
Three-Phase V-I Measurement
VoltageMeasurement = phase-to-phase
LabelV = Vabc
```

三相源参数为：

```text
Voltage = 10000
```

而 controller 中：

```matlab
if max_abs(vabcMeas) > 100
    ea = vabcMeas(1);
    eb = vabcMeas(2);
    ec = vabcMeas(3);
end
```

随后直接使用：

```matlab
pGridMeasuredRaw = ea*iA + eb*iB + ec*iC;
current_ref_abc(ea,eb,ec,pGridToMmc,...)
```

如果输入实际是 `[Vab,Vbc,Vca]`，这两个计算都不成立。必须先确认当前 v003 模型是否仍然如此。

当前结果还提供了独立的物理矛盾：

B0 三相电流 RMS 平均值约 `122.25 A`。若电网是 10 kV line-to-line，则最大视在功率为：

```text
sqrt(3)*10 kV*122.25 A = 2.117 MVA
```

但当前 `P_grid_measured_plateau = 4.202 MW`，约为视在功率的 `1.984` 倍，违反 `|P| <= S`。

B3 同样：

```text
I_rms_avg = 115.82 A
S_max = 2.006 MVA
reported P = 3.892 MW
ratio = 1.940
```

因此 `PgridMeasuredRaw` 当前几乎肯定不是物理网侧有功功率。最可能原因就是 line-line 电压被当作 phase voltage，或者 Vabc 存在额外比例/端口语义错误。

## H2：MMC 没有共同总 FBSM 能量恢复通道

现 controller 的环流参考是：

```matlab
ePh0 = (ePhA + ePhB + ePhC)/3;
iCircRefA = KphaseEnergy*(ePhA-ePh0) + ...
iCircRefB = KphaseEnergy*(ePhB-ePh0) + ...
iCircRefC = KphaseEnergy*(ePhC-ePh0) + ...
```

当三相 FBSM 同时、等比例掉电时：

```text
ePhA = ePhB = ePhC
=> ePhA-ePh0 = ePhB-ePh0 = ePhC-ePh0 = 0
```

因此该通道只做三相间平衡，不恢复共同总能量。

此外：

```text
V001_KarmBal = 0
Circ100HzOptimizationEnable = 1
=> KulEnergy2w = 0
```

当前没有清晰、独立、可验证的：

```text
total FBSM energy reference
common/DC circulating-current reference
DC-side power feedforward
```

这与 B0 正常窗环流峰值 `1505 A`、FBSM 最低 `638 V` 高度一致。

## H3：外层能量 MPC 使用了错误功率和不完整能量模型

现有监督 MPC：

```matlab
eTotalNow = eMvdcNow + eFbsmDeviation;
energyDelta = eGrid - pLoad*H;
eMvdcPred = eMvdcNow + 0.80*energyDelta;
```

问题包括：

1. `eGrid` 基于疑似错误的 `PgridMeasuredRaw`；
2. 用 LV load power 直接代替 DAB 原边从 MVDC 抽取的功率；
3. 忽略 DAB/Vpri 储能和损耗；
4. `0.80` 无物理或辨识依据；
5. `vdcEst=sum(Vpri)` 被称为 MVDC，但没有与独立的物理 20 kV buffer 电压交叉核验；
6. 60 kJ reserve cap 接近当前 MVDC+FBSM 理论上行 headroom，容易导致 FBSM 过充。

## H4：`VdcL*IdcL` 不是 DAB 传输功率

用户已明确：

```text
VdcL = DAB 传输电感电压
IdcL = DAB 传输电感电流
```

因此：

```text
VdcL*IdcL = d(0.5*L*iL^2)/dt
```

它是电感瞬时储能变化率，整数开关周期平均应接近零，不是 DAB 原边或副边传输功率。不能把 DBG41/42 作为“物理 DAB 功率”证据。

## H5：DAB 频率与控制周期不匹配

当前：

```text
fs_DAB = 1.5 kHz
Tsw = 666.667 us
Ts_ctrl = 50 us
```

相移可在一个开关周期中更新约：

```text
666.667/50 = 13.333 次
```

这不符合标准周期同步 SPS 实现。

原项目物理设计目标曾是 20 kHz；若最终确认应为 20 kHz，则：

```text
Tsw = 50 us = Ts_ctrl
```

正好每周期更新一次。不得未经设计校核直接保留 1.5 kHz，也不得只改 fs 而不重算 L、phi、RMS/peak current、ZVS 和损耗。

## H6：启动尖峰包含两个不同问题

1. `t=2 us` 的约 `2.46 kA`：从零启动本身的开关/电压匹配/接触器/初始化问题；
2. `t=0.120002 s` 的约 `2.52 kA`：公共 OP 恢复首步额外冲击，可能是：
   - MATLAB Function persistent state 未完整恢复；
   - gate outputs 和 SPS electrical states 不连续；
   - 每次 runner 先重新写 chart.Script 导致恢复状态映射变化；
   - operating point 不包含某些离散开关状态；
   - 恢复边界处控制器与 powergui 调度顺序不同。

必须分别定位，不能合并成一个“启动峰值”。

---

# 2. 分支和文件政策

从 PR #2 当前 HEAD 新建：

```bash
git checkout paper/v003-robust-task-energy-mpc
git pull
git checkout -b fix/v003-physical-baseline
```

PR #2 保持 draft。新修复可继续推到 PR #2 分支，或单独开 draft PR，但不得合并 main。

保留：

```text
v002-pr1-reference
paper/v003-robust-task-energy-mpc
当前 B0/B3 失败结果
```

新建结果根目录：

```text
results/physical_baseline_v003/
  manifests/
  ac_semantics/
  op_resume/
  startup/
  energy_truth/
  mmc_baseline/
  dab_baseline/
  identification/
  comparisons/
  failures/
```

所有新文件必须带版本，不覆盖历史结果。

---

# 3. Phase A：AC 电压语义与功率真值审计

这是最高优先级。未通过前不得调任何控制增益。

## A1. 检查当前 v003 模型块参数

新建：

```text
scripts/audit_v003_ac_measurement_semantics.m
```

脚本必须找到：

```text
Three-Phase Source
Three-Phase V-I Measurement
Power Measurement (Three-Phase)
MPC_PR_SPS_Controller
```

输出并 fail-fast 检查：

```matlab
sourceVoltage = get_param(sourceBlock,'Voltage');
voltageMeasurementMode = get_param(viBlock,'VoltageMeasurement');
currentMeasurementMode = get_param(viBlock,'CurrentMeasurement');
```

同时记录：

```text
block path
SourceType
Voltage
InternalConnection
Frequency
VoltageMeasurement
LabelV
LabelI
```

写入：

```text
results/physical_baseline_v003/manifests/ac_measurement_semantics.json
docs/v003_ac_semantics_audit.md
```

必须明确回答：

```text
controller Vabc 当前到底是 [Va,Vb,Vc] 还是 [Vab,Vbc,Vca]？
```

不能只写“端口已连接”。

## A2. 增加 AC 真值日志

在模型中增加并记录：

```text
log_Vabc_raw
log_Iabc_raw
log_Pgrid_block
log_Qgrid_block
```

其中 `Pgrid_block/Qgrid_block` 来自模型中的 `Power Measurement (Three-Phase)`，作为独立参考。

增加 controller DBG：

```text
Vraw1/Vraw2/Vraw3
VphaseA/VphaseB/VphaseC
Pgrid_pseudo_raw
Pgrid_true_abc
Qgrid_true_abc
Vll_rms_est
Vphase_rms_est
Iline_rms_est
PF_est
```

DBG 扩展为固定维度，例如 `120x1`；更新端口审计和日志脚本。

## A3. 若输入为 phase-to-phase，执行明确转换

优先保留 line-line 传感器，转换为零序为零的虚拟相电压。假设输入顺序为：

```text
[Vab,Vbc,Vca]
```

使用：

```matlab
function [va,vb,vc,closure] = vll_to_virtual_phase(vab,vbc,vca)
closure = (vab+vbc+vca)/3.0;
vab = vab-closure;
vbc = vbc-closure;
vca = vca-closure;

va = (vab-vca)/3.0;
vb = (vbc-vab)/3.0;
vc = (vca-vbc)/3.0;

z = (va+vb+vc)/3.0;
va = va-z;
vb = vb-z;
vc = vc-z;
end
```

先用合成三相正弦做单元测试，确认重构误差小于 `1e-12 pu`。

禁止直接把 `[Vab,Vbc,Vca]` 重命名为 `[Va,Vb,Vc]`。

## A4. 修正功率计算

必须定义：

```matlab
pGridTrue = va*iA + vb*iB + vc*iC;
```

不能再使用：

```matlab
Vab*iA + Vbc*iB + Vca*iC
```

如使用 Clarke：

```matlab
pGridTrue = 1.5*(vAlpha*iAlpha + vBeta*iBeta);
qGridTrue = 1.5*(vBeta*iAlpha - vAlpha*iBeta);
```

两种计算必须一致，误差小于 `0.5%`。

## A5. 修正电流参考

`current_ref_abc` 必须只接收重构后的 phase voltage：

```matlab
[iAref,iBref,iCref] = current_ref_abc(va,vb,vc,pGridRef,Imax);
```

在 10 kV line-line、2.4 MW、PF=1 时，理论 line current：

```text
I_rms = 2.4e6/(sqrt(3)*10e3) = 138.56 A
```

考虑损耗后应略高，不能出现“5 MW 命令却只有约 122 A RMS”的无解释状态。

## A6. 物理一致性断言

新建：

```text
tests/test_v003_ac_power_truth.m
```

每个稳态窗检查：

```matlab
S_ll = sqrt(3)*Vll_rms*Iline_rms;
assert(abs(PgridTrue) <= 1.02*S_ll);
assert(abs(PF) <= 1.02);
assert(abs(PgridTrue-PgridBlock) <= max(0.02*abs(PgridBlock),20e3));
assert(abs(PgridTrue-PgridClarke) <= max(0.005*abs(PgridTrue),5e3));
```

另检查：

```text
Vll_rms ≈ 10 kV
Vphase_rms ≈ 10/sqrt(3) kV
Vab+Vbc+Vca ≈ 0
Va+Vb+Vc ≈ 0
```

## A7. 四组短诊断

先关闭 DAB 和负载，只跑到 0.16–0.18 s：

```text
A0 frozen current code
A1 forced analytical phase voltage（仅诊断，不作为最终）
A2 Vll -> virtual phase conversion（候选正式修复）
A3 measurement block 改 phase-to-ground（仅交叉核验）
```

比较：

```text
Pgrid block
Pgrid computed
iRef
Iabc
PF/Q
arm current
FBSM energy drift
```

若 A2 和 A3 一致，而 A0 异常，则确认 H1。

### Phase A 验收

必须满足：

```text
|PgridTrue| <= S
PgridTrue 与 Power Measurement block 相符
PF 合理
current reference 幅值合理
Vabc 语义在文档中明确
```

完成后提交：

```text
fix: correct AC voltage semantics and grid-power measurement
```

---

# 4. Phase B：Operating-point 恢复真值审计

在 Phase A 修复后执行。

## B1. 连续运行与分段恢复对照

建立同一个 preview-off、DAB-off、load-off case：

```text
C0: 连续 0 -> 0.20 s
S0: 0 -> 0.12 s 保存 OP，再 0.12 -> 0.20 s 恢复
S1: 同 S0，但恢复前不再调用 sync 脚本
S2: 同 S0，但使用 Fast Restart 分叉
S3: 使用完整 final simulation state/operating point 的另一种官方保存方式
```

比较 `0.119–0.125 s`：

```text
six arm currents
Iabc
all FBSM capacitor voltages
Vpri
MVDC
LVdc
all PWM vectors
nAP/nAL/.../nCL
pHold
pGridFilt
phiHold
filter states
controller timestamps
```

## B2. Gate 连续性

记录 branch 前最后一拍与恢复后第一拍：

```text
Hamming distance of each PWM vector
arm insertion count difference
vArmRef difference
phi difference
carrier phase difference
```

如果恢复首步 PWM 大范围变化，必须定位状态没有恢复的具体 block。

## B3. 禁止每次运行无条件重写 chart

检查：

```matlab
sync_v003_phase01_baseline(...)
```

是否在 runner 每次运行时重新执行：

```matlab
chart.Script = controllerText;
```

即便文本相同，也要测试它是否导致 Stateflow/MATLAB Function persistent state 或 checksum 改变。

修改为：

```text
只有 source hash 与 chart script hash 不一致时才写入；
捕获 OP 后，所有分叉 case 不再修改 chart；
模型编译和 OP 必须对应同一 compiled checksum。
```

## B4. 恢复误差门槛

连续和恢复 case 在 branch 后一个开关周期内：

```text
V/I/energy 差异 < 正常 ripple 的 1%
PWM 状态连续
不得产生仅恢复 case 存在的 >10% 额外电流峰值
```

若无法满足，论文主对比先使用完整 0 s 连续运行；OP 只用于非最终筛选。

提交：

```text
fix: make operating-point resume electrically continuous
```

---

# 5. Phase C：从零启动尖峰诊断和安全状态机

必须先在 Phase A 修复后重新测量，因为错误的 Vabc 本身可能导致 t=2 us 冲击。

## C1. 首 100 us 高分辨率日志

记录每个 `2 us` powergui step：

```text
source Va/Vb/Vc and Vab/Vbc/Vca
iAP/iAL/.../iCL
Iabc
vArmRef of six arms
actual inserted arm voltage
nAP/nAL/.../nCL
all six PWM state counts
MVDC voltage
FBSM min/max
controller mode/state
```

生成：

```text
results/physical_baseline_v003/startup/first_100us.csv
results/physical_baseline_v003/startup/first_100us.png
```

## C2. 启动分解测试

依次运行：

```text
C0 AC breaker open, all MMC gates blocked
C1 AC breaker open, FBSM/MVDC initialized
C2 controller running and synchronized, breaker still open
C3 breaker closes at grid-synchronized instant, modulation ramped
C4 DAB bridges start at zero-transfer state
C5 DAB phase-shift capability ramped
C6 load enabled
```

每一步只增加一个动作。

## C3. 建立启动状态机

禁止在 t=0 把理想电网直接硬接到未匹配的 arm voltage。

状态建议：

```text
S0 parameter validation / gates blocked
S1 FBSM and MVDC precharge
S2 voltage and phase synchronization
S3 MMC modulation ramp with current limit
S4 MMC energy settle
S5 DAB both bridges switching synchronously at zero phase
S6 DAB phase limit ramp
S7 LVdc regulation
S8 load enable
S9 normal operation
S10 fault/fallback
```

需要输出：

```text
startup_state
state_transition_reason
current_limit_active
modulation_limit_active
```

## C4. 启动验收

不得忽略前 2 ms。要求：

```text
raw peak < 设计器件脉冲电流限制
FBSM 不超设计上下限
MVDC/LVdc 不出现未解释的巨大瞬变
无 gate runt pulse
无接触器闭合冲击
```

现有 `1.2 kA` 可暂作 gate，但最终限制必须由器件与臂电感设计推导。

提交：

```text
feat: add synchronized current-limited SST startup
```

---

# 6. Phase D：建立全链路功率与能量真值账本

在任何 MPC 调参前必须完成。

## D1. 增加真实测量

至少记录：

```text
P_ac_true          三相 AC 端物理有功
Q_ac_true
P_mmc_dc           MMC DC 端功率
V_mvdc_physical    4 mF buffer 的真实端电压
I_mvdc_buffer
P_dab_primary      24 模块原边端口功率之和
P_dab_secondary    24 模块副边端口功率之和
P_load
```

不得继续把 `sum(Vpri)` 在所有场合称为物理 MVDC bus voltage；必须与独立 buffer voltage 对照。

## D2. 正确的 DAB 功率

不要使用：

```matlab
sum(VdcL.*IdcL)
```

作为传输功率。

优先加入：

```text
每模块 DAB primary DC-port current sensor
每模块 secondary DC-port current sensor
```

然后：

```matlab
Ppri = sum(Vpri .* Ipri_dc);
Psec = sum(Vlv_module .* Isec_dc);
```

若暂时不能加 DC 端传感器，则记录桥臂方波端口电压：

```text
vBridgePri_j
vBridgeSecReferred_j
iL_j
```

周期平均：

```matlab
Ppri_j = mean(vBridgePri_j*iL_j);
Psec_j = mean(vBridgeSecReferred_j*iL_j);
```

## D3. 全部储能

计算：

```matlab
W_FBSM = sum(0.5*C0*Vsm.^2);
W_MVDC = 0.5*Cmvdc*Vmvdc^2;
W_Vpri = sum(0.5*C1*Vpri.^2);
W_LV = 0.5*(24*C2)*Vlv^2;
W_arm_L = sum(0.5*Larm*iarm.^2);
W_dab_L = sum(0.5*Ldab*iL.^2);
```

## D4. 能量闭合

构造：

```matlab
Wtotal = W_FBSM + W_MVDC + W_Vpri + W_LV + W_arm_L + W_dab_L;
P_residual = P_ac_true - P_load - dWtotal/dt - P_known_losses;
```

导数必须先按整数开关周期平均/平滑，不能直接对开关纹波差分。

分别建立：

```text
AC-to-MMC energy balance
MMC-to-MVDC balance
DAB primary/secondary balance
LVdc balance
whole-SST balance
```

## D5. 验收

在稳态和负载瞬态中：

```text
whole-system energy residual RMS < 3% rated power
peak residual < 10% rated power（去除已解释的开关边沿）
P_ac/P_dc/P_dab/P_load 符号一致
```

若不闭合，继续查测量、方向、传感器比例，不得调 controller。

提交：

```text
test: add full-chain SST power and energy audit
```

---

# 7. Phase E：修复无预测 MMC 基线

目标：建立 `B0R_repaired_no_preview`。此基线必须不依赖任何未来任务信息，但允许使用实时测量和标准能量控制。

## E1. 分层测试顺序

按以下顺序，每一层通过后才能进入下一层：

```text
E0 MMC only, DAB blocked, load off
E1 MMC + MVDC, DAB zero transfer
E2 DAB enabled, LVdc no load
E3 0.3 MW CPL
E4 1.2 MW CPL
E5 2.4 MW CPL steady
E6 0 -> 2.4 MW ramp
E7 2.4 -> 1.6/0 MW fall
```

## E2. 修正共同总能量通道

定义：

```matlab
Wsm = sum(0.5*C0*Vsm.^2);
WsmRef = 132*0.5*C0*VcapNom^2;
eWsm = WsmRef-Wsm;
```

不要只使用 `ePhA-ePh0`。

建议将环流参考拆为：

```text
iCircRef_phase =
    iCircDCFeedforward
  + iCommonEnergyCorrection
  + iPhaseEnergyBalance
  + iUpperLowerBalance/2w component
```

其中 DC 分量符号必须通过功率方向实验识别，不得凭直觉硬编码。

标准验证关系：

```text
mean(iCircA+iCircB+iCircC)
与 MMC DC current / DC power 的方向和大小一致
```

可以采用：

```matlab
iDcEq = signed(PdcMeasured)/(3*max(Vmvdc,1));
iCommon = K_E*eWsm;
```

但最终若坚持 PI-free，可将 `iCommon` 由有限候选能量 MPC 产生，而不是积分器。

## E3. 相间和上下桥臂能量

分别定义：

```text
W_phase_A/B/C
W_upper_A/B/C
W_lower_A/B/C
```

控制目标：

```text
total energy
phase-energy balance
upper/lower balance
module sorting
```

四者不得混为一个增益。

## E4. 强基线要求

B0R 应使用与 proposed 相同的：

```text
AC voltage conversion
grid current inner loop
MMC energy inner/outer loops
circulating controller
DAB controller
startup state machine
constraints
plant
initial state
```

唯一缺失的是未来 forecast reserve。

## E5. B0R 验收

正常运行：

```text
792 <= Vlv <= 808 V
FBSM 每个模块保持设计范围
Vpri 保持设计范围
MVDC 保持设计范围
no sustained energy drift
no sustained current-command saturation
circulating current 不出现 700–1500 A 级失控
Pgrid_true ≈ Pload + losses + dW/dt
```

至少持续：

```text
2.4 MW 满载平台 >= 0.2 s
下降和恢复 >= 0.2 s
```

提交：

```text
fix: establish constraint-satisfying no-preview MMC baseline
```

---

# 8. Phase F：DAB 物理设计和控制修复

## F1. 先保留 1.5 kHz 做 forensic，不作为最终论文配置

保存：

```text
forensic_fs_1p5k
```

不得与物理最终配置混淆。

## F2. 核对原设计是否为 20 kHz

建立：

```text
scripts/design_dab_operating_point_v003.m
docs/v003_dab_design.md
```

对候选 `fs` 计算：

```matlab
A = Vpri*(n*Vlv)/(2*fs*Lsigma);
Pmodule = A*d*(1-d);
phi = pi*d;
```

额定：

```text
Pmodule = 2.4 MW/24 = 100 kW
```

覆盖：

```text
Vpri = 0.9..1.1 pu
Vlv = 792..808 V
Lsigma tolerance
```

输出：

```text
required phi
Pmax
inductor peak/RMS current
transformer RMS current
transition current/ZVS margin
flux density
copper/core loss
semiconductor conduction/switching loss
```

如果确认 20 kHz：

```text
Tsw = 50 us = Ts_ctrl
```

相移只能在周期边界更新一次。

## F3. 周期同步 SPS

实现：

```text
carrier phase accumulator
switching-period boundary pulse
phi_next -> phi_active only on boundary
```

要求：

```text
no mid-cycle phi changes
no runt pulse
24-module interleaving retained
```

## F4. DAB 启动

建议：

```text
all modules remain electrically connected
both bridges begin synchronized at phi=0
gate states established before phase ramp
phi limit ramps only at carrier boundary
```

不要逐模块断开 ISOP。

## F5. Vpri 平衡

`KpriBal=0` 时不得声称主动均衡。

实现零和模块功率偏置：

```matlab
deltaPj = Kpri*(Wpri_j-Wpri_avg);
deltaPj = deltaPj-mean(deltaPj);
```

在总 DAB 功率不变的约束下分配各模块 phi。

## F6. DAB 验收

```text
model power 与 measured primary/secondary power误差 < 5%
LVdc ±1%
Vpri spread 合理
phi/phi-slew/module power saturation可统计
startup无104 Vpp异常
controller execution within deadline
```

提交：

```text
fix: align DAB design, power measurement, and cycle-synchronous MPC
```

---

# 9. Phase G：重新辨识 MMC/DAB 通道

不得复用旧 PI 平均模型的 `37 ms/0.72`。

## G1. 识别对象

在已修复 plant/controller 上识别：

```text
MMC power command -> true Pgrid
MMC power command -> W_FBSM
MMC power command -> W_MVDC
common circulating command -> W_FBSM
DAB phi -> P_DAB_primary
DAB phi -> P_DAB_secondary
P_DAB -> LVdc energy
```

## G2. 工作点

```text
0.3 MW
1.2 MW
2.4 MW
```

扰动：

```text
small step
PRBS
up/down
multiple amplitudes
```

## G3. 输出

```text
delay10
rise10-90
settling
static gain
energy-equivalent lead
model NRMSE
confidence interval
```

拟合模型例如：

```matlab
Pgrid(k+1) = ag*Pgrid(k) + bg*uMMC(k);
Pdab(k+1)  = ad*Pdab(k) + bd*phi(k);
```

## G4. 选择 horizon

根据：

```text
identified response
task notification lead
forecast uncertainty
communication delay
available headroom
```

确定：

```text
supervisory sample
execution horizon
preview horizon
```

不再硬编码 37 ms、40 ms、120 ms、0.72。

提交：

```text
feat: identify repaired MMC and DAB power-energy paths
```

---

# 10. Phase H：重建可发表的任务导向型预测能量协调控制

新方法名称：

> Robust Task-Oriented Multi-Timescale Predictive Energy Coordination

## H1. 预测不直接变为 DAB 功率

长时 forecast 只进入任务能量管理器：

```text
forecast power trajectory
-> robust energy requirement
-> headroom-aware reserve allocation
-> MMC supervisory MPC
```

DAB 只使用：

```text
actual LVdc state
real-time load
short electrical state prediction
```

## H2. 预测误差集

输入必须包含：

```text
PredTime
PredPower
PredSigma/errorBound
PredN
PredValid
PredTimestamp
TaskCancel
```

计算：

```matlab
PworstUp = PredPower + kSigma*PredSigma;
PworstDown = PredPower - kSigma*PredSigma;
```

## H3. 双向任务能量

上升：

```matlab
EreqUp = integral(max(PworstUp-PsourcePred,0));
```

下降/取消：

```matlab
EreqDown = integral(max(PsourcePred-PworstDown,0));
```

必须处理：

```text
任务取消
任务提前结束
负载意外下降
预测错误导致的过充
```

## H4. 实时 headroom

每拍计算：

```text
Ehead_MVDC_up/down
Ehead_FBSM_up/down
Ehead_Vpri_up/down
Eusable = rho*sum(headroom)
```

使用各模块 min/max，不只用平均值。

禁止固定：

```text
eTarget = min(Efuture,60 kJ)
```

## H5. 多缓冲分配

求解：

```text
DeltaE_MVDC
DeltaW_FBSM
DeltaW_Vpri
```

目标同时最小化：

```text
headroom utilization
predicted arm current
loss
voltage deviation
energy imbalance
```

约束：

```text
reserve sum >= robust task energy
individual buffer limits
current/ramp limits
```

若能量需求不可行：

```text
infeasible flag
slack
safe saturation
scheduler curtailment request interface
```

## H6. 多步候选 MPC

固定计算量、codegen-safe：

```text
4 control blocks
increment set {-dP,0,+dP}
81 candidate sequences
```

在完整 horizon 上预测：

```text
Pgrid
W_FBSM
W_MVDC
W_Vpri
arm-current proxy
constraint margins
```

硬约束违反序列直接剔除。

---

# 11. 最终基线和创新对比

保留旧失败结果，但论文比较使用以下 repaired cases：

## R0：B0R repaired no-preview all-MPC

- 无未来信息；
- 强基线；
- 必须独立通过所有约束。

## R1：real-time measured load feedforward

- 仅当前测量；
- 无预测。

## R2：direct predicted power to DAB

- 用于证明长预测送 DAB 的错误；
- 不故意调差。

## R3：old v002 aggregate task-energy preview

- 当前 PR #1 方法；
- 使用修复后的 AC/功率/启动内层；
- 保留其 aggregate、fixed 60 kJ 的结构作为消融。

## R4：deterministic headroom-aware energy preview

- 正确能量转换和 headroom；
- 暂不含预测误差鲁棒性。

## R5：proposed robust multi-buffer task-energy MPC

- 完整主方法。

## R6：oracle upper bound

- 真实未来轨迹；
- 只作上界。

### 单变量原则

R0–R6 共用：

```text
plant
startup
AC measurement conversion
inner current controller
MMC energy baseline
DAB controller
constraints
operating point/initial conditions
load truth
```

只允许方法定义中明确列出的预测/能量管理差异。

---

# 12. 实验重点不能只看 LVdc Vpp

当前 repaired plant 在大电容配置下可能所有方法都能满足 ±1%，此时 preview 的价值可能不是“短窗 Vpp 降很多”，而是：

1. 更小的 MVDC/FBSM/Vpri 电容仍满足 ±1%；
2. 更快的任务 ramp；
3. 更低的储能最低点；
4. 更少的约束触发；
5. 预测误差下更高安全率；
6. 更短恢复时间；
7. 更低的任务 admission/curtailment需求。

因此必须增加：

```text
minimum capacitance required to pass
maximum admissible load ramp
minimum energy headroom
constraint violation probability
```

建议做：

```text
Cmvdc = 0.25x,0.5x,0.75x,1.0x
C0 = 0.7x,0.85x,1.0x
C1/C2 = 0.7x,0.85x,1.0x
```

如果 R5 能在更小储能下保持 ±1%，这比单一名义工况 Vpp 改善更有论文价值。

---

# 13. 最终指标

## 电压

```text
Vlv min/max/pp
RMS error
IAE/ITAE
time outside 792..808
rise/fall/cancel recovery
MVDC range
```

## 电流和电能质量

```text
phase RMS/peak
six-arm raw peak
circulating DC/100Hz/RMS/peak
THD
PF
Q
```

## 储能

```text
W_FBSM/MVDC/Vpri/LV
headroom
min/max/std
phase/upper-lower spread
reserve tracking
```

## 功率真值

```text
P_ac_true
P_mmc_dc
P_dab_primary
P_dab_secondary
P_load
energy residual
```

## 控制

```text
phi saturation
phi slew saturation
module power saturation
MPC feasible candidate count
infeasible rate
slack
fallback duration
forecast age
execution time
```

## 代价

```text
loss estimate
extra precharge energy
switching activity
arm-current penalty
required capacitance
```

---

# 14. 硬门槛

任何论文主结果必须：

```text
AC power truth audit PASS
whole-chain energy audit PASS
continuous vs OP-resume equivalence PASS
startup raw current PASS
792 <= Vlv <= 808
FBSM/Vpri/MVDC limits PASS
no unexplained energy drift
no hidden saturation
controller deadline PASS
```

R5 相对最佳可部署 baseline 必须形成至少一种明确收益：

```text
statistically significant voltage/recovery improvement
或显著降低 required capacitance
或显著提高 admissible ramp
或降低 constraint violation probability
```

同时电流和损耗代价必须报告，不能只选一个有利窗口。

---

# 15. 第一轮立即执行内容

本轮只执行 Phase A 和 Phase B 的诊断，不进入增益调节。

Codex 必须完成：

1. 检查当前 v003 `Three-Phase V-I Measurement` 的 `VoltageMeasurement`；
2. 检查三相源 10 kV 参数究竟是 line-line RMS 还是 phase RMS；
3. 加入独立三相 Power Measurement P/Q 日志；
4. 证明当前 `PgridMeasuredRaw` 是否违反 `|P|<=S`；
5. 实现 Vll -> virtual phase 转换，但先做 A0–A3 对照；
6. 修正 `current_ref_abc` 和 `pGridTrue`；
7. 从 0 连续运行一个短 MMC-only case；
8. 做 continuous vs OP-resume 边界对照；
9. 明确 `2.46 kA @ 2 us` 与 `2.52 kA @ resume` 各自是否仍存在；
10. 输出：
   - `docs/v003_ac_semantics_audit.md`
   - `docs/v003_op_resume_audit.md`
   - `results/physical_baseline_v003/ac_semantics/*.csv/png`
   - `results/physical_baseline_v003/op_resume/*.csv/png`

第一轮结束必须逐项回答：

```text
Vabc 的真实含义是什么？
原 PgridMeasured 为什么约为物理上限的 2 倍？
修正后 Pgrid、PF、Q、Iref、Iabc 各是多少？
FBSM 掉电是否明显缓解？
t=2 us 尖峰是否由错误 Vabc 引起？
OP 恢复尖峰是否是恢复机制伪影？
是否可以进入 MMC 总能量控制修复？
```

---

# 16. Codex 每轮回复格式

```markdown
## Scope
本轮严格执行的 phase 和未执行内容

## Root-cause evidence
- hypothesis
- exact signal/block/code evidence
- falsification test
- result

## Files changed
- path
- purpose

## Commands executed
- exact MATLAB/git commands

## Numerical results
- physical units
- windows
- continuous/resume distinction
- pass/fail

## Energy/power consistency
- P, Q, S, PF
- energy residual
- sensor semantics

## Remaining blockers
- unresolved physical issue
- next exact experiment

## Commits
- SHA and message
```

禁止只写“已经修复”。必须提供能够证伪替代假设的实验。

---

# 17. 推荐 commit 顺序

```text
test: audit AC voltage and power semantics
fix: convert line-line measurements to virtual phase voltages
test: cross-check grid power against physical P/Q measurement
test: compare continuous and operating-point resume trajectories
fix: preserve controller and switching states across OP resume
feat: add synchronized current-limited startup
test: add whole-SST energy conservation audit
fix: restore common MMC capacitor-energy control
fix: establish strong no-preview all-MPC baseline
fix: make DAB cycle-synchronous and physically measured
feat: identify repaired power-energy paths
feat: add headroom-aware task-energy manager
feat: add robust multi-buffer predictive MPC
test: add fair innovation baselines and ablations
docs: add paper claim-evidence matrix
```

---

# 18. 给 Codex 的首轮直接指令

复制下面文字：

```text
完整阅读 docs/CODEX_TASKBOOK_v003_ROOTCAUSE_REPAIR.md。

本轮只执行 Phase A 和 Phase B 的诊断。禁止调 MPC 权重，禁止开发 R5 proposed，禁止改电容，禁止忽略任何电流尖峰。

最高优先级验证：
当前 v003 的 Three-Phase V-I Measurement 是否配置为 phase-to-phase，而 controller 是否将其作为 Va/Vb/Vc 使用。

必须用 get_param 给出块参数证据，并新增独立 Power Measurement P/Q 日志。根据 10 kV line-line 和实际 I_rms 计算 S，验证当前 PgridMeasured 是否违反 |P|<=S。

若 Vabc=[Vab,Vbc,Vca]，实现并单元测试：
Va=(Vab-Vca)/3
Vb=(Vbc-Vab)/3
Vc=(Vca-Vbc)/3

然后让 current_ref_abc 和 PgridTrue 只使用 Va/Vb/Vc。

运行 A0 frozen、A1 analytical phase、A2 Vll conversion、A3 phase-to-ground cross-check 四个短 case。不得只运行修复后 case。

随后运行 continuous 0->0.20 s 与 0->0.12 + resume->0.20 s 对照，判断 0.120002 s 的 2.52 kA 是否为 OP 恢复伪影。必须记录 branch 前后 PWM Hamming distance、插入模块数、pHold/phiHold/filter timestamps 和全部六桥臂电流。

输出 docs/v003_ac_semantics_audit.md 和 docs/v003_op_resume_audit.md，并明确回答：
1. Vabc 真实含义；
2. 旧 PgridMeasured 约 2 倍的原因；
3. 修复后的 P/Q/S/PF；
4. 修复后的 iRef/Iabc；
5. FBSM 能量漂移是否改善；
6. t=2 us 和 resume 尖峰是否仍存在；
7. 是否满足进入 MMC 总能量修复的 gate。

没有独立 P/Q 真值和 |P|<=S 验证，不得声称问题解决。
```
