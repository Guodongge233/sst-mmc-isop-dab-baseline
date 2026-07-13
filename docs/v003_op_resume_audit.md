# v003 Operating-Point 恢复真值审计

## 1. 范围与结论

本报告仅覆盖任务书 Phase B 诊断。case 固定为 A2 AC 线电压重构、preview off、DAB off、load off；未调权重、未改电容、未开发 R5，也未删除任何尖峰。

正式对照结果：`0->0.20 s` 连续运行与 `0->0.12 s + OP resume->0.20 s` **不等价**。`0.120002 s` 的大电流是 OP 恢复伪影，而不是连续物理轨迹中的正常尖峰。

## 2. 公平性与不可变证据

正式 runner 在所有仿真开始前只执行一次 hash-gated controller sync；捕获 OP 后不再调用 sync，也不改 Chart、模型或参数。

```text
model SHA256      cec9b2982cc516da26e792333b3b644baacdfbe883016d0010be35ba8c71d253
controller SHA256 5899cf4881d77c0ee067a284781d676c8bfa21739897872316620087bb50b02b
chart text SHA256 34f90d74dc74946e890e8f0937589f24f3edfcaeac1cf7efbc0d94fbc5e14258
model checksum    8ab4757687ac8e418397d66f15f1fc9f
post-OP resync    false
```

sync 脚本同时修复了一个诊断污染源：MATLAB 保存 Chart 后会规范化换行符，旧文本 hash 会把 CRLF/LF 差异误判为代码变化；现在先规范化换行，并且只有 Scope/size/type 真正变化时才写 Stateflow 数据属性。

## 3. 执行命令与运行时间

正式命令：

```powershell
matlab -batch "addpath(genpath(pwd)); run_v003_op_resume_audit(true)"
```

| Stage | 仿真范围 | 运行时间 |
|---|---|---:|
| C0 continuous | `0 -> 0.20 s` | `3855.939 s` |
| S0 pre-branch | `0 -> 0.12 s` | `2268.830 s` |
| S0 resume | `0.12 -> 0.20 s` | `1497.529 s` |

正式仿真前另运行 `20 us` smoke case，验证 OP 保存/加载、183 通道 DBG、PWM 解码和所有 CSV 生成；smoke 数据未作为正式指标，也未提交。

结果回归命令：

```powershell
matlab -batch "results=runtests({'tests/test_v003_ac_power_truth.m','tests/test_v003_op_resume_audit.m'}); assertSuccess(results)"
```

Phase B 诊断回归 `4/4 PASS`，与 Phase A 合计 `11/11 PASS`。这些测试确认证据文件完整且诊断结论可复现，并不把 `op_resume_equivalence_pass=false` 改写成控制验收通过。

## 4. 分叉边界电流

分叉前，continuous 与 segmented 的六桥臂电流逐项完全一致。恢复后结果如下：

| 位置 | 时间 | 六臂 envelope |
|---|---:|---:|
| continuous startup raw peak | `0.000002 s` | `2462.955 A` |
| continuous branch window peak | `0.120000-0.122000 s` | `545.011 A` |
| OP resume initial sample | `0.120000 s` | `2556.801 A` |
| OP resume first post sample | `0.120001 s` | `291.077 A` |
| OP resume exact `+2 us` | `0.120002 s` | `2337.480 A` |
| continuous exact `+2 us` | `0.120002 s` | `341.266 A` |

在 `0.120002 s`，恢复轨迹比连续轨迹 envelope 高 `584.943%`，六臂逐项为：

| Case | iAP | iAL | iBP | iBL | iCP | iCL | 单位 |
|---|---:|---:|---:|---:|---:|---:|---|
| continuous | `-341.266` | `-341.014` | `46.739` | `35.489` | `83.023` | `94.021` | A |
| OP resume | `1923.418` | `1923.670` | `2336.917` | `2325.479` | `2326.294` | `2337.480` | A |

因此不能把 `0.120002 s` 峰值并入正常 arm-current 指标，也不能用它调 MPC 权重；它属于 OP 恢复路径缺陷。另一方面，连续运行自身仍有 `2462.955 A @ 2 us`，这是独立的真实启动问题。

## 5. PWM、插入数和参考电压

28 个 packed PWM vectors 包含 24 组 MMC FBSM gate vectors 和 4 组 DAB vectors。DAB 全关，Hamming 均为零；变化全部来自 MMC。

| 对比 | 总 Hamming distance | 单矢量最大值 |
|---|---:|---:|
| continuous `0.120000 -> 0.120001 s` | `0` | `0` |
| segmented-before -> resume initial | `144` | `17` |
| segmented-before -> resume `0.120001 s` | `144` | `17` |
| resume vs continuous at `0.120002 s` | `116` | `21` |

恢复初值相对分叉前：

```text
maximum arm insertion-count jump = 4 modules
maximum six-arm voltage-reference jump = 4397.295 V
```

