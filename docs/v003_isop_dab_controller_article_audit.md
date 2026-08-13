# v003 ISOP-DAB 隔离级控制器与文章可行性审计

## 1. 结论先行

当前隔离级控制器可以形成一篇论文的技术基础，但不能把“使用 MPC 同时调节 ISOP-DAB 输出电压和输入电压均衡”本身声明为创新。该宽泛思路至少在 2020、2022 和 2024 年已有直接先例。

当前实现尚未发现逐项完全相同的公开方案。文章的**主要创新点**应收敛为：

> **将 C1/Vpri 能量偏差转换为总和严格为零的模块功率重分配参考，并把该参考作为量化相移 FCS-MPC 中的功率平衡软约束。**

它不是通常意义上的“所有模块功率相等”。当某模块 `Vpri_j` 或 C1 能量偏高时，控制器有意要求该模块输出功率高于串联侧输入功率，使其放能；低能量模块则少取功率。零和投影保证这种模块间重分配不改变隔离级总功率目标，因而不直接扰动公共 LVdc 稳压任务。

支撑该主要创新的实现贡献是：

1. 面向 24 模块的 `2N+1=49` 个坐标式有限候选动作，将联合相移搜索复杂度保持为 `O(N)`；
2. 24 模块载波交错、模块周期边界锁存和固定开关频率共同实现的周期同步 FCS-MPC；
3. 在一个代价函数中联合预测公共 LVdc 电容能量和各模块 C1 能量；
4. 使用实测原边/副边周期平均功率修正 SPS 模型偏差，并显式惩罚原、副边峰值电流；
5. 在完整三相 MMC + 24 模块 ISOP-DAB、2.4 MW 量级全开关模型上验证上述方法。

这组创新目前属于“有文章方向”，还不是“已证明原创”或“可直接投稿”。缺少公平基线、参数失配与时延鲁棒性、实时计算复杂度、双向运行以及硬件或 HIL 证据。

## 2. 审计对象与隔离结果

生产路径保持不变：

| 项目 | 路径 |
|---|---|
| 生产模型 | `models/TFFMMC_fullMMC_ISOPDAB_v003_repaired_no_mvdc_cap.slx` |
| 生产控制器源文件 | `controllers/SST_Controller_v003_repaired.m` |
| 初始化 | `init/init_v003_repaired_defaults.m` |
| 物理参数 | `configs/v003_repaired_plant.m` |

新增的隔离级审计镜像：

| 项目 | 路径/结果 |
|---|---|
| 独立 DAB 控制器 | `controllers/ISOP_DAB_Controller_v003_isolated.m` |
| 可重复抽取脚本 | `scripts/extract_v003_isop_dab_controller.m` |
| 抽取清单 | `controllers/ISOP_DAB_Controller_v003_isolated_manifest.json` |
| 单元测试 | `tests/test_v003_isop_dab_isolation.m` |
| 测试结果 | 6 passed, 0 failed, 0 incomplete |

独立文件由生产控制器按 MATLAB 函数边界自动抽取，未手工改写控制律，也未接回生产 Stateflow。清单明确记录 `production_wiring_changed=false`。生产控制器正文和模型内 Stateflow Chart 正文哈希均为：

```text
ae64357bf975bda2638268e932409fa73a76fdd6bc1c33629b4fdbcca0a0c22d
```

因此，独立文件用于审计、单元测试和后续文章算法表达，不会悄然改变现有全模型结果。

## 3. 端口与物理语义

### 3.1 输入

| 输入 | 维度 | 单位 | 当前用途 |
|---|---:|---:|---|
| `t` | 标量 | s | 启动、控制周期和载波周期同步 |
| `Vpri` | `1x24` | V | 每模块原边 C1 电压；构造 SPS 功率、C1 能量和输入串联均衡 |
| `Vdc`/`vlv` | `1x24` | V | 24 个并联输出端的公共 LVdc；控制器取绝对值平均 |
| `IdcL`/`iL` | `1x24` | A | 原边漏感电流；目前仅完成定长向量化，未进入候选代价 |
| `IdcSec`/`iSec` | `1x24` | A | 副边漏感电流；目前仅完成定长向量化，未进入候选代价 |
| `IpriDcDab` | `1x24` | A | 原边 DC 端口电流；用于实测原边功率 |
| `IsecDcDab` | `1x24` | A | 副边 DC 端口电流；用于实测副边功率 |
| `ILoad` | 标量 | A | 正方向为 LVdc 向负载供电；负值被钳位为 0 |

实时负载功率使用：

```text
Pload = max(ILoad,0) * Vlv_filtered
```

