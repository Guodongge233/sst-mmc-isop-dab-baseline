# v003 独立 ISOP-DAB 验证报告

## 1. 结论

本轮已完成 ISOP-DAB 的完整剥离、420 uF 降容、均衡方法对照和微缩模型验证。

- 24 模块模型只包含 ISOP-DAB、控制器、原负载和测量，不包含 MMC，也不包含专用 4 mF MVdc 电容。
- MMC 输出由受控理想电压源代替；源波形来自原完整模型的物理 MVdc 日志，而不是人工正弦纹波。
- LVdc 侧 C2 为 720 uF/模块与 420 uF/模块的两组均通过 0--0.18 s 开关级任务工况；原边 C1 始终保持 720 uF/模块。
- C2 为 420 uF/模块时，LVdc 为 797.652--802.426 V，远小于允许的 +/-2%，也通过 792--808 V 的严格 +/-1% 门槛。
- 无均衡和简单等功率分配均失稳；传统电压偏差零和均衡和所提能量偏差零和均衡均稳定。
- 在相同中等初始失衡下，所提方法相对传统电压均衡将 Vpri 标准差均值降低 19.81%，最大值降低 37.37%，原始电感电流峰值降低 3.93%。
- 4 模块、400 V/48 V、1 kW 的微缩开关模型通过全部验收门槛。

## 2. 交付文件

| 类型 | 路径 |
|---|---|
| 24 模块独立模型 | `models/ISOP_DAB_24cell_v003_isolated.slx` |
| 独立控制器外壳 | `controllers/ISOP_DAB_Controller_v003_standalone.m` |
| 公平对照 MPC 内核 | `controllers/ISOP_DAB_Controller_v003_comparison.m` |
| 原负载 | 模型内 `CPL_Load_Current_Ref`、`CPL_Load_Current_Source` 及原 RLC 支路 |
| MVdc 纹波参考 | `loads/MVDC_Ripple_Reference_v003.mat` |
| 独立模型构建器 | `scripts/build_v003_isolated_isop_dab_model.m` |
| 独立 case 运行器 | `scripts/run_v003_isolated_dab_case.m` |
| 4 模块微缩模型 | `models/ISOP_DAB_4cell_1kW_v003_micro.slx` |
| 微缩控制器 | `controllers/ISOP_DAB_Controller_v003_micro.m` |
| 微缩负载 | `loads/Actual_Load_Trace_v003_micro.m` |
| 微缩模型构建器 | `scripts/build_v003_micro_dab_model.m` |
| 微缩 case 运行器 | `scripts/run_v003_micro_dab_case.m` |
| 汇总与绘图 | `scripts/build_v003_isolated_dab_report.m` |
| 持久测试 | `tests/test_v003_standalone_dab_validation.m` |

## 3. 独立边界

### 3.1 保留部分

从生产模型 `TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap.slx` 复制了完整的 24 个物理 DAB 模块。每个模块保留：

- 原边串联输入节点；
- 原边 C1，720 uF/模块；
- 双有源全桥及 8 个开关；
- 高频变压器和传输漏感；
- 输出侧 C2；
- 输出并联网络；
- VdcL、IdcL、Vpri、Vdc、Isec、桥电压和直流侧电流测量。

负载部分保留原 CPL 电流源、测量延迟、限幅、原 RLC 小负载和负载电流测量。修正后的信号连接为：

`I_cpl -> CPL_Current_Limit`，`I_damp -> Load_Damping_Filter`，两者相加后经过总电流限幅与单位延迟驱动受控电流源。

### 3.2 删除部分

- MMC 全部删除；
- MMC 控制器全部删除；
- AC 电网全部删除；
- 专用 4 mF MVdc 缓冲电容不存在；
- 没有为稳定结果额外添加储能电容或阻尼电阻。

理想 MVdc 源串联 1 mOhm 仅用于 Specialized Power Systems 数值正则化，其储能为零，不构成母线缓冲。

### 3.3 源纹波

源参考取自：

`results/repaired_v003/E1_no_mvdc_cap_preview_full/E1_no_mvdc_cap_preview_full.mat`

截取原物理 MVdc 的 0.22--0.40 s 稳态窗口并平移首值到 20 kV。独立模型实际源波形为：

- 最小值：19.542 kV；
- 最大值：20.138 kV；
- 峰峰值：595.63 V；
- 微缩模型按标幺缩放为 390.844--402.757 V。

## 4. 控制器

控制器保留周期同步 SPS 相移候选 MPC。每个控制周期只允许保持当前状态，或让一个模块的相移量化等级 +/-1，因此候选数为 `2N+1`。所有对照使用完全相同的：

