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
| 41:42 | `PdabPrimaryRaw/PdabSecondaryRaw` | W, direct primary/secondary DC-terminal truth |
| 43:44 | `PdabBridgePrimary/PdabBridgeSecondary` | W, bridge AC-terminal voltage-current diagnostic |
| 45 | `PdabPrimaryMeasuredFilt` | W, one-switching-period filtered primary bridge power used by DAB MPC |
| 46 | `PdabPrimaryModelError` | W, filtered measured primary power minus active SPS model power |
| 47 | `PhiLatchFraction` | fraction of modules that latched `phiNext` at the current solver sample |
| 48 | `PdabSecondaryMeasuredFilt` | W, one-switching-period filtered secondary bridge power used by DAB MPC |
| 49 | `iZDistributionAmplitude` | A, equivalent amplitude of the selected absolute zero-sum circulating-current distribution |
| 50 | `armEnergyHardViolation` | J, best 2 ms predicted absolute six-arm energy constraint violation |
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
| 184:207 | startup, inserted-voltage, joint-current-MPC and mapping diagnostics | mixed |
| 208 | `armEnergyControlTime` | s, last 1 ms arm-energy candidate update |
| 209:211 | joint-current negative-sequence diagnostics | A/pu |
| 212:217 | `W_AP/W_AL/W_BP/W_BL/W_CP/W_CL` | J, physical FBSM arm energies |
| 218:220 | `W_phase_A/B/C` | J |
| 221 | `W_FBSM` | J, all 132 FBSM capacitors |
| 222:224 | `W_UL_A/B/C` | J, upper minus lower arm energy |
| 225:230 | `W_MVDC/W_Vpri/W_LV/W_armL/W_dabL/W_total` | J |
| 231:232 | `I_mmc_dc/P_mmc_dc` | A/W, from six physical arm currents and `sum(Vpri)` |
| 233:234 | `P_dab_primary/P_dab_secondary` | W, direct `sum(Vpri.*IpriDc)` and `Vlv*sum(IsecDc)` truth |
| 235 | `sum(VdcL.*IdcL)` | W, transfer-branch terminal power only |
| 236 | `P_load` | W, measured `Vlv*ILoad` |
| 237:238 | total DAB magnetic stored-energy derivative / transformer copper loss | W |
| 239:240 | DAB bridge energy residual / magnetizing-current RMS | W/A |
| 241:243 | upper/lower DC-current estimates and physical MVDC voltage | A/A/V |
| 244:245 | phase-energy spread / maximum absolute upper-lower energy | J |
| 246:248 | `W_FBSM_ref/W_MMC_buffer/W_MMC_target` | J |
| 249 | `P_loss_total_est` | W, 1 ms physical energy-balance observer |
| 250:252 | common DC feedforward / total-energy / maximum absolute arm-energy distribution current | A |
| 253:254 | circulating MPC cost / voltage margin | cost/pu |
| 255 | MMC loss value used by common-energy MPC | W |
| 256 | direct absolute six-arm energy FCS marker | fixed `7` |

The DAB physical measurements outside `DBG` are fixed-width root logs:

| Log | Width | Definition |
| --- | ---: | --- |
| `log_IdcL` / `log_IdcSec` | 24 / 24 | primary external-inductor and transformer-secondary currents |
| `log_VbridgePri` / `log_VbridgeSec` | 24 / 24 | bridge AC-terminal voltages |
| `log_IpriDcDab` / `log_IsecDcDab` | 24 / 24 | direct bridge DC-terminal currents |
| `log_ImagDab` | 24 | transformer excitation currents selected by the first half of one 48-channel SPS Multimeter |
| `log_IclvDab` | 24 | each physical LV output-capacitor branch current selected by the second half of the same Multimeter |

One SPS Multimeter is intentionally used for the two 24-channel groups. Two
independent Multimeter blocks were proven to share/overwrite the same
selection table in R2024b; that arrangement made `ImagDab` identical to
`IclvDab` and is prohibited by the W6 model contract. Its selection indices
must address the SPS global `mesurexmeter` table: C2 branch currents occupy
the first 24 entries and transformer `Iexc` is every third entry after them.
Using transformer block ordinals directly is also prohibited because it
silently swaps the capacitor channel with a mixture of `Iexc/Imag/Flux`.