控制器不使用任务预测、未来负载轨迹或 DAB 前馈。生产控制器中的 `pDabShortPreview` 固定为 0。

### 3.2 输出与开关映射

| 输出 | 维度 | 连接 |
|---|---:|---|
| `DABPWM1`/`g1` | `1x24` | 每模块原边全桥第一组对角开关 |
| `DABPWM2`/`g2` | `1x24` | 每模块原边全桥互补对角开关 |
| `DABPWM3`/`g3` | `1x24` | 每模块副边全桥第一组对角开关 |
| `DABPWM4`/`g4` | `1x24` | 每模块副边全桥互补对角开关 |

代码保证 `g1+g2=1`、`g3+g4=1`，启动禁止期间四组门极均为 0。控制器本身没有实现死区；硬件化时必须由驱动层或调制层提供死区和互锁。

## 4. 标称参数与能量尺度

| 参数 | 当前值 |
|---|---:|
| 模块数 `N` | 24 |
| DAB 开关频率 `fs` | 20 kHz |
| 控制周期 `Ts` | 50 us |
| 功率电路仿真步长 | 1 us |
| 漏感 `Lsigma` | 13.225347 uH |
| 变比 `nps` | 25/24 |
| 每模块原边 C1 | 720 uF |
| 每模块输出 C2 | 720 uF |
| 并联输出等效 `Clv` | 17.28 mF |
| LVdc 参考 | 800 V |
| 总功率上限 | 2.8 MW |
| C1 均衡增益 `Kbal` | 50 W/J |
| 单模块均衡功率限幅 | 45 kW |
| 名义相移限幅 | `0.30*pi = 0.94248 rad` |
| 电压/功率/动作权重 | `1 / 2 / 0.002` |
| 载波启动 | 0.0800 s |
| 功率启动 | 0.0802 s |
| 相移斜坡 | 5 ms |

在 `Vpri=20000/24=833.333 V`、`Vlv=800 V` 时：

```text
每模块 C1 能量      = 0.5*C1*Vpri^2 = 250 J
24 模块 C1 总能量   = 6000 J
LVdc C2 总能量      = 0.5*Clv*Vlv^2 = 5529.6 J
```

两侧电容的标称能量处于同一数量级，C1 不能被当作纯测量节点或从能量协调中删除。

## 5. 控制器结构

```mermaid
flowchart LR
    A[Vpri 1x24] --> E1[C1 energy prediction]
    B[Vlv common] --> F[1 ms measurement filter]
    C[ILoad] --> P[Pload real-time]
    D[IpriDc / IsecDc] --> O[cycle-average power observer]
    F --> E2[LVdc energy prediction]
    O --> M[SPS model-bias correction]
    P --> E2
    M --> K[49 candidate costs]
    E1 --> K
    E2 --> K
    K --> Q[quantized phiNext 1x24]
    Q --> L[module-cycle boundary latch]
    L --> G[24-way interleaved SPS gates]
```

### 5.1 固定频率 SPS 功率模型

每模块使用：

```text
A_j = |Vpri_j|*|nps*Vlv|/(2*fs*Lsigma)
d_j = min(|phi_j|/pi,0.499)
P_j = sign(phi_j)*A_j*d_j*(1-d_j)
```

相移量化步长由功率电路步长决定：

```text
Delta_phi = 2*pi*fs*1us = 0.125663706 rad = 7.2 deg
```

名义 `0.30*pi` 限幅经过量化后，实际最大相移为 7 档：

```text
phi_max,implemented = 0.879645943 rad = 50.4 deg
```

标称电压下，一档和两档的单模块 SPS 功率约为 50.41 kW 和 96.62 kW。24 模块的不同档位组合提供总功率细分，不要求所有模块同时取相同档位。

### 5.2 49 个坐标式候选动作

每个 50 us 控制时刻只允许以下动作：

```text
保持全部相移；或
任一模块相移档位 +1；或
任一模块相移档位 -1。
```

对于 `N=24`，每次共评估 `1+2N=49` 个候选。它不是 24 维相移的全组合穷举，而是一次只移动一个模块的坐标式有限控制集。优点是计算量随模块数线性增长；代价是大功率跃变至少需要多个控制步才能完成多模块档位迁移。

当前候选要求档位不小于 0，因此实现是单向正功率控制。DAB 物理上可双向，但当前控制器不能据此宣称已验证双向运行。

### 5.3 公共 LVdc 能量预测

控制器先将 LVdc 通过 1 ms 一阶低通，然后预测：

