"""Inspect the saved SST experiment and optionally redraw the README figure."""

import argparse
import csv
from pathlib import Path

RESULTS = Path(__file__).resolve().parents[1] / "results" / "repaired_v003"
CASES = ("R0_same_controller_no_preview_full", "R5_robust_task_energy_full")


def read_case(case):
    with (RESULTS / case / f"{case}_metrics.csv").open(encoding="utf-8-sig") as source:
        row = next(csv.DictReader(source))
    return {
        "MVDC swing (V)": float(row["task_mvdc_max_V"]) - float(row["task_mvdc_min_V"]),
        "LVDC swing (V)": float(row["task_vlv_max_V"]) - float(row["task_vlv_min_V"]),
        "LVDC RMS error (V)": float(row["task_vlv_rms_error_V"]),
        "Arm peak (A)": float(row["arm_current_raw_peak_A"]),
    }


def report():
    reference, preview = map(read_case, CASES)
    print("W11 | voltage window 0.22-0.90 s | arm peak over 0-0.90 s")
    print(f"{'Measurement':<22} {'R0':>11} {'R5':>11} {'Change':>10}")
    for name, before in reference.items():
        after = preview[name]
        change = (after - before) / before
        print(f"{name:<22} {before:11.5f} {after:11.5f} {change:+10.2%}")


def draw(output):
    """Draw the archived 500 us traces. Use the case files for extrema."""
    trace = RESULTS / "W11_final" / "W11_physical_trace_500us.csv"
    with trace.open(encoding="utf-8-sig") as source:
        rows = [row for row in csv.DictReader(source) if float(row["time_s"]) >= 0.2]

    ink, muted, grid = "#142b44", "#455e77", "#dce5ee"
    blue, orange = "#086baf", "#c74b19"
    svg = [
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1060 510" '
        'width="1060" height="510" role="img" aria-labelledby="title detail">',
        '<title id="title">Load steps and the 20 kV DC link</title>',
        '<desc id="detail">The simulated load reaches 2.4 MW. With preview, '
        'the link voltage varies less during the rise and drop in demand.</desc>',
        '<rect width="1060" height="510" rx="12" fill="#f8fafc"/>',
        '<g font-family="Arial, Helvetica, sans-serif">',
    ]

    def text(x, y, label, size=16, color=muted, anchor="start", weight=400):
        svg.append(f'<text x="{x}" y="{y}" fill="{color}" text-anchor="{anchor}" '
                   f'font-size="{size}" font-weight="{weight}">{label}</text>')

    def line(x1, y1, x2, y2, color=grid, width=1):
        svg.append(f'<path d="M{x1} {y1} L{x2} {y2}" stroke="{color}" stroke-width="{width}"/>')

    def series(field, transform, color, width):
        points = []
        for row in rows:
            x = 90 + (float(row["time_s"]) - 0.2) * 1300
            y = transform(float(row[field]))
            points.append(f"{x:.2f},{y:.2f}")
        svg.append(f'<polyline stroke="{color}" stroke-width="{width}" fill="none" '
                   f'stroke-linejoin="round" points="{" ".join(points)}"/>')

    text(34, 42, "Load demand and DC link response", 26, ink, weight=700)
    text(1000, 41, "W11  /  500 µs samples", 16, muted, "end")
    text(34, 87, "Load power (MW)", 18, ink, weight=700)
    text(1000, 86, "Measured in the R0 simulation", 16, muted, "end")
    text(34, 259, "Deviation from 20 kV (V)", 18, ink, weight=700)
    line(556, 253, 592, 253, blue, 4)
    text(603, 259, "R0  ·  No preview", 17, blue, weight=700)
    line(788, 253, 824, 253, orange, 4)
    text(835, 259, "R5  ·  MMC preview", 17, orange, weight=700)
    for i in range(8):
        x = 90 + 130 * i
        line(x, 105, x, 201)
        line(x, 282, x, 453)
        text(x, 482, f"{200 + 100 * i}", anchor="middle")
    text(1043, 482, "ms", anchor="end")
    for value in (0, 1.2, 2.4):
        y = 201 - value * 40
        line(90, y, 1000, y)
        text(73, y + 5, f"{value:.1f}", anchor="end")
    for value in (-60, 0, 60, 120):
        y = 396 - value * 0.95
        line(90, y, 1000, y, grid if value else "#97aabd")
        text(73, y + 5, str(value), anchor="end")

    series("R0_Pload", lambda watts: 201 - watts * 40e-6, ink, 2.6)
    for case, color in (("R0", blue), ("R5", orange)):
        series(case + "_Vmvdc", lambda volts: 396 - (volts - 20000) * 0.95, color, 2.5)
    svg.append("</g></svg>")
    output.write_bytes(("\n".join(svg) + "\n").encode("utf-8"))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--svg", type=Path, help="Draw the saved W11 traces at this path")
    args = parser.parse_args()
    report()
    if args.svg:
        draw(args.svg)
