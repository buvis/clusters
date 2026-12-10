import argparse
import json
import sys
from typing import NamedTuple

CAPACITY_MIB = 23_308
USED_AT_START_MIB = 17 * 1024
IMAGEFS_FREE_LIMIT_PERCENT = 15


class Scenario(NamedTuple):
    name: str
    reclaimable_mib: int
    sweep_before_batch: bool


def model_batch(scenario: Scenario, high: int, low: int, peak_added_mib: int) -> tuple[int, int, int]:
    available = CAPACITY_MIB - USED_AT_START_MIB
    used_percent = 100 - available * 100 // CAPACITY_MIB
    before_batch = USED_AT_START_MIB
    if scenario.sweep_before_batch and used_percent >= high:
        target_free = CAPACITY_MIB * (100 - low) // 100
        before_batch -= min(target_free - available, scenario.reclaimable_mib)

    peak = before_batch + peak_added_mib
    reclaimed_before_batch = USED_AT_START_MIB - before_batch
    remaining = peak
    if crosses_pressure_limit(peak):
        remaining -= scenario.reclaimable_mib - reclaimed_before_batch
    return before_batch, peak, remaining


def crosses_pressure_limit(used_mib: int) -> bool:
    available = CAPACITY_MIB - used_mib
    return available * 100 < CAPACITY_MIB * IMAGEFS_FREE_LIMIT_PERCENT


def main() -> None:
    parser = argparse.ArgumentParser(description="Compare periodic image GC before a batch.")
    parser.add_argument("--peak-added-mib", type=int, default=4096, help="batch peak disk growth")
    args = parser.parse_args()
    if not 0 < args.peak_added_mib <= CAPACITY_MIB:
        parser.error(f"--peak-added-mib must be between 1 and {CAPACITY_MIB}")

    config = json.load(sys.stdin)
    high = config["imageGCHighThresholdPercent"]
    low = config["imageGCLowThresholdPercent"]
    integers = all(isinstance(value, int) and not isinstance(value, bool) for value in (low, high))
    if not integers or not 0 <= low < high <= 100:
        raise SystemExit("Expected integer GC percentages with 0 <= low < high <= 100")

    print("Candidate kubelet overrides from the generated Talos config")
    print(json.dumps(config, indent=2))
    print()
    print("Synthetic disk model. Usage in GiB. Imagefs pressure below 15% free.")
    print(
        f"Capacity {CAPACITY_MIB / 1024:.2f} GiB, starting use {USED_AT_START_MIB / 1024:g} GiB, "
        f"batch adds {args.peak_added_mib / 1024:.2f} GiB at peak."
    )
    limit_mib = CAPACITY_MIB * (100 - IMAGEFS_FREE_LIMIT_PERCENT) // 100
    reclaim_mib = max(0, USED_AT_START_MIB + args.peak_added_mib - limit_mib)
    print(f"Reclaim {reclaim_mib / 1024:.2f} GiB before the batch to keep 15% free.")
    print(
        f"{'Scenario':<30} {'GC':<7} {'Before':>7} {'Peak demand':>11}"
        "  Pressure at peak → after reclaim"
    )
    for scenario in (
        Scenario("6 GiB eligible, sweep ran", 6 * 1024, True),
        Scenario("6 GiB eligible, no sweep", 6 * 1024, False),
        Scenario("No eligible cache, sweep ran", 0, True),
    ):
        for gc_high, gc_low in ((85, 80), (high, low)):
            before, peak, remaining = model_batch(scenario, gc_high, gc_low, args.peak_added_mib)
            at_peak = "yes" if crosses_pressure_limit(peak) else "no"
            after = "yes" if crosses_pressure_limit(remaining) else "no"
            policy = f"{gc_high}/{gc_low}"
            print(
                f"{scenario.name:<30} {policy:<7} {before / 1024:7.2f} {peak / 1024:11.2f}"
                f"  {at_peak} → {after}"
            )


if __name__ == "__main__":
    main()