```text
E_lv(k) = 0.5*Clv*Vlv(k)^2
E_lv,pred = E_lv(k)
          + Ts*(Pdelayed-Pload)
          + 3*Ts*(Psecondary,cand-Pload)
Vlv,pred = sqrt(2*E_lv,pred/Clv)
```

该式包含一个已测延迟功率步和三个候选功率步，对应 200 us 能量窗口。它属于隔离级快速电压预测，不是 50--500 ms 的任务级负载预测。

基础代价为：

```text
Jbase = wV*((Vlv,pred-800)/4)^2
      + 0.5*wP*((Psec-Pload)/2.8MW)^2
      + 0.5*wP*((Ppri-Pload-Ploss)/2.8MW)^2
      + wPhi*Delta_level_L1^2
      + 100*Pover_pu^2
```

这里没有 PI、积分器或预测前馈与电压环相加的问题。`lvdc_control_voltage` 只是测量滤波器，不是电压 PI。

### 5.4 C1 能量均衡

每模块原边电容能量为：

```text
W_j = 0.5*C1*Vpri_j^2
Pbal_j = sat(Kbal*(W_j-Wavg), +/-45kW)
Pbal_j <- Pbal_j - mean(Pbal)
```

最后一步保证 `sum(Pbal_j)=0`，因此均衡项只在模块间重分配功率，不改变总功率指令。

输入串联侧预测使用公共串联电流：

```text
Iseries,pred = sum(Pout,j)/sum(Vpri,j)
Pin,j = Vpri,j*Iseries,pred
W_j,pred = W_j + Ts*(Pin,j-Pout,j)
```

高于平均能量的模块得到正 `Pbal_j`，代价函数倾向于满足：

```text
Pout,j = Pin,j + Pbal,j
```

因此其 C1 能量变化率为：

```text
dW_j/dt = Pin,j-Pout,j = -Pbal,j
```

在未饱和、候选相移足以实现参考且平均能量变化可分离的理想条件下：

```text
deltaW_j = W_j-Wavg
Pbal,j = Kbal*deltaW_j
d(deltaW_j)/dt ~= -Kbal*deltaW_j
```

取能量离散度函数 `Ve=0.5*sum(deltaW_j^2)`，可得：

```text
dVe/dt ~= -Kbal*sum(deltaW_j^2) <= 0
```

这给出了 Vpri/C1 能量离散度收敛的理论主线。实际实现中的相移量化、一次只移动一个模块、功率限幅和 SPS 模型误差形成有界残差，应在文章中进一步推导最终有界性，而不能直接宣称严格渐近收敛。

同时，`sum(Pbal_j)=0` 与输入串联、输出并联的瞬时总功率守恒相容：它只改变模块间功率份额，不向 LVdc 总功率命令额外注入能量。单元测试已验证均衡方向和零和性质。

附加代价为：

```text
Jenergy = 0.10*(std(Wpred)/(0.02*Wavg))^2
        + 0.50*mean(((Pout,j-Pin,j-Pbal,j)/Pquantum)^2)
```

### 5.5 实测功率修正与电流约束

控制器对 24 模块的原边和副边 DC 端口功率分别按开关周期积分：

```text
Ppri,meas = sum(Vpri_j*IpriDc_j)
Psec,meas = sum(Vlv*IsecDc_j)
```

实测周期平均功率与当前 SPS 模型功率的差被作为聚合模型偏差，限幅为 `+/-0.25*Pmax`。实测损耗 `Ppri-Psec` 被限于 `0--0.10*Pmax`。这能补偿共同的模型偏差，但不是逐模块参数辨识。

每个候选还计算 SPS 稳态漏感电流峰值，并考虑 1 us 开关边沿电流增量。原边 285 A、副边 297 A 是当前硬编码中心/上限尺度：

```text
Jcurrent = 0.02*normalized_current_center_cost
         + 80*primary_overlimit^2
         + 80*secondary_overlimit^2
```

## 6. 周期同步与 24 模块交错

20 kHz 周期在 1 us 步长下为 50 个样本。模块 `j` 的载波偏移为：

```text
offset_j = round((j-1)*50/24)
```

`phiNext` 每 50 us 由 MPC 更新，而 `phiActive` 只在对应模块自己的载波周期边界锁存。该机制避免控制器在半周期内直接改变相移。现有指标也单独统计 `phi_midcycle_update_count`、锁存事件、交错状态数和零功率同步错误。

## 7. 已有全开关证据

### 7.1 E1：0.9 s 完整任务轨迹

结果：`results/repaired_v003/E1_no_mvdc_cap_preview_full/`

