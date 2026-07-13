# v003 AC 电压语义与功率真值审计

## 1. 范围与结论

本报告仅覆盖任务书 Phase A。未调 MPC 权重、未开发 R5 proposed、未修改任何电容，也未忽略前 2 ms 电流。

结论是：原 v003 模型的 `Three-Phase V-I Measurement` 输出是瞬时线电压 `[Vab,Vbc,Vca]`，而冻结控制器把它直接当成相电压 `[Va,Vb,Vc]`，同时用于 `current_ref_abc` 和 `PgridMeasuredRaw`。这是已复现的接口语义错误。

候选修复采用零序为零的线电压重构：

```matlab
Va = (Vab-Vca)/3;
Vb = (Vbc-Vab)/3;
Vc = (Vca-Vbc)/3;
```

A2 线电压重构与 A3 独立 phase-to-ground 交叉核验在 P/Q、参考电流、实际电流、FBSM 能量和 raw arm-current peak 上数值一致。Phase A 的 AC 语义与功率真值 gate 通过；但 FBSM 总能量漂移和 `t=2 us` 启动尖峰没有解决。

## 2. `get_param` 块参数证据

执行：

```matlab
audit_v003_ac_measurement_semantics
```

原始证据保存在：

```text
results/physical_baseline_v003/manifests/ac_measurement_semantics.json
```

| 对象 | `get_param` 参数 | 实际值 | 含义 |
|---|---|---:|---|
| Three-Phase Source | `Voltage` | `10000` | 10 kV RMS |
| Three-Phase Source | `MaskPrompts{Voltage}` | `Phase-to-phase voltage (Vrms):` | 10 kV 是 line-line |
| Three-Phase Source | `InternalConnection` | `Y` | 星形、未显式接地 |
| Three-Phase Source | `Frequency` | `50` | 50 Hz |
| Three-Phase V-I Measurement | `VoltageMeasurement` | `phase-to-phase` | 输出线电压 |
| Three-Phase V-I Measurement | `CurrentMeasurement` | `yes` | 输出三相线电流 |
| Three-Phase V-I Measurement | `LabelV` | `Vabc` | 名称不能改变物理语义 |
| Three-Phase V-I Measurement | `LabelI` | `Iabc` | 三相电流 |
| Power Measurement | `F/K/Seq/Ts` | `50/1/Positive/1e-6` | 独立三相 P/Q 参考 |

冻结控制器中同时存在：

```matlab
ea = vabcMeas(1);
eb = vabcMeas(2);
ec = vabcMeas(3);
pGridMeasuredRaw = ea*iA + eb*iB + ec*iC;
[iAref,iBref,iCref] = current_ref_abc(ea,eb,ec,pGridToMmc,Imax);
```

因此 `Vabc` 的真实含义是 `[Vab,Vbc,Vca]`，旧控制器假设则是 `[Va,Vb,Vc]`。

## 3. 独立 P/Q 真值链路

诊断模型新增独立矩阵增益：

```matlab
(1/3)*[1 0 -1; -1 1 0; 0 -1 1]
```

它只给 `Power Measurement (Three-Phase)` 提供重构后的相电压，不复用控制器内部 P/Q 计算。新增日志：

```text
log_Vabc_raw
log_Iabc_raw
log_Pgrid_block
log_Qgrid_block
```

控制器同时记录 true abc、Clarke 和 legacy pseudo power。A2 稳态窗 `0.14-0.18 s` 的结果为：

| 指标 | 数值 |
|---|---:|
| `PgridTrue = Va*iA+Vb*iB+Vc*iC` | `153381.165 W` |
| Clarke P | `153381.165 W` |
| 独立 Power Measurement P | `155381.355 W` |
| true Q | `-9244.510 var` |
| 独立 Power Measurement Q | `-5121.754 var` |
| `Vll_rms` | `9999.999999963 V` |
| `Vphase_rms` | `5773.502692 V` |
| 三相等效 `Iline_rms` | `8.883826 A` |
| `S=sqrt(3)*Vll*Iline` | `153872.379 VA` |
| true PF | `0.998189` |
| `|Ptrue|/S` | `0.996808` |
| `Ptrue-Pblock` 绝对误差 | `2000.190 W` |
| abc-Clarke P 绝对误差 | `2.91e-11 W` |

所以修复后的真值满足 `|P| <= 1.02*S`，并与独立 Power Measurement 和 Clarke 计算相符。

## 4. 旧功率为何接近物理上限两倍

冻结 B0 满载平台曾报告：

```text
I_rms_avg = 122.25 A
S = sqrt(3)*10 kV*122.25 A = 2.117 MVA
PgridMeasured = 4.202 MW
|P|/S = 1.984
```

这不可能是物理有功功率。原因不是负载真的从 10 kV 电网取得 4.2 MW，而是把幅值大 `sqrt(3)` 倍且相位旋转 30 度的线电压直接与相电流点乘。该运算不再是三相瞬时有功功率，比例还会随功率因数和控制轨迹变化，所以不能简单用一个常数事后缩放。

