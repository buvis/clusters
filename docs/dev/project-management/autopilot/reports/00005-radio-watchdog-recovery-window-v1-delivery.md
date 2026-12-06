# Radio watchdog delivery

Flux applied revision `e15f78f888cddcece51a4c50b1f0e48288c56d72` to cluster-home on 2026-12-06. At 14:37:23 UTC the entire live watchdog command matched the Git manifest after Flux substitution. CronJob `radio/snapcast-watchdog` reached generation 25 with its original UID `fd405723-c79b-4eca-94a6-559c403f9a6a`. The rendered script SHA-256 was `bd1eba24ea7fc22512c04ecb860cfa9e87bc12cdc10676a191323c4186795a0c`. [GitHub Actions passed](https://github.com/buvis/clusters/actions/runs/47661850745).

## First scheduled run after verification

| Observation | Result |
|---|---|
| Schedule | 2026-12-06 14:38:00 UTC |
| Job | `snapcast-watchdog-29942798`, UID `fd15b168-c7b0-4954-97e4-086d464daddb`, Complete |
| Pod | `snapcast-watchdog-29942798-kjslb`, UID `eb2a0f4d-0591-4b3c-bde2-dfa90e8278c4`, Succeeded |
| Watchdog | 14:38:02 to 14:38:05 UTC, Completed, exit 0 |
| First probe | `mopidy=playing  snapserver=playing` |

The Job owner matched the CronJob UID, the pod owner matched the Job UID, and the Job inherited the reviewed script. The healthy path exited before recovery and had an empty termination message. Eleven offline tests passed with zero skips, including delayed playback, failed alert delivery, separate rollout outcomes and wakes with four or five seconds left in the polling window.

## Historical pods

Read-only verification at 14:38:12 UTC found both original pods still Failed with the same UIDs recorded in the investigation.

| Pod | UID |
|---|---|
| `snapcast-watchdog-29915080-lws8m` | `f7cb0d5f-cbe9-4fb8-b44f-f2674cd4efba` |
| `snapcast-watchdog-29917474-whkcc` | `8385991c-0311-4c86-968b-14a38132c7a7` |