恢复后第一拍相对连续轨迹的六臂参考电压最大差为 `4413.289 V`。MMC 使用 NLM，不存在可单独恢复的载波相位；因此 carrier phase 标为 N/A，并以完整 packed gate vector 做严格等价检验。

## 6. 控制器状态边界

以下状态连续：

```text
pHold delta = 0 W
mmcControlTime delta = 0
all 24 phiHold delta = 0 rad
```

以下状态不连续：

| 状态 | segmented before | resume initial | resume-continuous at first post sample |
|---|---:|---:|---:|
| `pGridFilt` | `154413.176 W` | `153576.144 W` | `-1682.346 W` |
| `lvFilterState` | `797.337729 V` | `798.668837 V` | `+1.331108 V` |
| `circState_01` | `0.463647` | `0.331052` | `-0.267842` |
| `circState_03` | `0.177957` | `0.047289` | `-0.263949` |
| `circState_05` | `-0.039089` | `-0.162297` | `-0.248879` |
| AC filter P state | `149952.317` | `149741.494` | `-425.327` |

滤波器时间戳在恢复后能继续到 `0.120001/0.120002 s`，但状态值不等价。这说明当前 OP workflow 恢复了部分控制器状态，却没有保持 controller filter/PR state、arm references、NLM insertion 和电气网络之间的一致边界。该结论比笼统说“OP 没恢复”更精确：`pHold/phiHold` 不是问题，失配集中在滤波/PR 与随之变化的 arm command/gate path。

## 7. 轨迹等价性 Gate

在 `0.120001-0.125 s` 对齐采样后，相对连续轨迹正常 ripple：

| 信号 | 最大绝对差 | continuous ripple | 差/ripple | `<1%` |
|---|---:|---:|---:|---|
| six arm current | `2290.177 A` | `1015.736 A` | `2.25470` | FAIL |
| Iabc | `1964.745 A` | `16.782 A` | `117.07356` | FAIL |
| all 132 FBSM voltages | `22.956 V` | `29.777 V` | `0.77093` | FAIL |
| all 24 Vpri voltages | `0.263 V` | `0.476 V` | `0.55271` | FAIL |
| LVdc | `0.666 V` | `0.111 V` | `6.01148` | FAIL |
| `sum(Vpri)` diagnostic | `11.926 V` | `11.430 V` | `1.04341` | FAIL |
| FBSM energy | `2716.701 J` | `895.634 J` | `3.03327` | FAIL |

`op_resume_equivalence_pass = false`。论文主对比在修复 OP 前必须使用完整 `t=0` 连续运行；当前 common OP 不能作为公平分叉依据。

## 8. FBSM 1219 V 与后续 Gate

本 Phase B case 关闭 DAB 和负载，连续运行的 FBSM 范围为 `1023.269-1129.304 V`。先前 full-load preview case 的 `1218.834 V` 越限没有在本轮被“解决”；它只是没有被此 DAB-off/load-off 诊断激发，且本轮没有实施任何总能量控制修复。

进入 MMC 总能量控制修复的总 gate：**FAIL**。原因：

1. OP resume 电气连续性失败；
2. 连续启动仍有 `2.463 kA @ 2 us`；
3. FBSM 能量漂移仍为 `-8.214%`；
4. 实际三相电流仍不均衡；
5. 先前 `1218.834 V` full-load FBSM 越限仍未修复。

本轮没有提交 `fix: make operating-point resume electrically continuous`，因为只完成了诊断，问题尚未修复。不得声称 Phase B 通过或 paper-ready。

## 9. 文件、结果与提交

主要修改文件：

```text
controllers/MPC_PR_DAB_Controller_v003_acdiag_v001.m
models/TFFMMC_fullMMC_ISOPDAB_v003_acdiag_v001.slx
scripts/sync_v003_acdiag_v001.m
scripts/run_v003_op_resume_audit.m
tests/test_v003_op_resume_audit.m
```

提交：

```text
2339ff7 test: instrument operating-point resume boundary
1960bd5 test: compare continuous and operating-point resume trajectories
```

结果路径：

```text
results/physical_baseline_v003/op_resume/op_resume_summary.csv
results/physical_baseline_v003/op_resume/op_resume_manifest.json
results/physical_baseline_v003/op_resume/pwm_hamming_v001.csv
results/physical_baseline_v003/op_resume/state_boundary_v001.csv
results/physical_baseline_v003/op_resume/six_arm_boundary_v001.csv
results/physical_baseline_v003/op_resume/trajectory_equivalence_v001.csv
results/physical_baseline_v003/op_resume/continuous_branch_window.csv
results/physical_baseline_v003/op_resume/segmented_pre_branch_window.csv
results/physical_baseline_v003/op_resume/resume_branch_window.csv
results/physical_baseline_v003/op_resume/op_resume_comparison.png
```

![Continuous versus OP resume](../results/physical_baseline_v003/op_resume/op_resume_comparison.png)