| 指标 | 结果 |
|---|---:|
| 正常段 LVdc mean/min/max | 800.086 / 798.707 / 801.289 V |
| 正常段 LVdc Vpp | 2.582 V |
| 任务段 LVdc min/max/Vpp | 797.917 / 802.124 / 4.207 V |
| 任务段 LVdc RMS 误差 | 0.479 V |
| 正常段 Vpri min/max | 788.363 / 865.724 V |
| 正常段 Vpri 时间平均标准差 | 15.288 V |
| 任务段 Vpri min/max | 768.371 / 886.891 V |
| 任务段 Vpri 标准差 mean/max | 11.178 / 28.161 V |
| 原边/副边漏感电流 raw peak | 279.359 / 285.775 A |
| 相移 min/max | 0.125664 / 0.251327 rad |
| 相移/功率指令饱和比 | 0 / 0 |
| 原边模型观测 NRMSE | 0.006756 |
| 原副边修正功率残差比 | 0.005042 |
| 模块模型功率标准差均值 | 743.15 W |
| DAB 预览功率绝对最大值 | 0 W |
| DAB 控制 gate | PASS |

该 case 可以证明：在 DAB 不接收任务预测的前提下，隔离级快速 MPC 能把 LVdc 和 C1 模块离散度维持在较小范围。它不能单独证明完整 SST 的论文创新，因为全系统中的 MMC 仍参与能量供给，且该 case 的 raw 桥臂电流峰值为 1222.86 A。

### 7.2 E4：0.52 s、接近满功率的隔离级证据

结果：`results/repaired_v003/E4_current_guard_original_energy_bw_0p52s/`

| 指标 | 结果 |
|---|---:|
| 正常段 LVdc mean/min/max/Vpp | 799.729 / 798.672 / 800.791 / 2.119 V |
| 正常段 Vpri min/max/标准差 | 804.504 / 855.054 / 9.018 V |
| 原边/副边漏感电流 raw peak | 282.129 / 289.575 A |
| 相移 min/max | 0.251327 / 0.376991 rad |
| 相移/功率指令饱和比 | 0 / 0 |
| 原边模型观测 NRMSE | 0.005407 |
| 原副边修正功率残差比 | 0.004891 |
| 模块模型功率标准差均值 | 519.69 W |
| DAB 控制 gate | PASS |

E4 的完整 case 因最后 100 ms MMC/FBSM 能量漂移而 FAIL。因此这里只能引用它作为隔离级局部证据，不能把它写成完整 SST 稳态通过。

## 8. 文献检索与重复性判断

### 8.1 自动化检索执行记录