- LVdc 能量预测代价；
- 候选集合；
- SPS 开关生成与模块交错；
- 相移限幅；
- 原边和副边预测峰值电流约束；
- 功率测量修正；
- 控制周期和开关频率。

没有 PI，也没有任务预测前馈。各方法唯一差异是模块均衡项。

所提方法先定义模块原边电容能量：

`Wj = 0.5*Cpri*Vpri_j^2`

再将 `Kbal*(Wj-mean(W))` 精确投影到：

`sum(Pbal_j)=0, abs(Pbal_j)<=Pbal_limit`

传统对照使用：

`Kbal*Cpri*Vpri_mean*(Vpri_j-Vpri_mean)`

并使用同一个零和限幅投影。该写法使传统方法在当前均值工作点处与能量法具有相同小信号增益，避免故意削弱对照组。

## 5. 公共任务工况

所有 24 模块正式 case 均从连续 `t=0` 运行到 0.18 s，不使用 operating-point resume。每组公平对照从完全相同的电容初态分叉：标称组均为 833.333 V，中等失衡组使用相同的 920 V/829.565 V 初态。

| 时间 | 负载行为 |
|---|---|
| 0--20 ms | CPL 为零，DAB 建立工作点 |
| 20--35 ms | 0 -> 0.3 MW |
| 35--55 ms | 0.3 MW 平台 |
| 55--75 ms | 0.3 -> 2.4 MW |
| 75--105 ms | 2.4 MW 平台 |
| 105--125 ms | 2.4 -> 0.3 MW |
| 125--145 ms | 0.3 MW 平台 |
| 145--160 ms | 0.3 MW -> 0 |
| 160--180 ms | 恢复 |

## 6. LVdc 侧 C2 降容结果

| 指标 | C2=720 uF/模块 | C2=420 uF/模块 |
|---|---:|---:|
| 等效 LVdc 电容 | 17.28 mF | 10.08 mF |
| LVdc mean | 799.957 V | 800.022 V |
| LVdc min/max | 798.164/801.501 V | 797.652/802.426 V |
| LVdc Vpp | 3.337 V | 4.774 V |
| LVdc RMS 误差 | 0.458 V | 0.674 V |
| 满载平均功率 | 2.39912 MW | 2.39907 MW |
| Vpri min/max | 782.679/869.494 V | 746.932/880.657 V |
| Vpri std mean/max | 11.554/20.330 V | 12.698/40.304 V |
| 原始 IdcL 峰值 | 276.826 A | 281.744 A |
| 相移最大值 | 0.37699 rad | 0.37699 rad |
| 相移饱和率 | 0 | 0 |
| 结果 | PASS | PASS |

420 uF 降容使 LVdc Vpp 增加 43.04%，但绝对 Vpp 仍只有 4.774 V，即额定电压的 0.597%。因此该降容在当前任务轨迹、源纹波和控制器下是稳定的。

![Capacitance comparison](../results/isolated_dab_v003/report/fig_capacitance_comparison.png)

## 7. 方法对照

### 7.1 消融

| 方法 | LVdc Vpp | Vpri std mean/max | 原始 IdcL 峰值 | 结果 |
|---|---:|---:|---:|---|
| 无均衡 | 1044.773 V | 862.539/1917.737 V | 6199.476 A | FAIL |
| 等功率 | 1242.030 V | 663.804/1192.628 V | 3006.431 A | FAIL |
| 传统电压偏差零和 | 4.107 V | 14.587/40.149 V | 292.780 A | PASS |
| 所提能量偏差零和 | 4.774 V | 12.698/40.304 V | 281.744 A | PASS |

无均衡与等功率分配不能保证串联输入电容的能量稳定；它们不是可接受的生产控制器，但作为消融说明均衡约束是必要条件。

![Ablation](../results/isolated_dab_v003/report/fig_balance_ablation.png)

### 7.2 公平的传统方法对照

等初态时，所提方法相对传统电压偏差法：

- Vpri std 均值降低 12.95%；
- Vpri std 最大值增加 0.38%，可视为基本持平；
- 原始 IdcL 峰值降低 3.77%；
- LVdc Vpp 增加 16.24%，但仍只有 4.774 V。

![Nominal balance comparison](../results/isolated_dab_v003/report/fig_balance_comparison.png)

为突出能量坐标的作用，另设相同中等初始失衡：模块 1 为 920 V，其余 23 个模块均为 829.565 V，总和仍严格为 20 kV。结果为：

