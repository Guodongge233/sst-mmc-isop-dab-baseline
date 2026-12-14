# 2.4 MW 数据中心固态变压器预测控制

[English](README.md) · [复现实验](docs/reproduce.md) · [Simulink 模型](models/TFFMMC_fullMMC_ISOPDAB_v003_repaired.slx) · [完整结果](docs/v003_w11_final_results.md)

如果能提前知道数据中心的负载变化，中压母线能稳多少？这个项目用同一台固态变压器的开关模型和同一个控制器做了两次仿真，只切换任务预览开关。

负载分段升至 2.4 MW，再回落到 1.6 MW。开启任务预览后，**20 kV 母线电压峰峰值下降 19.89%，800 V 输出电压峰峰值上升 7.20%**。两组输出在评价时段内均保持在 792–808 V。

![上图为负载变化，下图为中压母线电压相对 20 kV 的偏差。蓝线关闭预览，橙线开启预览。](docs/w11.svg)

## 不安装 MATLAB 也能复核结果

在仓库根目录运行以下命令。脚本只需要 Python 3.8 及以上版本的标准库，从两个工况的 CSV 中读取最大值和最小值，重新计算电压峰峰值与相对变化。

```sh
python scripts/compare_w11.py
```

| 指标 | 关闭预览 R0 | 开启预览 R5 | 相对变化 |
| --- | ---: | ---: | ---: |
| 中压母线电压峰峰值 | 165.725 V | 132.757 V | −19.89% |
| 低压输出电压峰峰值 | 3.304 V | 3.541 V | +7.20% |
| 低压输出电压均方根误差 | 0.47639 V | 0.47020 V | −1.30% |
| 六个桥臂的最大电流绝对值 | 524.89 A | 514.66 A | −1.95% |

电压指标取 0.22–0.90 s，桥臂电流峰值则包含从零时刻开始的启动过程。图中曲线每 500 µs 取一点，精确极值请查[工况指标表](results/repaired_v003/W11_final/W11_physical_metrics.csv)。[完整对照表](results/repaired_v003/W11_final/W11_physical_comparison.csv)还列出了能量漂移、估算损耗等结果。

## 预测信号用在哪里

三相 10 kV 交流电通过含 132 个全桥子模块的模块化多电平换流器（MMC）接入 20 kV 直流母线。24 个双有源桥（DAB）采用输入串联、输出并联结构，为 800 V 负载供电。

[能量管理器](controllers/v003_task_energy_manager_core.m)每 1 ms 评估 81 组候选功率序列，根据未来 24 ms 的负载预测和当前电容电压，规划 MMC 侧的能量储备。[DAB 控制器](controllers/SST_Controller_v003_repaired.m)根据本地测量值调节输出电压，记录到的预测功率输入始终为 0 W。

[两组工况](configs/v003_repaired_cases.m)使用相同的电路、控制器、初始状态与负载曲线，唯一改变的控制量是 `V003_TaskPreviewEnable`。v003 的 W11 开关仿真使用 4 mF 中压母线电容和 1 µs 电气采样周期。[减小电容的对照实验](docs/v003_w10_fair_comparison.md)采用平均模型，仍需单独进行开关仿真和硬件验证。

## 在 MATLAB 中运行

参考环境为 MATLAB R2024b、Simulink、Stateflow 和带有 Specialized Power Systems 的 Simscape Electrical。在仓库根目录运行以下命令即可检查模型、控制逻辑和已保存的结果。

```matlab
setup_baseline_paths;
results = runtests('tests');
assertSuccess(results);
```

[复现指南](docs/reproduce.md)给出了 250 µs 启动示例和两次完整仿真的命令。原始两次完整仿真分别用时约 12.5 和 12.7 小时。仓库提供了[功率和电压波形](results/repaired_v003/W11_final/W11_physical_voltage_power.png)、[能量核算方法](docs/v003_power_energy_ledger.md)和[控制器信号表](docs/v003_repaired_dbg_channels.md)。

欢迎按[贡献指南](CONTRIBUTING.md)提交独立复现结果、新的负载工况或测量脚本改进。项目原创代码、模型及文档采用 [MIT 许可证](LICENSE)，MathWorks 产品和第三方组件沿用各自的许可。