按既有文献自动化流程仅执行一次：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\run_daily_sst_literature.ps1
```

报告输出到：

```text
D:\Document\Daily\Daily\SST\2026-08-13.md
```

本次 Semantic Scholar 批量请求因 `ConnectionResetError 10054` 失败，依照“失败不重试”的规则没有再次发起付费调用。Crossref、OpenAlex、本地论文库和一次补充的官方/出版社页面检索仍返回了强相关先例。由于 Semantic Scholar 本次失败，以下结论必须表述为“在已检索集合中未发现完全相同实现”，不能表述为穷尽性的新颖性证明。

### 8.2 最接近的公开工作

| 文献 | 已有内容 | 与当前实现的关键差异 |
|---|---|---|
| Zhang et al., IET Power Electronics, 2020, [DOI 10.1049/iet-pel.2019.1061](https://doi.org/10.1049/iet-pel.2019.1061) | ISOP-DAB DC transformer、SPS-MPC、双向功率和模块功率分配 | 不是当前 24 模块周期同步坐标候选、C1/LV 能量联合代价与实测双端功率修正组合 |
| Li et al., IECON 2022, [DOI 10.1109/IECON49645.2022.9968713](https://doi.org/10.1109/IECON49645.2022.9968713) | 可覆盖 ISOP 的 FCS-MPC；代价包含输入电压均衡和输出电压；带参数估计 | 主要为小规模结构和仿真；未给出当前 24 模块交错锁存及 49 动作实现 |
| Zhang et al., Electric Power Construction, 2024, [DOI 10.12204/j.issn.1000-7229.2024.03.008](https://doi.org/10.12204/j.issn.1000-7229.2024.03.008) | ISOP 双有源全桥、输入电压均衡预测修正、输出电压预测控制、RTDS 半实物验证 | 直接否定宽泛的“ISOP-DAB MPC 稳压并均压”原创主张；具体候选集和能量坐标不同 |
| An et al., IEEE JESTPE, 2018, [DOI 10.1109/JESTPE.2018.2823364](https://doi.org/10.1109/JESTPE.2018.2823364) | 输出并联 DAB 的预测电压控制和功率自均衡；三模块实验 | 输入侧不是当前 ISOP 串联结构，并含 PI 补偿和 DPS/电流应力优化 |
| Cao et al., IEEE TIE, 2022, [DOI 10.1109/TIE.2021.3127038](https://doi.org/10.1109/TIE.2021.3127038) | ISOP-DAB 输入电容功率路由和寿命约束 | 侧重寿命尺度的功率路由，内层仍是常规电压环，不是当前联合 FCS-MPC |
| Luo and Huang, IEEE Access, 2020, [DOI 10.1109/ACCESS.2020.2999034](https://doi.org/10.1109/ACCESS.2020.2999034) | ISOP 模块输入电压均衡与输出电压调节解耦 | 采用解耦 PI 控制，不是无 PI 的量化候选 MPC |

### 8.3 判断

**已经存在高度相似的研究方向。** 所以文章不能声称首次把 MPC 用于 ISOP-DAB、首次同时控制 LVdc 与输入串联电容均衡，或首次使用 SPS-MPC。

**在当前已检索集合中，没有发现与本实现全部特征相同的文献。** 这是一项基于检索结果的判断，不是绝对不存在的证明。真正可辩护的创新必须落在“大规模 24 模块可扩展候选集 + 周期同步交错 + 双能量预测 + 实测功率偏差修正 + 电流约束”的组合上，并用消融和对照证明每一项的贡献。

## 9. 当前缺口与投稿门槛

### 9.1 算法缺口

1. `IdcL` 和 `IdcSec` 已接入端口但未进入候选代价，文章必须说明它们只是诊断量，或正式构造电流状态观测器；
2. `285/297 A`、三个能量/均衡附加权重和 1 ms 滤波常数为硬编码值，尚无系统设计依据或灵敏度分析；
3. 候选相移只允许非负，尚未验证双向功率；
4. 模型偏差为总功率聚合修正，没有逐模块 `Lsigma`、变比或损耗估计；
5. 没有 ZVS 区域、回流功率、RMS 电流或效率优化项；
6. `Pcmd_saturation_ratio` 当前是二值标记，不是真正的时间占比；
7. 控制器没有死区和硬件互锁实现证据。

### 9.2 必需对照

至少需要在同一初态、同一负载轨迹和同一电容下比较：

| 基线 | 目的 |
|---|---|
| PI + SPS + 独立均压环 | 证明 MPC 相对常规控制的动态收益 |
| 已发表的 ISOP-DAB MPC 复现 | 证明 49 候选/周期锁存不是只换名称 |
| 当前方法去掉 C1 能量项 | 量化 C1 均衡项的贡献 |
| 当前方法去掉实测功率修正 | 量化模型偏差修正的贡献 |
| 同步载波与 24 路交错载波 | 量化交错对 LVdc 纹波和电流纹波的贡献 |
| 不同候选规模/采样时间 | 给出计算量、动态和稳态的权衡 |

### 9.3 必需鲁棒性和实验

1. `Lsigma`、C1、C2、变比和器件压降的模块间失配；
2. 采样噪声、一个控制周期时延、功率观测偏差和通信不同步；
3. 负载上升、下降、满载保持、模块参数异常和一个模块退出；
4. 最坏执行时间、存储量和目标控制器硬件；
5. 至少 RTDS/HIL；期刊稿最好有 3--4 模块缩比硬件；
6. 若主张双向 SST，必须补反向功率与相移符号验证。

## 10. 建议的文章边界

可用工作题目：

> **Cycle-Synchronous Energy-Constrained Finite-Control-Set MPC for a 24-Cell ISOP-DAB Solid-State Transformer**

中文可写为：

> **面向 24 模块 ISOP-DAB 固态变压器的周期同步能量约束有限控制集模型预测控制**

文章应把 MMC 任务预测作为系统级应用背景或外层能量协调，而把本文核心限定为隔离级执行器。当前 DAB 控制器没有任务预测输入，因此可以独立评价其 LVdc 动态、C1 能量均衡、模块功率分配、相移动作和电流约束；不要把 MMC 前馈带来的收益归到 DAB 算法。

## 11. 下一决策所需信息

在开始完整论文和新增仿真前，需要确定：

1. 目标是会议、中文核心、SCI 期刊还是 IEEE Transactions；
2. 是否能提供 RTDS/HIL 或缩比硬件，以及可实现的模块数；
3. 文章是否允许限定为单向 2.4 MW 整流供电，还是必须补双向功率。

在这三项明确之前，继续写成“投稿完成稿”会把尚未验证的内容提前写成结论。
