# V002 Validation Notes

## Final Active Configuration

- No PI paths.
- MMC task preview: 120 ms.
- MMC execution MPC: 40 ms, power-path gain 0.72.
- DAB: one-step bidirectional voltage-energy phi MPC.
- Task prediction enters only the MMC.
- C1 is 720 uF per DAB primary module.
- Dedicated MVDC buffer is 4 mF with no added resistor.

## Result Classification

The regulated load window (0.25-0.35 s) passes the +/-2% LVdc requirement and
is better than frozen noFF. The full 0.20-0.35 s window is not a startup pass
because simultaneous DAB bridge switching causes a short 104.72 Vpp transient.

| Item | Value | Status |
| --- | ---: | --- |
| LVdc mean, load window | 799.92 V | pass |
| LVdc min / max, load window | 793.63 / 805.53 V | pass |
| LVdc pp, load window | 11.902 V | pass |
| frozen noFF pp after 0.25 s | 13.921 V | reference |
| MVDC mean / pp | 19.984 kV / 229.87 V | pass |
| arm-current peak after 2 ms | 775.91 A | pass |
| FBSM final min / max / std | 989.61 / 1175.90 / 35.48 V | pass |
| FBSM full-window maximum | 1219.02 V | precharge transient open issue |
| Vpri final min / max / std | 766.14 / 893.91 / 13.43 V | pass |
| final load / DAB model power | 2.396 / 2.432 MW | pass |
| phi saturation / command saturation | 0.102% / 1.10% | pass |
| DAB switching-start LVdc pp | 104.72 V | open issue |

The archived sequential-module enable experiment is invalid: disconnected
modules lost their input-series energy constraint and collapsed Vpri when they
were reintroduced. That method was reverted and is not in the active model.
