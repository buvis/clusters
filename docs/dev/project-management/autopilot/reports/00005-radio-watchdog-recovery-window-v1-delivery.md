# Radio watchdog delivery

Status: **PENDING** live delivery verification.

The fix is in local commit `5dd99336`. Finalize must wait for the required fresh completion review, then use the normal GitOps push. No push or live cluster call was made for this report.

## Local check

The radio entry under `CHANGELOG.md` / Unreleased / Fixed names the watchdog and says a failure message stays in pod status if recovery misses the deadline. The entry meets the requested check. No tests were written or rerun for this docs-only task.

## Previously observed baseline

Source: `00005-radio-watchdog-recovery-window-v1-baseline.json`, observed at `2026-12-05T22:52:45.267480+00:00`. These values are historical evidence, not fresh measurements.

- CronJob UID: `fd405723-c79b-4eca-94a6-559c403f9a6a`.
- Schedule: `*/2 * * * *`; last schedule: `2026-12-05T22:52:00Z`.
- Termination-message write was absent; the 30-second recovery sleep was present.

## Finalize read-only checks

1. Complete the required fresh completion review before the normal GitOps push.
2. Read CronJobs with `kubectl --kubeconfig cluster-home/infrastructure/.kube/kubeconfig get cronjobs --all-namespaces -o json`.
3. Locate the watchdog CronJob and confirm its shell writes the failure message to `/dev/termination-log`.
4. Compare the complete delivered shell with the manifest shell from commit `5dd99336`.
5. Wait for the next naturally scheduled Job after delivery.
6. Read Jobs with `kubectl --kubeconfig cluster-home/infrastructure/.kube/kubeconfig get jobs --all-namespaces -o json`.
7. Confirm the new Job belongs to the watchdog CronJob.
8. Read pods with `kubectl --kubeconfig cluster-home/infrastructure/.kube/kubeconfig get pods --all-namespaces -o json`.
9. Inspect that Job's pod status, termination message, and container exit code.
10. Check the historical failed pods against the UID checklist below.
11. Record the delivery revision, observation time, Job and pod UIDs, status, message, and exit code here.

Healthy scheduled Jobs exit before recovery. They cannot prove the failure paths. The offline test covers those paths; this task did not rerun it.

### Historical failed-pod UID checklist

- [ ] `snapcast-watchdog-29915080-lws8m`: `f7cb0d5f-cbe9-4fb8-b44f-f2674cd4efba`.
- [ ] `snapcast-watchdog-29917474-whkcc`: `8385991c-0311-4c86-968b-14a38132c7a7`.

Compare exact UIDs if the pods remain. Record any absence or mismatch; do not treat a reused name as the original pod. Do not delete these pods during verification.

No test Job, restart, induced failure, notification, or forced reconciliation is authorized for these checks. Leave live delivery verification **PENDING** until the read-only checks have recorded the normal GitOps delivery.