在 A2 的轻载诊断窗中，同一错误公式仍给出 `237146.376 W`，相对真实 `S=153872.379 VA` 为 `1.54119 pu`，继续违反物理边界。A3 phase-to-ground 下 legacy pseudo power 降为 `155150.370 W`，进一步证明错误来自电压语义，而非真实功率通道。

## 5. A0-A3 对照

四组 case 均关闭 DAB、负载和 preview，运行至 `0.18 s`；没有只跑修复后 case。

| Case | 电压路径 | P true / block (kW) | Q true (kvar) | S (kVA) | PF | `iRef rms A/B/C` (A) | `Iabc rms A/B/C` (A) | FBSM 漂移 | raw arm peak |
|---|---|---:|---:|---:|---:|---|---|---:|---:|
| A0 | frozen legacy | `136.564 / 146.198` | `261.492` | `296.143` | `0.46292` | `29.133/29.101/29.140` | `22.844/4.878/18.203` | `-9.26074%` | `2463.362 A @ 2 us` |
| A1 | analytical phase | `153.381 / 155.381` | `-9.245` | `153.872` | `0.99819` | `8.910/8.910/8.910` | `1.680/10.216/11.383` | `-8.21437%` | `2462.955 A @ 2 us` |
| A2 | Vll conversion | `153.381 / 155.381` | `-9.245` | `153.872` | `0.99819` | `8.910/8.910/8.910` | `1.680/10.216/11.383` | `-8.21437%` | `2462.955 A @ 2 us` |
| A3 | phase-to-ground | `153.381 / 155.381` | `-9.245` | `153.872` | `0.99819` | `8.910/8.910/8.910` | `1.680/10.216/11.383` | `-8.21437%` | `2462.955 A @ 2 us` |

A2 与 A3 的受控量逐项一致，验证重构公式。平衡 `iRef` 幅值合理，但实际三相 RMS 仍明显不均衡；这是后续电流环/物理启动诊断问题，不能用本次 AC 语义修复掩盖。

## 6. FBSM 与启动峰值判断

修复使 FBSM 能量漂移从 `-13239.613 J (-9.26074%)` 改善到 `-11743.672 J (-8.21437%)`，改善 `1495.941 J` 或 `1.04637` 个百分点。它是有限的真实收益，不是总能量控制已修复的证据。

修复后的全窗 FBSM 电压为 `1023.269-1129.304 V`。`t=2 us` raw arm-current 仍为 `2462.955 A`，远高于临时 `1.2 kA` gate，因此启动问题未解决。

## 7. 测试、文件与提交

执行命令：

```powershell
matlab -batch "addpath(genpath(pwd)); audit_v003_ac_measurement_semantics"
matlab -batch "addpath(genpath(pwd)); run_v003_ac_semantics_cases(true)"
matlab -batch "addpath(genpath(pwd)); rebuild_v003_ac_semantics_summary"
matlab -batch "results=runtests('tests/test_v003_ac_power_truth.m'); assertSuccess(results)"
```

单元/结果回归测试共 `7/7 PASS`，包括 `1e-12 pu` 重构、线电压 closure、abc/Clarke P 一致、额定 S 边界、控制器静态路径、记录 case 物理判据以及 A2/A3 一致性。

主要修改文件：

```text
controllers/MPC_PR_DAB_Controller_v003_acdiag_v001.m
models/TFFMMC_fullMMC_ISOPDAB_v003_acdiag_v001.slx
models/TFFMMC_fullMMC_ISOPDAB_v003_acdiag_A3_ptg_v001.slx
scripts/audit_v003_ac_measurement_semantics.m
scripts/run_v003_ac_semantics_cases.m
scripts/rebuild_v003_ac_semantics_summary.m
scripts/vll_to_virtual_phase_v003.m
tests/test_v003_ac_power_truth.m
```

提交：

```text
adabf8c test: audit AC voltage and power semantics
f384050 fix: convert line-line measurements to virtual phase voltages
9a4af5a test: cross-check grid power against physical P/Q measurement
```

结果路径：

```text
results/physical_baseline_v003/manifests/ac_measurement_semantics.json
results/physical_baseline_v003/ac_semantics/ac_semantics_summary.csv
results/physical_baseline_v003/ac_semantics/ac_semantics_summary.json
results/physical_baseline_v003/ac_semantics/ac_semantics_comparison.png
results/physical_baseline_v003/ac_semantics/A0_* through A3_*
```

![A0-A3 AC semantics comparison](../results/physical_baseline_v003/ac_semantics/ac_semantics_comparison.png)

## 8. Phase A Gate

AC 语义 gate：**PASS**。

尚未解决：实际三相电流不均衡、FBSM 总能量持续下降、`2.463 kA @ 2 us` 启动尖峰。上述问题禁止被写成 paper-ready，也不能通过调 MPC 权重绕过。
