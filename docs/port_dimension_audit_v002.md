# V002 Controller Port Audit

The v002 synchronization script sets every controller port size explicitly and
the model compiles at stop time zero with these dimensions.

## Inputs

| Port | Dimension | Unit | Positive direction / meaning |
| --- | ---: | --- | --- |
| `t` | scalar | s | simulation time |
| `iAP/iAL/iBP/iBL/iCP/iCL` | scalar each | A | each MMC arm, top to bottom |
| `VaP/VaL/VbP/VbL/VcP/VcL` | `1x22` each | V | FBSM capacitor order, top to bottom |
| `Vpri` | `1x24` | V | DAB primary capacitor voltage |
| `Vdc` | `1x24` | V | common parallel LVdc voltage; elements represent the same bus |
| `ILoad` | scalar | A | positive current drawn by the CPL |
| `Vabc/Iabc` | `1x3` each | V / A | three-phase AC measurements; positive grid-to-MMC power convention |
| `VdcL/IdcL` | `1x24` each | V / A | DAB transfer-inductor measurements; connected to the controller |

## Outputs

| Port group | Dimension each | Destination |
| --- | ---: | --- |
| `PWMAP1/2/3/4` | `1x22` | A upper arm FBSM upper-left, upper-right, lower-left, lower-right switches |
| `PWMAL1/2/3/4` | `1x22` | A lower arm, same switch order |
| `PWMBP1/2/3/4`, `PWMBL1/2/3/4` | `1x22` | B upper/lower arms |
| `PWMCP1/2/3/4`, `PWMCL1/2/3/4` | `1x22` | C upper/lower arms |
| `DABPWM1/2` | `1x24` | DAB primary bridge left/right switch groups |
| `DABPWM3/4` | `1x24` | DAB secondary bridge left/right switch groups |
| `DBG` | `80x1` | validation and controller diagnostic bus |

No missing `VdcL/IdcL` port was found. `Vdc` is the common LV bus vector, and
`ILoad` is connected as positive load current.
