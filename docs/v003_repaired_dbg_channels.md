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
| 41:42 | `PdabPrimaryRaw/PdabSecondaryRaw` | W, gate-derived bridge-terminal truth |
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
| 184:211 | startup, inserted-voltage, joint-current-MPC and mapping diagnostics | mixed |
| 212:217 | `W_AP/W_AL/W_BP/W_BL/W_CP/W_CL` | J, physical FBSM arm energies |
| 218:220 | `W_phase_A/B/C` | J |
| 221 | `W_FBSM` | J, all 132 FBSM capacitors |
| 222:224 | `W_UL_A/B/C` | J, upper minus lower arm energy |
| 225:230 | `W_MVDC/W_Vpri/W_LV/W_armL/W_dabL/W_total` | J |
| 231:232 | `I_mmc_dc/P_mmc_dc` | A/W, from six physical arm currents and `sum(Vpri)` |
| 233:234 | `P_dab_primary/P_dab_secondary` | W, measured gates, voltages and `IdcL` |
| 235 | `sum(VdcL.*IdcL)` | W, transfer-branch terminal power only |
| 236 | `P_load` | W, measured `Vlv*ILoad` |
| 237:238 | DAB inductor stored-energy derivative / copper loss | W |
| 239:240 | DAB bridge residual / voltage-equation RMS | W/V |
| 241:243 | upper/lower DC-current estimates and physical MVDC voltage | A/A/V |
| 244:245 | phase-energy spread / maximum absolute upper-lower energy | J |
| 246:248 | `W_FBSM_ref/W_MMC_buffer/W_MMC_target` | J |
| 249 | `P_loss_total_est` | W, 1 ms physical energy-balance observer |
| 250:252 | common DC feedforward / total-energy / phase-energy `iZ` terms | A |
| 253:254 | circulating MPC cost / voltage margin | cost/pu |
| 255 | MMC loss value used by common-energy MPC | W |
| 256 | W5 controller marker | fixed `5` |
