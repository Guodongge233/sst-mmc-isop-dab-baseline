# V003 Repaired Controller DBG Channels

The production controller emits a fixed `256x1` diagnostic vector. Channels
not yet assigned are reserved and remain zero so later workstreams do not
change the controller interface.

| Channel | Signal | Unit / definition |
| ---: | --- | --- |
| 1 | `VdcEst` | V, sum of measured `Vpri` |
| 2 | `VcapAvg` | V, all 132 FBSM capacitors |
| 3 | `PgridCommand` | W |
| 4:6 | `iRefABC` | A |
| 7:9 | `iABCController` | A |
| 10:12 | `VcapMax/Min/Std` | V |
| 13 | `VpriMean` | V |
| 14 | `VlvMean` | V |
| 18:19 | `iCircPeak/iCircRefPeak` | A |
| 21:23 | root `Iabc` | A |
| 24:26 | `vCmdABC` | V |
| 27:29 | reconstructed `Va/Vb/Vc` | V |
| 31:40 | DAB references, limits, status and model power | mixed; see controller source |
| 51 | `V003_TaskPreviewEnable` | boolean numeric |
| 53:76 | task/MMC supervisory diagnostics | W, J, V or status |
| 73:75 | measured circulating currents | A |
| 77:79 | circulating voltage commands | V |
| 81:83 | raw `Vab/Vbc/Vca` | V |
| 84:86 | reconstructed `Va/Vb/Vc` | V |
| 87 | retired legacy pseudo-power | fixed zero |
| 88 | `PgridTrue` | W, `Va*iA+Vb*iB+Vc*iC` |
| 89 | `QgridTrue` | var, instantaneous alpha-beta definition |
| 90 | `PgridClarke` | W, independent Clarke calculation |
| 91:94 | `VllRms/VphaseRms/IlineRms/PF` | V, V, A, pu |
| 95 | line-voltage closure | V, `Vab+Vbc+Vca` |
| 96 | AC semantics marker | fixed `2` for Vll reconstruction |
| 97:102 | inserted module counts | count |
| 103:108 | six arm-voltage references | V |
| 109:141 | controller dynamic-state diagnostics | mixed |
| 142:169 | packed MMC/DAB gate vectors | exact binary packing |
| 170:183 | AC closure and filter states | mixed |
| 184:256 | reserved for repaired startup, energy and power ledger | zero until assigned |