| 指标 | 传统电压偏差 | 所提能量偏差 | 所提方法变化 |
|---|---:|---:|---:|
| Vpri std mean | 15.792 V | 12.663 V | -19.81% |
| Vpri std max | 49.078 V | 30.738 V | -37.37% |
| 预负载 Vpri std IAE | 0.20169 V*s | 0.18510 V*s | -8.23% |
| 原始 IdcL 峰值 | 283.981 A | 272.827 A | -3.93% |
| LVdc Vpp | 4.802 V | 5.415 V | +12.75% |

这说明所提方法的主要优势是串联端口的能量均衡和电流应力，而不是追求更小的 LVdc 开关纹波。两种稳定方法的 LVdc 均保持在 792--808 V 内。

![Moderate imbalance](../results/isolated_dab_v003/report/fig_moderate_imbalance.png)

## 8. 微缩模型

微缩模型保持拓扑、控制器结构、开关频率和主要标幺储能/传输关系：

| 参数 | 微缩值 |
|---|---:|
| 模块数 | 4 |
| 总输入/每模块输入 | 400 V/100 V |
| 输出 | 48 V |
| 总功率/每模块功率 | 1 kW/250 W |
| 开关频率 | 20 kHz |
| 变比 `Np/Ns` | 2.08333 |
| Cpri | 125 uF/模块 |
| Clv | 500 uF/模块，共 2 mF |
| 外部传输电感 | 14.4 uH |
| 原边漏感 | 30.528 uH |
| 副边漏感 | 7.2 uH |
| 原边折算总漏感 | 76.178 uH |
| 原边/副边绕组电阻 | 28.8/6.912 mOhm |

缩放依据：

- `0.5*Cpri*Vpri^2/Pmodule = 2.5 ms`，与满尺寸一致；
- `0.5*Clv_eq*Vlv^2/Ptotal = 2.304 ms`，与 720 uF 满尺寸基线一致；
- `Lmicro/Lfull = (100/833.333)^2/(250/100000) = 5.76`，保持 SPS 标幺功率-相移关系。

最终开关级结果：

| 指标 | 结果 |
|---|---:|
| LVdc min/max | 47.319/48.666 V |
| LVdc Vpp | 1.347 V |
| 满载平均功率 | 999.592 W |
| Vpri min/max | 97.030/101.271 V |
| Vpri std mean/max | 0.396/0.909 V |
| 原始 IdcL 峰值 | 5.529 A @ 78.112 ms |
| 相移最大值 | 0.37699 rad |
| 相移饱和率 | 0 |
| 功率命令饱和率 | 1.185% |
| 结果 | PASS |

![Micro model](../results/isolated_dab_v003/report/fig_micro_validation.png)

## 9. 数值审计和限制

1. Specialized Power Systems 在初始化时报告接近奇异矩阵，RCOND 约为 `4e-17`。这是理想源、浮置隔离网络和跨多个数量级阻抗共同造成的初始化条件数警告。
2. 所有正式 case 均为有限值；24 模块任务期 `sum(Vpri)-Vsource` RMS 误差约 0.074 V，仅为 20 kV 的 3.7 ppm。
3. SPS 初始化的第一个 Vpri 日志样本不是物理状态：满尺寸约 1619 V，微缩约 194 V；100 us 时分别恢复到 833.33 V 和 100.00 V。Vpri 正常指标从 2 ms 后统计。
4. 原始 IdcL 峰值没有删去任何启动样本，统计窗口包括 t=0；正式峰值均发生在负载上升阶段，而非被忽略的启动区间。
5. 微缩模型仍使用理想门极、简化 IGBT/二极管、无死区、无变压器饱和、无绕组寄生电容和无传感/计算延迟，因此是实物前的开关级基线，不是可直接投产的硬件数字孪生。

## 10. 复现命令

```matlab
cd('C:\Users\Curx\Documents\DataCenter SST\sst-v003');
addpath(genpath(pwd));

build_v003_isolated_isop_dab_model();
run_v003_isolated_dab_case('I0_720uF_proposed',720e-6,3);
run_v003_isolated_dab_case('I1_420uF_proposed',420e-6,3);
run_v003_isolated_dab_case('C2_420uF_voltage_zero_sum',420e-6,2);

build_v003_micro_dab_model();
run_v003_micro_dab_case('M0_4cell_1kW_proposed',3);
build_v003_isolated_dab_report();

result = run(testsuite('tests/test_v003_standalone_dab_validation.m'));
assertSuccess(result);
```

正式数据表位于：

- `results/isolated_dab_v003/report/isolated_dab_case_summary.csv`
- `results/isolated_dab_v003/report/energy_vs_voltage_balance.csv`
- `results/isolated_dab_v003/report/micro_dab_case_summary.csv`
