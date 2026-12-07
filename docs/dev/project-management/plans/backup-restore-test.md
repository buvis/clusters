# Plan: backup restore test (cluster-home)

Status: not started. No restore has run. The user said on 2026-12-05, and
again on 2026-12-06: do not start a test yet.

- 2026-12-05: stored at the user's request (restore from B2).
- 2026-12-05: updated at the user's request. The Kopia tests are part of the
  plan and run first.
- 2026-12-05: open questions addressed at the user's request. See
  "Decisions" and "Resolved questions".
- 2026-12-05: reviewed for harm to the live cluster at the user's request.
  See "No harm to the live cluster". Some step numbers changed.
- 2026-12-05: correction. The rebuild scripts exist in `bin/` (the user gave
  the path). An earlier version said that they were not found. See F16.
- 2026-12-05: the user decided D4. The in-place drill is not part of this
  plan.
- 2026-12-06: the user decided D1, D2, D3, D5 and D6.
- 2026-12-06: two independent reviews for harm, one for the backups and one
  for the running cluster. No critical finding. The plan has their
  supported findings. See "Independent review".
- 2026-12-06: at the user's request, each planned action is recorded, and
  no follow-up and no decision is open. See "Planned actions", decisions D7
  and D8, and resolved question 12. Nothing ran.
- 2026-12-06: a third independent review read the final text. It found one
  way to harm the backups in a note of a user step (a rollback of the NAS
  share, step 2) and eight more defects. All are repaired: steps 2, 6, 7,
  9, 10, 11, 13, 15 and 18, rules 6, 11 and 12, the hand-off to abort,
  and decision D9. See "Independent review". Nothing ran.
- 2026-12-07: one more independent check read only the repairs of the
  third review. It found no way to harm production. It found two medium
  and five low defects, all in the new text. All are repaired: rules 6,
  15 and 16, steps 6, 7, 9, 11, 13, 18 and 25, and the hand-off to abort.
  Step 2 (the NAS snapshot) is removed (decision D10). See "Independent
  review". Nothing ran.
- 2026-12-08: one more independent check read only the changes of
  2026-12-07. It found no way to harm production. It found one medium and
  two low defects, all in the NAS mount check (rule 16) and its text in
  the guard table. All are repaired: rules 15 and 16, steps 6, 9, 13 and
  18. The same agent then read the repair. It found two more low points
  in rule 16. They are repaired too. That last repair had no independent
  read. Nothing ran.

Each stage (A, B, C) needs the user's go-ahead before its first step.
No stage starts while "Unresolved questions" has an entry.

Research (2026-12-05 and 2026-12-06, read-only): manifests, `buvisctl` code,
the scripts in `bin/`, last night's job logs, Postgres status, node and
Longhorn capacity, Kopia 0.17 source, the barman plugin source (0.6.0 and
0.16.0) and docs, CloudNativePG 1.30.2 source, Backblaze docs, Linux 6.18.34
NFS source. Sources are at the end.

## Goal

Prove that the backups restore, without risk to production data.
Record the procedure that works. Turn the findings into a PRD.

## Planned actions (complete list, recorded 2026-12-06)

Nothing in this list has run. Each action has one owner and one start
condition. No action waits for a decision.

| No. | Action | Who | Starts when |
|---|---|---|---|
| 1 | Go-ahead for stage A | User | The user selects the day. |
| 2 | Stage A: prepare (steps 3 to 6) | User: steps 3, 5. Agent: steps 4, 6. | Action 1. |
| 3 | Stage B: Kopia repository on the NAS (steps 7 to 9) | Agent | Stage A passed, and the user gave the go-ahead for stage B. |
| 4 | Stage C: restore from B2, Postgres recovery (steps 10 to 18) | User: steps 10 to 12. Agent: steps 13 to 18. | Stage B passed, and the user gave the go-ahead for stage C. |
| 5 | Stage E: remove the test objects and the B2 keys (steps 24 to 26) | Agent: step 24. User: steps 25, 26. | Stage C ended. Also when a stage stopped and the user ends the tests. |
| 6 | Runbook, first version, from the commands that worked (step 27, decision D2) | Agent | Action 5. |
| 7 | One PRD from the findings, the decisions and the results (step 27, decision D5) | Agent | Action 6. |
| 8 | One hygiene PRD from the three items of "Seen outside the scope" (step 27) | Agent | Action 7. After the tests, so that they have a quiet cluster. |
| 9 | Remove this plan file and `docs/dev/tmp/restore-test/` (step 27) | Agent | The PRDs of actions 7 and 8 are in `prds/backlog/`. The first one holds the results table. |
| 10 | Do the tasks of the two PRDs | The user starts each PRD. | Action 9. |

A stage that stops on a failed check stays stopped (rule 12). The agent
then reports the cause and what stays: the namespace `restore-test`, the
two B2 keys (they end after 14 days) and a changed cap.
The user then decides one thing: do the stage again, or end the tests
(action 5). The report gives the recommendation of the agent. This is the
only decision that the list does not hold, because only a failed check
makes it.

### Tasks of the PRD (action 7)

The order is decided: F1 and F2 first (decision D5), then F19 (decision
D7), then by risk and by dependency. The findings give the details and
the fix of each task.

1. Repair `buvisctl restore` and `bin/restore-pvcs` (F1, F13), with an
   option to restore a named snapshot (F12). Acceptance: the in-place
   drill on `media/jellyseerr-config` (decision D4).
2. Close the Kopia server (F2): no LoadBalancer address, and only the
   ingress controller can connect.
3. One version of the barman plugin (F19). Acceptance: steps 15 to 17
   again, with the rules of this plan.
4. Backup of the control plane (F15, decision D6): the etcd snapshot
   CronJob and the machine config. Acceptance: a recovery in a throwaway
   Talos cluster.
5. Backup scripts that fail loud (F6), with `secretKeyRef` (F11) and with
   the caches outside the repository path (F14).
6. One maintenance owner (F3).
7. A verify each month, with an alert (F4).
8. Upgrade Kopia, and let Renovate see it (F5). The verify of step 7 runs
   before and after. The server then starts with authentication (F2).
9. Postgres history (F8, decision D1): 30 days, and a nightly dump through
   Kopia.
10. One copy of each volume on each Proxmox host (F18).
11. Encryption setting of the Postgres bucket (F17).
12. Lifecycle rule for old file versions in B2 (F10, decision D8). Not
    before tasks 7 and 9 are in use.
13. Runbook, final version, in buvis/docs (F7, F9, F10, F12, F16, F17,
    decisions D2 and D3): the restore page, the repair of `recreate.md`,
    the way to get a hidden file version back from B2 (F10), the B2
    settings that are not in git (F10, F17), a list of the data that has
    no backup (see "What exists"), and a check that the commands in the
    pages exist.

If step 15 shows that the deployed plugin cannot restore, task 3 becomes
task 1.

## What exists (measured 2026-12-05)

| Data | Mechanism | Copies |
|---|---|---|
| 19 Longhorn app volumes | Kyverno-generated CronJob per PVC at 03:00 UTC. Kopia snapshot into one repository. | NAS (`${FAST_NAS_PATH_PV}/storage/kopia/snapshots`) and a mirror in B2 bucket `backup-buvis-home-kopia` (04:00 UTC, `sync-to --delete`, 4460 blobs, 52.9 GB) |
| Postgres `buvis-pg-cluster` (authentik, linkace, windmill) | barman-cloud plugin: operator 0.16.0, sidecar 0.6.0 (F19). Base backup at 03:30 local time (02:30 UTC in winter) and WAL. | B2 bucket `backup-buvis-home-cnpg` only. Recovery window 7 days. |

Each data class has one backup mechanism. Kopia is the only backup of the
volumes: B2 holds a copy of the Kopia repository, not a second history.
Postgres has no on-site backup.

Not covered: NAS shares, `tdarr-cache`, `minio-buckets`.

The Kopia repository holds 26 sources (server log, 2026-12-05), all as
`root@cluster`: the 19 volumes and 7 from removed volumes
(`gtd/baikal-config`, `gtd/baikal-data`, `gtd/baikal-db`, `gtd/linkace-db`,
`gtd/xandikos-data`, `media/tdarr-data`, `security/authentik-db`). No other
machine writes to the repository.

Restore tooling:

- `buvisctl restore`: NAS repository, in place, one PVC.
- `bin/restore-pvcs`: runs `buvisctl restore` for each labelled PVC.
- `bin/backup-pvcs`: starts each snapshot CronJob at once.
- `bin/recreate-backup-jobs`: makes Kyverno create the snapshot CronJobs
  again.
- Nothing for B2. Nothing for Postgres.

The published procedure for a planned rebuild is `src/cluster/recreate.md`
in buvis/docs (docs.buvis.net). It has gaps (finding F16).

The cluster has one control plane node (finding F15).

## Why this order

1. Kopia on the NAS first. It needs no B2 key. It is the source of the B2
   copy, so a fault there is a fault in both copies. It is also the restore
   that is used most.
2. B2 second. The volume test is then a comparison with stage B. Postgres is
   the only new restore path.
3. No in-place drill in this plan (decision D4). It deletes live data, and
   the tool has a defect (finding F1). The PRD that repairs the tool gets
   the drill as its acceptance test.

## No harm to the live cluster (reviewed 2026-12-05 and 2026-12-06)

Each stage of this plan obeys these limits. The in-place drill does not, so
it moved out of the plan (decision D4).

1. They change no production object. They run no command in a production
   pod.
2. They read production through the Kubernetes API only (`get`, `logs`,
   `top`).
3. They read the Kopia repository on the NAS through a read-only mount.
4. They read B2 with read-only keys.
5. Each object of a test is in namespace `restore-test`. Its name starts
   with `rt-`.
6. To undo the tests, do stage E: delete namespace `restore-test` (steps 24
   and 25), then the B2 keys and a changed cap (step 26).
   The table below lists each thing that the tests add. Nothing else
   changes.

### What the tests add

| What | Where | Removed by |
|---|---|---|
| Namespace `restore-test`: a service account, a role, a quota, three secrets, Jobs, volume claims, one Postgres copy | Kubernetes API | steps 24 and 25 |
| Longhorn volumes: `rt-work` (8Gi) and one more at a time (20Gi at most), two copies each. The copies can be on any worker (the storage class has `dataLocality: disabled`). | data disks of the workers | deleted with the claim |
| Images on the test node: Python (about 50 MB), Postgres (240 MB), barman sidecar (172 MB). A second sidecar image only in the second run of step 15. | system disk of one worker | no step. They stay until the kubelet needs the space. |
| Two read-only application keys | B2 account | step 26 |
| The B2 key of the Postgres bucket, in the log of one test pod (F19) | system disk of the test node | the log goes with the pod (step 16), the key in step 26 |
| A daily cap of 5 dollars, only if a cap was lower (step 12) | B2 account | step 26 sets the old value again |

Load: about 53 GB of reads from the NAS (step 7: each stored chunk one
time), at 20 MiB for each second, with two readers, through the house
gateway. The data of three volumes from the NAS (step 8). About 5 GB of
data from B2 and the directory data of the snapshots (step 13: each stored
chunk with a probability of 0.1), at 5 MiB for each second. The newest
Postgres backup from B2 (step 15) and one older backup (step 17), with no
speed limit.

### Possible harm and the guard

| Asset | Possible harm | Guard |
|---|---|---|
| Kopia repository on the NAS. It is the only backup of the volumes. | A client writes to it: a snapshot, an index, a log, maintenance. | Three layers. One: the commands of the tests (`snapshot list`, `snapshot verify`, `content verify`, `restore`) write nothing and start no maintenance (Kopia source). Two: `--readonly` makes Kopia refuse each write. Three: the NFS mount is read-only, and each Job checks that before it starts Kopia. No scratch claim has the snapshot label (rule 3). The disconnect at the end of a Job deletes only the config file and the cache directory of that Job. |
| Pods on the test node that mount the NAS read-write: media apps all day, snapshot jobs at night | A read-only mount of the same export makes their mount read-only. | Kernel 6.18.34 gives a read-only mount and a read-write mount of one export separate superblocks, so one cannot change the other (stable kernel source; Talos adds no patch for NFS). The preflight stops on another kernel version. No test pod runs in the backup window (rule 8), so no test mount exists when the snapshot jobs run. The test node does not run the Kopia server. The NAS mount check (rule 16) looks for write errors in the logs of these pods, from the first Job that mounts the NAS to the day after each stage. Steps 9 and 18 read the logs of the next snapshot jobs and of the sync job. |
| B2 buckets | A write, a delete, a retention run. | Read-only keys. `--readonly`. The test ObjectStore has no `retentionPolicy`. The Postgres copy has no `plugins` section, so it archives nothing (checked in the source of CloudNativePG and of both sidecar versions). |
| B2 account | A reached daily cap refuses each call of that class for every key until 00:00 UTC. The WAL archive and the nightly sync then stop. | The user reads the caps before the first download (step 12). If a cap is below 5 dollars, the stage stops until the user sets 5 dollars: a day of tests cannot cost that much. No Job runs after 21:00 UTC (rule 8), so a test does not use the allowance of the next day. |
| Live volumes | A restore over live data. A delete of a live claim. | A pod can mount only the claims of its own namespace. The namespace has Pod Security level `baseline`: no `hostPath`, no privileged container. The agent writes only in `restore-test` (see "Access of the agent"). |
| Live Postgres | The copy writes into the live archive. An app connects to the copy. | No `plugins` section. Read-only key. No LoadBalancer. A different name and namespace. The copy is deleted on the same day (step 16). |
| System disks of the workers (24 GB) | Images, caches or logs fill a disk. The kubelet then evicts pods. | One test node with 8 GB free or more. Kopia writes its files to `rt-work`, with hard limits for its caches and logs (rule 6). Each container that the plan defines has an `ephemeral-storage` limit of 1Gi, also the Postgres copy and its sidecar. The init container that Kyverno adds has none. |
| CPU and memory of the workers | A verify takes all cores. Kyverno removes CPU limits. The descheduler evicts pods from a node whose requests are above 50 percent. | `GOMAXPROCS=2`, so Kopia uses two cores at most. Memory limit 2Gi. The preflight needs requests below 40 percent on the test node. A test adds 5 percent of CPU and 7 percent of memory at most (the Postgres copy with its sidecar), so the node stays below 50 percent. |
| Longhorn capacity | Scratch volumes take the room that production needs. | Not more than `rt-work` and one more volume at a time (28 GiB). A ResourceQuota in the namespace enforces it (30Gi, two claims). Preflight. |
| Node maintenance | A PodDisruptionBudget of the Postgres copy blocks a drain. | `enablePDB: false`. The copy is deleted on the same day. |
| NAS and house network | Long reads slow other users. The NAS is in another subnet, so the reads go through the house gateway, which also serves DNS for the cluster. | Speed limits (`--max-download-speed`): 20 MiB for each second from the NAS, 5 MiB from B2. Step 7 limits the readers of the verify: `snapshot verify` has two directory readers and two file workers (`--file-parallelism=2`), and `content verify` has two readers (`--parallel=2`). The restores of steps 8 and 14 have the 8 readers of the production restore command, with the same speed limit. The Postgres recovery has no speed limit: the ObjectStore has no field for the speed of a restore. It downloads one base backup and the WAL after it. A base backup of production takes 80 seconds, so the download is short. |
| Secrets | A value shows in a log or in the session of the agent. A value stays on a scratch volume. | `secretKeyRef`. The agent does not read secrets: its role has no `get` on them, and rules 10 and 11 forbid a Job or an `exec` that prints one. Kopia writes no password file. Its config file, which holds the B2 key in the B2 Jobs, is on a memory volume of the pod and goes away with the pod (rule 6). The B2 Jobs do not print `kopia repository status` (it shows the key ID). The agent never reads the log of a `plugin-barman-cloud` container (F19). The agent does not print the logs of production apps: the NAS mount check counts lines, and prints only the lines that match when a count is not 0 (rule 16). No log collector runs in the cluster. |

### Access of the agent

The agent has the admin kubeconfig. For the tests it uses it in two ways
only:

- Read: `kubectl get`, `describe node`, `logs`, `top` and `auth can-i`.
- Write: each `create`, `delete` and `exec` has the flags
  `--as=system:serviceaccount:restore-test:rt-agent -n restore-test`. The
  API server then permits only what role `rt-agent` permits: Jobs, volume
  claims and the Postgres test objects in `restore-test`. It refuses a write
  in each other namespace.

The agent uses no other write command in stages A to C: no `apply`, `patch`,
`edit`, `scale`, `label`, `flux`, `talosctl` or `buvisctl`, and no script
from `bin/`. The user does the writes that need the admin role: steps 5,
10, 11 and 25.

Limits of this guard (review of 2026-12-06):

- The service account stops a wrong namespace and a wrong kind of object.
  It is not a hard boundary: the session of the agent holds the admin
  kubeconfig, and a write without the `--as` flag runs as admin.
- The role has no `get` on secrets. But a Job or an `exec` of the service
  account can read each secret of `restore-test`. Rules 10 and 11 are the
  guard there.
- The API server enforces two more limits in the namespace, also against a
  mistake of the agent. Pod Security level `baseline` refuses a privileged
  container, a `hostPath` volume and a host namespace. A ResourceQuota
  permits 30Gi of volume claims and two claims.

### Stop and abort

Stop a stage when one of these occurs. Report it. Do not repair.

- A node is not Ready, or reports a pressure condition.
- A Longhorn volume of production is not `healthy`.
- The test node has less than 5 GB free on its system disk.
- A check of a step fails (rule 12).
- A node restarts, or a HelmRelease of Longhorn, CloudNativePG, the barman
  plugin or Kyverno changes during a test (an automatic update can do
  that).
- A verify reports an error. This is a finding about the backups. Do not
  run `kopia maintenance`, `kopia snapshot fix`, `kopia blob delete` or a
  repair of any kind.

To abort a test: delete its Job as the service account. To remove
everything: steps 24 and 25.

If the agent stops in the middle of a stage (for example at a usage limit),
test objects stay. A Job ends at its time limit, so it needs no action.
The Postgres copy has no time limit. The user then removes it:

1. Go to `cluster-home/`.
2. Run `kubectl get namespace restore-test`. Expected: a header line,
   then one line with `restore-test` and `Active`. If the namespace is
   not found, kubectl points at another cluster: stop.
3. Run `kubectl -n restore-test delete clusters.postgresql.cnpg.io rt-pg --ignore-not-found`.
   Expected: `cluster.postgresql.cnpg.io "rt-pg" deleted`, or no output
   if no copy exists. The command names one test object, so it cannot
   delete a production object. The claim `rt-pg-1` goes away with the
   copy. The claim `rt-work`, the ObjectStore and the secrets stay for
   the next session.
4. Optional. To stop a Job before its time limit, run
   `kubectl -n restore-test get jobs`. Then run
   `kubectl -n restore-test delete job <name>` with a name from that
   list.

### What the tests do not prove

- That a snapshot holds each file of the live volume. The tests do not read
  live volumes.
- A bootstrap of the cluster from git (decision D3).
- The in-place restore tool (decision D4).
- A restore of hidden file versions in B2 (F10).
- The restore time of all 19 volumes. The tests restore three.
- That each byte in B2 is readable. Step 13 reads a sample (each stored
  chunk with a probability of 0.1) and checks that the blob of each chunk
  is in the bucket and is long enough. The tests do not read 100 percent
  of B2 (resolved question 12). The NAS repository, which is the source of
  the B2 copy, is read 100 percent in step 7. Task 7 of the PRD adds the
  regular verify.
- A Postgres recovery with a repaired plugin. Step 15 uses the deployed
  sidecar 0.6.0 (F19, decision D7). Task 3 of the PRD does the recovery
  again after the repair.

### Measured for this review (2026-12-05, and 2026-12-06 where given)

- Nodes: kernel 6.18.34. Workers: 6.95 CPU, 11.7 to 12.7 GB of memory, 24 GB
  system disk. Use: 11 to 25 percent CPU, 26 to 35 percent memory.
  `buvis-worker-02`: 12 GB free on the system disk. Its pods request 34
  percent of its CPU and 12 percent of its memory (2026-12-06).
- Longhorn: 25 volumes, all healthy (one is detached). Workers 01 to 03:
  545 GB disks, 285 to 365 GB available, 106 to 120 GB of scheduling room.
  Workers 04 to 07: 182 GB disks, 156 to 171 GB available, 77 to 104 GB of
  room. Settings: over-provisioning 100 percent, minimal available 25
  percent. Storage class `longhorn`: two copies, `dataLocality: disabled`
  (2026-12-06), so the copies of a volume can be on any worker.
- Images: Kopia (70 MB) is on workers 01, 02 and 04 to 07. Postgres and the
  barman sidecar are on workers 03, 06 and 07. The Postgres primary is on
  worker 03. The Kopia server is on worker 01.
- Network: NetworkPolicies exist only in `flux-system`. A new namespace has
  no network limit.
- Kyverno: five cluster policies. `inject-timezone` adds an init container
  to each pod. `remove-cpu-limits` removes each CPU limit.
  `snapshot-cronjob-controller` acts only on a claim with the snapshot
  label. Two policies act on Ingress objects only.
- The CloudNativePG operator watches all namespaces (chart default). It
  works in local time (`TIMEZONE: Europe/Berlin`).
- Postgres pods: the sidecar image is `plugin-barman-cloud-sidecar:v0.6.0`
  in all three (2026-12-06). See F19.
- Descheduler (2026-12-06): the policy that runs is the chart default. It
  evicts pods from a node whose CPU, memory or pod requests are above 50
  percent, if another node is below 20 percent. It does not evict a pod
  with a volume claim.
- Pod logs: no log collector runs. The DaemonSets are those of Cilium and
  Longhorn only (2026-12-06).
- The NAS is in another subnet than the nodes
  (`operations/flux-system/extras/cluster-config.yaml`).

## Rules for every step

1. Backups are read-only for a test. B2: read-only application keys. NAS
   repository: NFS mount with `readOnly: true`. Kopia: `--readonly` on
   connect. Each Kopia client is the maintenance owner (`root@cluster`); a
   read-only client runs no maintenance.
2. Restore to scratch volumes in namespace `restore-test`. Never to a live
   PVC.
3. Do not put the `snapshot.home.arpa/enabled` label on a scratch PVC.
   Kyverno would create a snapshot job that writes to the live repository.
   After each new claim, `kubectl -n restore-test get cronjobs` must show
   nothing. Record the nodes that hold the two copies of the claim.
4. Start no copy of an app. Check the data offline.
5. The Postgres copy has no `plugins` section, no `backup` section, no
   LoadBalancer, no managed roles and `enablePDB: false`. The test
   ObjectStore has no `retentionPolicy`. The copy holds all production
   data: read counts and times from it, no row content.
6. Kopia cache and logs go to the `rt-work` PVC. Not to the worker system
   disk. Not into the repository path. The NAS repository and the B2 copy
   have separate directories there (`/work/nas`, `/work/b2`), so that a B2
   check never reads from the cache of a NAS check. Each connect sets hard
   cache limits (1000 MB of content, 2000 MB of metadata). Without them
   Kopia keeps each cache item for 10 minutes, which fills `rt-work`.
   The Kopia config file goes to a memory volume of the pod (`/conf`). In
   the B2 Jobs it holds the B2 key, and a memory volume goes away with the
   pod. Each Kopia script ends with `kopia repository disconnect` in a
   `trap`, which deletes the config file and the cache of that Job. The
   plan does not depend on the `trap`: a pod can end with no run of it
   (for example when the kernel kills it for memory). The cache then
   stays on `rt-work` until the claim is deleted. Kopia stores no
   password file (`KOPIA_PERSIST_CREDENTIALS_ON_CONNECT=false`).
7. Use the production Kopia image and
   `--override-hostname=cluster --override-username=root`.
8. Start a Job only between 07:00 and 17:00 UTC (08:00 to 18:00 CET). Each
   Job has `activeDeadlineSeconds: 14400`, so no Job runs after 21:00 UTC.
   The Postgres copy has no time limit: create it before 15:00 UTC and
   delete it on the same day. At the end of a work day no pod runs in
   `restore-test`. The production backups run between 23:00 and 06:30 UTC.
   Kopia, in UTC: snapshots 03:00, sync 04:00, maintenance 06:00. Postgres
   base backups, in the local time of the operator (UTC+1 in winter, UTC+2
   in summer): each day 03:30, each Sunday 02:00, each first day of a month
   01:00. The B2 caps count from 00:00 UTC.
9. Each script starts with `set -euo pipefail`. Jobs use `restartPolicy:
   Never` and `backoffLimit: 0`. Save the log of a Job to
   `docs/dev/tmp/restore-test/` before you delete the Job.
10. Never print the YAML of the Kopia CronJobs, Jobs or Pods in the app
    namespaces or in `storage`. They hold secrets as plain values. Use
    `-o custom-columns` and `kubectl logs`. In `restore-test`, never read
    the log of a container `plugin-barman-cloud` and never use
    `--all-containers`: the sidecar 0.6.0 prints the B2 key (F19). Never
    create a Job or run an `exec` that prints a secret.
11. Before each `create`, run it with `--dry-run=server -o yaml` as the
    service account. Check the output: the namespace is `restore-test`,
    each `nfs` volume has `readOnly: true`, no container is privileged, no
    `hostPath`, no snapshot label, the node selector is the test node, the
    Kopia config path is in `/conf`, and the Kopia directories agree with
    the repository (`/work/nas` or `/work/b2`). For the Postgres objects: no `plugins`, `backup` or
    `managed` section and no `retentionPolicy`. A Pod Security warning in
    the output is a stop. The manifests in this plan are drafts; nothing
    has run. Keep the manifests of a test in `docs/dev/tmp/restore-test/`
    (temporary files, not in git). Never put one below
    `cluster-home/operations/`: Flux applies the manifests there.
12. Stop at the first result that is not the expected result. Report it. Do
    not change a backup or a live volume to continue. Three steps name a
    second run of their own: step 8 (owner errors), step 13 (the region of
    the bucket) and step 15 (a failed recovery). No other second run is
    permitted. Where a step says "report it and continue", the result goes
    into the results table and the stage continues.
13. Do not run `buvisctl restore`, `bin/restore-pvcs`, `bin/backup-pvcs` or
    `bin/recreate-backup-jobs` in stages A to C. They act on production
    volumes and on the live repository.
14. One test at a time. Do not start a stage during an upgrade of Talos,
    Kubernetes or Longhorn, or while another session changes the cluster.
15. Before the first `create` of each day, do the preflight of step 6
    again, without a new baseline. Select the test node again and record
    it. Do the NAS mount check there too (rule 16). The facts of an
    earlier day can be old: the Postgres primary can be on another node,
    a disk can be fuller, the pods on the test node can be other pods.
16. The NAS mount check. Pods on the test node mount the NAS read-write
    (see the guard table). The check looks for a write error in their
    logs. It is a second guard: the first one is the kernel fact in the
    guard table. The Jobs of steps 7, 8, 13 and 14 mount the NAS.
    - The pods: each pod outside `restore-test` that has an `nfs` volume
      or a claim of a volume that has `spec.nfs`. Take the pods on the
      test node of the day, and on each node that was the test node on
      an earlier day with a Job that mounted the NAS. Make the list new
      for each check, with `kubectl get` and `-o custom-columns`, not
      YAML (rule 10). A pod can start during a test, and the test node
      can change (rule 15).
    - The count: do not print these logs, because they are logs of
      production apps. Save the log of one pod
      (`kubectl logs --all-containers`, with the time flag below) to one
      file in the scratchpad directory of the session. Count the lines
      that match `read-only file system`, with capital and small letters
      as equal (`rg -c -i --include-zero`). Go programs, such as Kopia,
      print this text with a small `r`. Other programs print a capital
      `R`. The next log replaces the file. Delete the file at the end of
      the check. If `kubectl logs` gives an error, the pod has no count:
      an empty file also gives 0. Record the pod as not checked: report
      it and continue.
    - The time: in a preflight before the first Job that mounts the NAS,
      count the 24 hours before (`--since=24h`). After that Job started,
      count from its start (`--since-time=<time>`), on each later day
      and in each later stage. That start does not change.
    - When: in each preflight (step 6, rule 15), ten minutes after the
      first Job of a day that mounts the NAS, at the end of each such
      day, and on the day after a stage (steps 9 and 18).
    - Expected: the count of each pod is 0. Count all pods first. If a
      count is not 0: print only the lines that match, delete a Job that
      still runs, stop and report.
    - A workload (a Deployment, a StatefulSet or a CronJob) can print
      such lines with no test. The check leaves a workload out only
      after the user saw its lines in a report and decided to do the
      stage again ("Planned actions"). Record each workload that is left
      out.
    - Limits: `kubectl logs` gives the log of the running container
      only, and only the part that the node still keeps. A pod that was
      replaced has no log of its old container.

## Steps

### Stage A: prepare

1. **User.** Do the custody check. It needs no cluster access. Two routes
   lead to the data in B2. One of them must work with nothing from the
   house.
   - Route A: the SOPS PGP private key (see `.sops.yaml`). It decrypts
     `cluster-secrets.yaml` in this public repo. That file holds the B2 keys
     and the Kopia password. A clone of the repo needs no login.
   - Route B: the B2 login with a second factor that is not in the house,
     and the Kopia password.

   Write yes or no for each item into the results table, not the location.

   Done 2026-12-05 (user): the SOPS PGP private key, the Kopia password and
   the B2 login each exist outside the house. Both routes work.

2. Not used (decision D10, 2026-12-07). An earlier version asked the user
   for a snapshot of the NAS share before the tests. No step needs it:
   the tests cannot write to the repository. It had two hazards. A
   rollback to the snapshot deletes each newer backup. A snapshot of a
   share that holds the media folders keeps each deleted file, and can
   fill the NAS. Make no NAS snapshot for the tests.

3. **User.** Go to `cluster-home/`. Run `test -n "$KOPIA_PASSWORD" && echo set`.
   Expected: `set`. If not, mise did not load the environment. Stop.

4. **Agent.** Write this manifest to `docs/dev/tmp/restore-test/access.yaml`.
   This step changes nothing in the cluster.

   ```yaml
   apiVersion: v1
   kind: Namespace
   metadata:
     name: restore-test
     labels:
       pod-security.kubernetes.io/enforce: baseline
       pod-security.kubernetes.io/warn: baseline
   ---
   apiVersion: v1
   kind: ServiceAccount
   metadata:
     name: rt-agent
     namespace: restore-test
   automountServiceAccountToken: false
   ---
   apiVersion: rbac.authorization.k8s.io/v1
   kind: Role
   metadata:
     name: rt-agent
     namespace: restore-test
   rules:
     - apiGroups: [""]
       resources: [persistentvolumeclaims]
       verbs: [get, list, watch, create, delete]
     - apiGroups: [""]
       resources: [pods, pods/log, events]
       verbs: [get, list, watch]
     - apiGroups: [""]
       resources: [pods/exec]
       verbs: [get, create]
     - apiGroups: [batch]
       resources: [jobs]
       verbs: [get, list, watch, create, delete]
     - apiGroups: [postgresql.cnpg.io]
       resources: [clusters]
       verbs: [get, list, watch, create, delete]
     - apiGroups: [barmancloud.cnpg.io]
       resources: [objectstores]
       verbs: [get, list, watch, create, delete]
   ---
   apiVersion: rbac.authorization.k8s.io/v1
   kind: RoleBinding
   metadata:
     name: rt-agent
     namespace: restore-test
   roleRef:
     apiGroup: rbac.authorization.k8s.io
     kind: Role
     name: rt-agent
   subjects:
     - kind: ServiceAccount
       name: rt-agent
       namespace: restore-test
   ---
   apiVersion: v1
   kind: ResourceQuota
   metadata:
     name: rt-quota
     namespace: restore-test
   spec:
     hard:
       requests.storage: 30Gi
       persistentvolumeclaims: "2"
   ```

   The labels make the API server refuse a privileged container, a
   `hostPath` volume and a host namespace in `restore-test`. The quota
   limits the scratch volumes. It has no CPU or memory part, so it does not
   refuse the pods of Kyverno or of CloudNativePG.

5. **User.** Create the namespace with the access of the agent, then the
   Kopia secret. Use the shell of step 3.
   1. Run `grep '^kind:' ../docs/dev/tmp/restore-test/access.yaml`.
      Expected: five lines, in this order: `kind: Namespace`,
      `kind: ServiceAccount`, `kind: Role`, `kind: RoleBinding`,
      `kind: ResourceQuota`. If the output is different, stop: the file is
      not the file of step 4.
   2. Run `kubectl apply -f ../docs/dev/tmp/restore-test/access.yaml`.
      Expected: five lines that end with `created`.
   3. Run `kubectl -n restore-test create secret generic rt-kopia --from-literal=KOPIA_PASSWORD="$KOPIA_PASSWORD"`.
      Expected: `secret/rt-kopia created`.

6. **Agent.** Preflight. Stop if a check fails. Rule 15 repeats it on each
   test day.
   - The time is in the work window (rule 8).
   - Access: `kubectl auth can-i create jobs -n restore-test --as=system:serviceaccount:restore-test:rt-agent`
     gives `yes`. The same question for `delete persistentvolumeclaims -n media`
     gives `no`. The same question for `get secrets -n restore-test` gives
     `no`. `kubectl auth can-i --list` with the same `--as` flag shows for
     `-n restore-test` the rules of the role and the default rules
     (self-review, discovery) only, and for `-n storage` the default rules
     only.
   - Namespace `restore-test` has the two Pod Security labels with the
     value `baseline`, and the quota `rt-quota`.
   - Each node is Ready and reports no pressure condition. The kernel is
     6.18.34, the version whose NFS code was read. If it is another
     version, stop: read `NFS_SB_MASK` and `nfs_get_tree_common` of that
     version first (see the guard for the pods that mount the NAS).
   - Each attached Longhorn volume is `healthy`. Three nodes or more each
     have more than 50 GB of scheduling room and more than 100 GB available
     (2026-12-05: all seven workers). The storage class `longhorn` still
     has two copies.
   - No HelmRelease and no Kustomization is in progress or failed.
   - Select the test node: a worker on higgs (01 to 03) that has the Kopia
     image and runs neither the Postgres primary nor the Kopia server. It
     must have 8 GB or more free on the system disk and 4 GB or more of
     free memory
     (`kubectl get --raw /api/v1/nodes/<node>/proxy/stats/summary`). The
     requests of its pods must be below 40 percent of its CPU and of its
     memory (`kubectl describe node <node>`, "Allocated resources"). The
     descheduler evicts pods from a node above 50 percent, and a test adds
     5 percent of CPU and 7 percent of memory at most (the Postgres copy
     with its sidecar: 350m and 768Mi). Record the free space of its
     system disk.
     2026-12-06: `buvis-worker-02` (CPU requests 34 percent, memory 12
     percent).
   - Do the NAS mount check (rule 16). Record the pods and their counts.
   - Record the sidecar image of the pods of `buvis-pg-cluster`
     (2026-12-06: `plugin-barman-cloud-sidecar:v0.6.0`, see F19).
   - The snapshot jobs, the sync job and the Postgres backup of the last
     night completed. Read the logs of two snapshot jobs and of the sync
     job: a completed Job can hide a failure (F6). Record the lines
     `Count`, `Total Bytes` and `Total Packed` of `kopia content stats`
     from one snapshot log. They give the number and the size of the
     chunks that are in use, and thus the size of steps 7 and 13. Step 7
     also reads the chunks that are marked as deleted, so it can read
     more, up to the size of the repository.
   - The Kyverno cluster policies are the five of "Measured for this
     review". If there is a new one, read what it does to a new namespace.
   - Save the health baseline to `docs/dev/tmp/restore-test/baseline.txt`:
     node conditions, state and robustness of each Longhorn volume, pods
     that are not Running or Succeeded, Flux Kustomizations and HelmReleases
     that are not Ready, the phase of `buvis-pg-cluster`.

### Stage B: Kopia repository on the NAS

7. **Agent.** Verify the repository. Create this claim and this Job. Take
   the image line from `operations/storage/kopia/jobs/kopia-sync-to-b2.yaml`
   and the NAS values from `operations/flux-system/extras/cluster-config.yaml`.
   The Job runs as root, as the production jobs do, but not privileged.

   ```yaml
   apiVersion: v1
   kind: PersistentVolumeClaim
   metadata:
     name: rt-work
     namespace: restore-test
   spec:
     storageClassName: longhorn
     accessModes: [ReadWriteOnce]
     resources:
       requests:
         storage: 8Gi
   ---
   apiVersion: batch/v1
   kind: Job
   metadata:
     name: rt-nas-verify
     namespace: restore-test
   spec:
     backoffLimit: 0
     activeDeadlineSeconds: 14400
     template:
       spec:
         restartPolicy: Never
         automountServiceAccountToken: false
         nodeSelector:
           kubernetes.io/hostname: <test node>
         containers:
           - name: kopia
             image: <production Kopia image with digest>
             env:
               - name: KOPIA_PASSWORD
                 valueFrom:
                   secretKeyRef:
                     name: rt-kopia
                     key: KOPIA_PASSWORD
               - name: KOPIA_CONFIG_PATH
                 value: /conf/repository.config
               - name: KOPIA_CACHE_DIRECTORY
                 value: /work/nas/cache
               - name: KOPIA_LOG_DIR
                 value: /work/nas/logs
               - name: KOPIA_LOG_DIR_MAX_SIZE_MB
                 value: "200"
               - name: KOPIA_CONTENT_LOG_DIR_MAX_SIZE_MB
                 value: "200"
               - name: KOPIA_PERSIST_CREDENTIALS_ON_CONNECT
                 value: "false"
               - name: GOMAXPROCS
                 value: "2"
             resources:
               requests:
                 cpu: 250m
                 memory: 512Mi
               limits:
                 memory: 2Gi
                 ephemeral-storage: 1Gi
             command: ["/bin/bash", "-c"]
             args:
               - |
                 set -euo pipefail
                 ro=0
                 while read -r _ dir _ opts _; do
                   if [[ $dir == /snapshots && ,$opts, == *,ro,* ]]; then ro=1; fi
                 done < /proc/mounts
                 if [[ $ro != 1 ]]; then echo "the repository mount is not read-only"; exit 1; fi
                 mkdir -p /work/nas
                 trap 'kopia repository disconnect || true' EXIT
                 kopia repository connect filesystem --path=/snapshots --readonly \
                   --override-hostname=cluster --override-username=root \
                   --max-download-speed=20971520 \
                   --content-cache-size-mb=500 --content-cache-size-limit-mb=1000 \
                   --metadata-cache-size-mb=500 --metadata-cache-size-limit-mb=2000
                 status=$(kopia repository status)
                 echo "$status"
                 [[ $status =~ Read-only:[[:space:]]+true ]]
                 kopia snapshot list --all
                 kopia blob stats --prefix=q || echo "blob stats failed"
                 rc=0
                 kopia snapshot verify --file-parallelism=2 --max-errors=100 || rc=1
                 kopia content verify --full --include-deleted --parallel=2 || rc=1
                 exit $rc
             volumeMounts:
               - name: work
                 mountPath: /work
               - name: kopia-conf
                 mountPath: /conf
               - name: snapshots
                 mountPath: /snapshots
                 readOnly: true
         volumes:
           - name: work
             persistentVolumeClaim:
               claimName: rt-work
           - name: kopia-conf
             emptyDir:
               medium: Memory
               sizeLimit: 1Mi
           - name: snapshots
             nfs:
               server: <FAST_NAS_SERVER_IP>
               path: <FAST_NAS_PATH_PV>/storage/kopia/snapshots
               readOnly: true
   ```

   The script stops before Kopia starts if the mount is not read-only. It
   stops before the verify if Kopia does not report `Read-only: true`. The
   speed limit is 20 MiB for each second, because the reads go through the
   house gateway.
   Kopia stores a file as chunks (Kopia calls a chunk a content), and it
   stores each chunk one time. The two verify commands do different work
   (decision D9). `snapshot verify` walks each snapshot. It checks that
   each chunk of each file is in the index and that the blob of the chunk
   exists. It reads the directory data only. `content verify --full
   --include-deleted` reads each chunk of the index one time, decrypts it
   and checks it. The script runs both, also when the first one fails, and
   it fails if one of them fails. The script limits the readers:
   `snapshot verify` has two directory readers and two file workers
   (`--file-parallelism=2`), and `content verify` has two readers
   (`--parallel=2`; its default is 16).
   Expected: 26 sources (see "What exists"). Each of the 19 volumes has a
   snapshot from the last night. No snapshot line has `errors:` or
   `incomplete:`. Both verify commands end with no error. Keep the log:
   it is the reference snapshot list.
   The reads are about the size of the repository (53 GB): each chunk one
   time. At the speed limit that is about one hour. With two readers and
   many small chunks it can be more. One condition: Kopia reads the
   directory data as full blobs (the blobs with the prefix `q`), and its
   cache keeps 2000 MB of them. The script prints the size of these blobs
   first (`kopia blob stats --prefix=q`). If the size is above 2000 MB,
   Kopia reads some of these blobs again, and the reads are higher. The
   speed limit and the time limit hold in each case.
   Ten minutes after the Job started, do the NAS mount check (rule 16).
   If the Job reaches its time limit: the result is "not finished". That
   is not a finding about the backups. Stop and report (rule 12).
   If Kopia refuses a flag (`unknown long flag`): stop. The flags were
   read in the source of 0.17.0. The image is a build of the commit of
   2024-04-13, three commits before that tag. The three commits change
   only versions of dependencies (checked 2026-12-07, see "Sources").
   If Kopia reports an invalid password: the value in mise is not the
   repository password. Stop.
   If the connect fails on the read-only mount: stop and report. Do not mount
   read-write.

8. **Agent.** Scratch restores. Do this for `gtd/radicale-data` (claim of
   1Gi), `media/prowlarr-config` (2Gi) and `smarthome/hass-config` (20Gi),
   one at a time.
   1. Create the claim `rt-<pvc>`. Check rule 3.
   2. Create the Job `rt-restore-<pvc>`. It is the Job of step 7 with two
      changes. Mount the claim read-write at `/data/<namespace>/<pvc>`.
      Replace the end of the script, from the line
      `kopia snapshot list --all`, with:

      ```sh
      kopia snapshot list /data/<namespace>/<pvc>
      kopia restore --snapshot-time latest --no-ignore-permission-errors /data/<namespace>/<pvc>
      cd /data/<namespace>/<pvc>
      find . -type f | wc -l
      find . -type f -printf '%T+ %p\n' | sort | tail -n 1
      find . -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum
      ```

      This is the production restore command without the `rm -rf`, and with
      a flag that makes an owner or mode error a failure. With one path,
      Kopia uses the path as the source and as the target (Kopia source).
      Expected: the Job completes. The file count is the `files:` number of
      the newest snapshot line (the directory `lost+found` can add one
      difference). The next line is the newest file: for prowlarr and Home
      Assistant it is not older than 24 hours before the snapshot time (a
      snapshot of old data passes each other check). The last line is the
      checksum of the tree.
      If the restore fails only on owner or mode errors: report it, then
      run the Job again without the flag.
   3. For prowlarr and Home Assistant: create the Job `rt-sqlite-<pvc>`.
      Image: `docker.io/library/python:3-alpine` with its digest. Same
      node, same resource limits, no NFS volume, no secret. It mounts the
      claim at `/data` and runs:

      ```python
      import pathlib, sqlite3, sys
      bad = 0
      for path in sorted(pathlib.Path("/data").rglob("*.db")):
          with open(path, "rb") as handle:
              if handle.read(16) != b"SQLite format 3\x00":
                  print(path, "not an SQLite file, not checked")
                  continue
          try:
              con = sqlite3.connect(path)
              result = con.execute("PRAGMA integrity_check").fetchone()[0]
              con.close()
          except sqlite3.Error as exc:
              result = f"error: {exc}"
          print(path, result)
          bad += result != "ok"
      sys.exit(1 if bad else 0)
      ```

      The script opens each file read-write, so SQLite replays its journal
      as the app does at start. Pass: each SQLite file gives `ok`, and the
      list holds the main database of the app (expected names:
      `prowlarr.db`, `home-assistant_v2.db`). If a name is not in the list,
      report it and continue.
   4. Delete the Jobs and the claim. Expected: the Longhorn volume of the
      claim goes away.

9. **Agent.** Close stage B.
   - Write the results of steps 7 and 8 into the results table.
   - Check that no pod runs in `restore-test`. Delete the claim `rt-work`.
     Keep the namespace for stage C.
   - Record the free space of the system disk of the test node. Compare it
     with step 6.
   - Compare the cluster with the baseline of step 6. Report each
     difference outside `restore-test`.
   - Do the NAS mount check (rule 16). Expected: 0 for each pod.
   - On the next day after 06:30 UTC: the snapshot jobs and the sync job
     completed. Read the logs of the snapshot jobs that ran on the test
     node, and the log of the sync job: a completed Job can hide a failure
     (F6). Expected: no error, and no line with `read-only file system`.
     Search with capital and small letters as equal: Kopia prints this
     text with a small `r`. Then do the NAS mount check one more time.

### Stage C: restore from B2

10. **User.** Make the read-only key for the Kopia bucket, and its secret.
    Warning: the B2 console shows the value of a new key one time only. Do
    not write the value into a file. Keep the page open until sub-step 4
    is done.
    1. In the B2 console, open Application Keys and add a key:
       - Name of Key: `restore-test-kopia`
       - Allow access to Bucket(s): `backup-buvis-home-kopia`
       - Type of Access: Read Only
       - Allow List All Bucket Names: on (S3 clients need it to find the
         bucket)
       - Duration (seconds): 1209600 (14 days, so that a forgotten key
         expires)

       Expected: the page shows the `keyID` and the `applicationKey`.
    2. In a terminal, go to `cluster-home/`. Run
       `kubectl -n restore-test create secret generic rt-b2-kopia --from-env-file=/dev/stdin`.
       The command reads from the terminal, so the key does not go into
       the shell history. It shows no prompt.
    3. Paste these two lines with the values from the page. Use no quotes
       and no spaces: kubectl takes each character as part of the value.
       Press Enter after the second line, then Ctrl-D.

       ```text
       AWS_ACCESS_KEY_ID=<keyID>
       AWS_SECRET_ACCESS_KEY=<applicationKey>
       ```

       Expected: `secret/rt-b2-kopia created`.
    4. Run `kubectl -n restore-test describe secret rt-b2-kopia`. The
       command does not show the values. Expected: the two names with
       their sizes, usually 25 bytes for the key ID and 31 bytes for the
       application key. If a size is not the length of the value on the
       page, run `kubectl -n restore-test delete secret rt-b2-kopia` and
       do sub-steps 2 to 4 again.
    5. In the key list of the console, read the capabilities of the new
       key. Expected: no capability with `write`, `delete` or `bypass` in
       its name. If there is one, delete the key in the console and stop.

11. **User.** Make the read-only key for the Postgres bucket, and its
    secret. This is step 10 with the names of the Postgres bucket.
    Warning: the B2 console shows the value of a new key one time only. Do
    not write the value into a file. Keep the page open until sub-step 4
    is done.
    1. In the B2 console, open Application Keys and add a key:
       - Name of Key: `restore-test-cnpg`
       - Allow access to Bucket(s): `backup-buvis-home-cnpg`
       - Type of Access: Read Only
       - Allow List All Bucket Names: on
       - Duration (seconds): 1209600

       Expected: the page shows the `keyID` and the `applicationKey`.
    2. In a terminal, go to `cluster-home/`. Run
       `kubectl -n restore-test create secret generic rt-b2-cnpg --from-env-file=/dev/stdin`.
       The command shows no prompt.
    3. Paste these two lines with the values from the page. Use no quotes
       and no spaces. Press Enter after the second line, then Ctrl-D.

       ```text
       AWS_ACCESS_KEY_ID=<keyID>
       AWS_SECRET_ACCESS_KEY=<applicationKey>
       ```

       Expected: `secret/rt-b2-cnpg created`.
    4. Run `kubectl -n restore-test describe secret rt-b2-cnpg`. Expected:
       the two names with their sizes, as in step 10. If a size is not
       the length of the value on the page, run
       `kubectl -n restore-test delete secret rt-b2-cnpg` and do sub-steps
       2 to 4 again.
    5. In the key list of the console, read the capabilities of the new
       key. Expected: no capability with `write`, `delete` or `bypass` in
       its name. If there is one, delete the key in the console and stop.

12. **User.** In the B2 console, read these values and write them into the
    results table:
    - The total size and the encryption setting of both buckets. The
      lifecycle setting is known: both buckets keep all versions (user,
      2026-12-05). The size of `backup-buvis-home-kopia` above 52.9 GB is
      the volume of the hidden old versions.
    - Caps & Alerts: each daily cap that the page shows. A cap is an
      amount of dollars for each day, or `No Cap`.

    If a cap for downloads, for Class B or for Class C is below 5 dollars:
    stop. The Backblaze pages do not say what a reached cap does. The plan
    takes the worst case: B2 then refuses the calls of that class for every
    key until 00:00 UTC, and the WAL archive and the nightly sync stop.
    Then do this, before the agent continues:
    1. Write the old value of the cap into the results table.
    2. On the page `Caps & Alerts`, click `Edit Caps`. Set the cap to 5
       dollars. Click `Update Caps`. The change can take 10 minutes.

    Step 26 sets the old value again. The agent does not make a test
    smaller to stay below a cap. A day of tests cannot cost 5 dollars. At
    the speed limit, the Kopia Jobs download 264 GB at most in the 14
    hours of rule 8, and the Postgres copies 60 GB at most (three volumes
    of 20Gi). B2 charges 0.01 dollars for each GB at most, and no price
    for Class B and Class C calls (pricing pages, 2026-12-06).

13. **Agent.** Kopia bucket, read-only. Create the claim `rt-work` again
    (step 7). Use the Job of step 7 with these changes: name
    `rt-b2-verify`, no NFS volume, no mount check, the directories
    `/work/b2/...` in the two `KOPIA_` variables that hold a path in
    `/work`, the two keys from secret `rt-b2-kopia` as environment
    variables, and this script:

    ```sh
    set -euo pipefail
    mkdir -p /work/b2
    trap 'kopia repository disconnect || true' EXIT
    kopia repository connect s3 --bucket=backup-buvis-home-kopia \
      --endpoint=s3.us-west-000.backblazeb2.com --readonly \
      --override-hostname=cluster --override-username=root \
      --max-download-speed=5242880 \
      --content-cache-size-mb=500 --content-cache-size-limit-mb=1000 \
      --metadata-cache-size-mb=500 --metadata-cache-size-limit-mb=2000
    [[ $(kopia repository status) =~ Read-only:[[:space:]]+true ]]
    kopia snapshot list --all
    rc=0
    kopia snapshot verify --file-parallelism=2 --max-errors=100 || rc=1
    kopia content verify --include-deleted --download-percent=10 || rc=1
    exit $rc
    ```

    The script does not print the status, because the status shows the key
    ID. The config file holds the B2 key; it is on the memory volume
    (rule 6). The speed limit is 5 MiB for each second, so that the
    download does not take the internet link of the house.
    `snapshot verify` does the same check as in step 7. `content verify`
    checks that each chunk of the index has its blob in the bucket, and
    that the blob is long enough. It finds a blob that the sync did not
    copy. It also downloads a sample, each chunk with a probability of
    0.1, and decrypts it. That is 10 percent of the `Total Packed` value
    of the preflight: about 5 GB, about 20 minutes at the speed limit.
    Here `content verify` has its default of 16 readers: they read from
    B2, not from the NAS, and the speed limit holds. The condition of
    step 7 for the directory data holds here too: if these blobs are
    above 2000 MB, Kopia downloads some of them again.
    If the connect fails on the location of the bucket: add
    `--region=us-west-000`, run the Job again and report it (rule 12 names
    this second run).
    If the Job reaches its time limit: the result is "not finished". Stop
    and report (rule 12).
    On the same day, run the Job of step 7 again as `rt-nas-list`, with a
    script that ends after the line `kopia snapshot list --all`. The NAS
    repository gets new snapshots at 03:00 UTC and B2 gets them at 04:00
    UTC. Outside the backup window the two lists must be equal.
    Expected: the two snapshot lists are equal. No line has `errors:` or
    `incomplete:`. Both verify commands end with no error.
    The tests do not read 100 percent of the bucket (resolved question
    12).

14. **Agent.** Restore `gtd/radicale-data` from B2 to the claim
    `rt-radicale-b2` (step 8 with the connect command of step 13). Delete
    the claim. On the same day, restore it again from the NAS to the claim
    `rt-radicale-nas`. Delete the claim. Pass: the two checksum lines are
    equal.

15. **Agent.** Postgres recovery. Create the ObjectStore, then the Cluster.
    Take `imageName` from
    `operations/storage/cnpg/databases/buvis-pg-cluster.yaml`.

    ```yaml
    apiVersion: barmancloud.cnpg.io/v1
    kind: ObjectStore
    metadata:
      name: rt-pg-source
      namespace: restore-test
    spec:
      configuration:
        destinationPath: "s3://backup-buvis-home-cnpg"
        endpointURL: "https://s3.us-west-000.backblazeb2.com"
        s3Credentials:
          accessKeyId:
            name: rt-b2-cnpg
            key: AWS_ACCESS_KEY_ID
          secretAccessKey:
            name: rt-b2-cnpg
            key: AWS_SECRET_ACCESS_KEY
        wal:
          compression: gzip
        data:
          compression: gzip
      instanceSidecarConfiguration:
        resources:
          requests:
            cpu: 100m
            memory: 256Mi
          limits:
            memory: 2Gi
            ephemeral-storage: 1Gi
    ---
    apiVersion: postgresql.cnpg.io/v1
    kind: Cluster
    metadata:
      name: rt-pg
      namespace: restore-test
    spec:
      instances: 1
      enablePDB: false
      imageName: <same image as buvis-pg-cluster>
      affinity:
        nodeSelector:
          kubernetes.io/hostname: <test node>
      resources:
        requests:
          cpu: 250m
          memory: 512Mi
        limits:
          memory: 2Gi
          ephemeral-storage: 1Gi
      storage:
        size: 20Gi
        storageClass: longhorn
      bootstrap:
        recovery:
          source: origin
      externalClusters:
        - name: origin
          plugin:
            name: barman-cloud.cloudnative-pg.io
            parameters:
              barmanObjectName: rt-pg-source
              serverName: buvis-pg-cluster
    ```

    Before the create: the time is before 15:00 UTC (rule 8), and the test
    node still has 8 GB free. The node pulls the Postgres image and the
    sidecar image.
    The recovery uses the deployed sidecar 0.6.0. That sidecar prints the
    B2 key into its own log (F19). Obey rule 10: read only the container
    `full-recovery`.
    While the recovery Job `rt-pg-1-full-recovery` runs, save the log of
    its container `full-recovery` to `docs/dev/tmp/restore-test/`
    (`kubectl logs -f` with `-c full-recovery`). The operator deletes the
    Job when it is complete.
    Expected: the cluster becomes healthy. The operator can restart the pod
    `rt-pg-1` one time, to remove the sidecar. Wait until the cluster is
    healthy again.
    If Pod Security refuses a pod, or if the recovery fails: keep the saved
    log and delete `rt-pg`. Wait until its pods and the claim `rt-pg-1`
    are gone. Do not change the production ObjectStore, the production
    cluster or the plugin. Then:
    - A refused key, an image that the node cannot pull, or a Pod Security
      refusal is a fault of the test, not of the backups. Stop and report.
      If the saved log and the events of the namespace do not show the
      cause, do the same: stop and report.
    - Each other failure is a finding: the deployed plugin cannot restore.
      Do one more run, to learn if the backups are good. Create `rt-pg`
      again with one more line in the `parameters` of the external
      cluster:
      `sidecarImage: ghcr.io/cloudnative-pg/plugin-barman-cloud-sidecar:v0.16.0`.
      That is the sidecar of the operator's version. The plugin has this
      parameter for tests (`internal/cnpgi/operator/config/config.go` of
      0.16.0). Rules 8 and 10 stay in force. If the copy of the second run
      is healthy, steps 16 and 17 use it, with the same parameter. If it
      fails too: stop. Write the result of each run into the results
      table. In both cases the fix of F19 becomes the first task of the
      PRD.

16. **Agent.** Check the copy, then delete it on the same day. Use read-only
    `psql` queries through `kubectl exec` in the pod of `rt-pg`, as the
    service account. Print counts and times only.
    - The end of the recovery. Postgres ends a recovery with no error when
      a WAL file does not come, for example on a B2 error. A healthy
      cluster is thus no proof. The saved log of step 15 has the Postgres
      lines `redo done at` and
      `last completed transaction was at log time <T>`. Pass: T is not
      older than 60 minutes before the recovery started (`archive_timeout`
      is 30 minutes). Write both lines into the results. If the log does
      not have these lines, report it and continue with the row check
      below.
    - The databases authentik, windmill and linkace exist.
    - The table count for each database. On 2026-12-05 production had
      authentik 244, windmill 147, linkace 23. A difference can come from an
      app update: report it and continue.
    - The newest row of one busy table (for example the authentik events).
      Pass: it is not older than 60 minutes before the recovery started.

    Then delete `rt-pg`. Wait until its pod and the claim `rt-pg-1` are
    gone. Then delete `rt-pg-source`. Expected: the Longhorn volume of the
    claim goes away.

17. **Agent.** Point-in-time recovery. Do this step only after step 16
    passed. Create `rt-pg-source` and `rt-pg` again before 15:00 UTC, with
    `recoveryTarget.targetTime` three days back. If it is later than 15:00
    UTC, do the step on the next test day (rule 15). Give the time in UTC
    in this form: `2026-12-03T12:00:00Z`. Save the log as in step 15.
    Pass: the newest row is at or before that time. If the saved log has
    the line `last completed transaction was at log time <T>`, T is at or
    before that time too. Delete both objects on the same day, in the
    order of step 16.

18. **Agent.** Close stage C.
    - Write the results of steps 13 to 17 into the results table: commands
      that worked, durations, sizes, deviations.
    - Check that no pod runs in `restore-test`. Delete the claim `rt-work`.
    - Record the free space of the system disk of the test node.
    - Compare the cluster with the baseline of step 6. Report each
      difference outside `restore-test`.
    - Do the NAS mount check (rule 16). Expected: 0 for each pod.
    - On the next day after 06:30 UTC: the snapshot jobs, the sync job and
      the Postgres base backup completed, and `buvis-pg-cluster` still
      archives WAL (condition `ContinuousArchiving`). Read the logs of the
      snapshot jobs that ran on the test node, and the log of the sync
      job, as in step 9. Then do the NAS mount check one more time.

### Stage D: not in this plan

The in-place drill with `buvisctl restore` moved to the PRD of step 27
(decision D4, user, 2026-12-05). The numbers 19 to 23 are not used.

### Stage E: close

24. **Agent.** Delete what is left in `restore-test`, as the service
    account: the Postgres copy, then its ObjectStore, the Jobs, the claims.
    Expected:
    `kubectl -n restore-test get pods,pvc,jobs,clusters.postgresql.cnpg.io,objectstores.barmancloud.cnpg.io`
    shows nothing, and `kubectl get pv` shows no volume of a claim in
    `restore-test`.

25. **User.** Delete the namespace.
    1. Go to `cluster-home/`.
    2. Run `kubectl get namespace restore-test`. Expected: a header line,
       then one line with `restore-test` and `Active`. If the namespace
       is not found, kubectl points at another cluster: stop.
    3. If the next command does not return in 5 minutes, stop it with
       Ctrl-C and tell the agent. Do not remove a finalizer. Run
       `kubectl delete namespace restore-test`. Expected:
       `namespace "restore-test" deleted`.

    The agent then checks: no PersistentVolume of that namespace stays,
    Longhorn shows no leftover volume and no orphan, and the cluster is
    equal to the baseline of step 6.

26. **User.** Remove the access to B2.
    1. Warning: the production backups use the other keys in the key list.
       In the B2 console, delete only the two keys `restore-test-kopia` and
       `restore-test-cnpg`. Do not keep them: step 25 deleted the only
       copies of their values, and a key that stays can read the Postgres
       backups (F17, F19).
    2. If you changed a cap in step 12, set the old value again (page
       `Caps & Alerts`, `Edit Caps`, `Update Caps`). The old value is in
       the results table.

    The agent then checks the production backups. After 40 minutes:
    `buvis-pg-cluster` has the condition `ContinuousArchiving`, and its
    last archived WAL is newer than the delete of the keys. On the next
    day: the log of the sync job has no error.

27. **Agent.** Do actions 6 to 9 of "Planned actions", in this order.
    1. Write the first version of the runbook from the commands that
       worked, at the place of decision D2. It has the warning of F19 (the
       B2 key in the sidecar log) until task 3 of the PRD is done.
    2. Create the PRD with `/create-prd` from the findings, the decisions
       and the results table. Its tasks and their order are in "Tasks of
       the PRD".
    3. Create the hygiene PRD with `/create-prd` from items 25 to 27 of
       `docs/dev/project-management/notes/follow-ups-2026-11-29.md`.
    4. Remove this plan file and `docs/dev/tmp/restore-test/`.

## Results

| Step | Date | Result | Duration | Notes |
|---|---|---|---|---|
| 1 custody | 2026-12-05 | Pass | | SOPS key: yes. Kopia password: yes. B2 login: yes. Answer of the user, not tested. |
| 6 preflight, test node | | | | |
| 7 NAS verify | | | | |
| 8 scratch restores | | | | |
| 9 backups after stage B | | | | |
| 12 bucket settings and caps | | | | |
| 13 B2 verify | | | | |
| 14 B2 restore | | | | |
| 15-16 Postgres recovery | | | | |
| 17 Postgres point in time | | | | |
| 18 backups after stage C | | | | |
| 26 backups after the key delete | | | | |

## Findings to fix (input for a PRD)

Found by reading. Nothing is fixed. F1 to F14 are in order of risk. F15 to
F18 came later (2026-12-05); F15 and F16 are high. F19 came from the review
of 2026-12-06; it is high. Each finding has one fix. "Tasks of the PRD"
gives the task of each fix. The fixes of F2, F10, F12 and F17 have parts
in two tasks.

- [ ] F1. **`buvisctl restore` can empty a volume and not restore it.** The
      job script has no `set -e`, so `rm -rf` runs after a failed repository
      connect (`buvisctl/commands/restore/restore-job-template.j2:24-25`).
      The password comes from the shell with an empty default
      (`restore.py:35`). Outside `cluster-home/` it is empty, and Kopia then
      exits 1. After a failed job the tool still starts the app
      (`restore.py:45-57`). A restore that fails in the middle reports
      success. `bin/restore-pvcs` runs this tool for each of the 19 labelled
      volumes, with no question before the first delete. Fix: fail fast,
      check that the snapshot exists before the delete, stop when the job
      fails. Acceptance test of the fix (decision D4): an in-place drill on
      `media/jellyseerr-config` (512Mi, low value). Take a Longhorn snapshot
      of the volume first. Check that `KOPIA_PASSWORD` is set. Run
      `buvisctl restore jellyseerr-config -n media`. Check the app and its
      data. If the data is wrong, revert the volume to the Longhorn
      snapshot.
- [ ] F2. **The Kopia server has no authentication.** It runs with
      `--insecure --without-password` on `0.0.0.0:80` and has a LoadBalancer
      IP (`operations/storage/kopia/helmrelease.yaml:72-89`). Kopia's text
      for this mode: "exposes full repository and control API to the network
      without authentication". Kopia refuses it from 0.23.0. The authentik
      login covers only the ingress. No NetworkPolicy exists. Nothing in git
      uses the LoadBalancer IP. On 2026-12-05 `kopia.buvis.net` resolved to
      Cloudflare proxy addresses, so on that path the authentik login is the
      only gate. Fix: remove the LoadBalancer address (one revert restores
      it), and add a NetworkPolicy that admits only the ingress controller.
      No backup job uses the server: each one connects to the repository
      path on the NAS. The server gets authentication with the upgrade of
      F5, because Kopia 0.23 refuses the present flags.
- [ ] F3. **Maintenance has more than one runner.** All clients connect as
      `root@cluster`, the maintenance owner. Kopia's maintenance lock is a
      local file for each client. The UI server runs quick maintenance each
      hour (its log, 2026-12-05) and the daily full run (inferred from the
      run history). The `kopia-maintenance` CronJob runs `--full` every
      third day. Both full runs start within seconds of 06:00 UTC. Kopia
      needs one runner "for correctness reasons". No damage is known. Fix:
      one owner identity that only the CronJob uses.
- [ ] F4. **Nothing verifies the repository.** Kopia docs: verify 100
      percent monthly or 1 percent daily. Step 7 is the first verification.
      Fix: one CronJob each month. It runs the two verify commands of
      step 7 on the NAS repository (each snapshot, and each stored chunk
      one time) and those of step 13 on B2 (each blob, and 10 percent of
      the chunks). A failure fails the Job and sends an ntfy message, as
      the radio watchdog does. Decision D9 gives the reason for these
      commands.
- [ ] F5. **The Kopia build is from 2024-04-12.** Renovate cannot update it:
      the tag is a date and `.github/renovate/allowedVersions.json` permits
      only `<999`. Latest is 0.23.1 (2026-06-16), which fixes a race that
      can lose data (not confirmed that the 2024 build is affected). Upgrade
      traps: the F2 flags are refused from 0.23.0, and LZ4 support is gone
      (the policy here is zstd). Run step 7 before and after an upgrade.
      Fix: upgrade to the newest release, with an image tag that the
      Renovate rule permits, so that Renovate sees the next releases.
- [ ] F6. **Backup scripts hide failures.** No `set -e`. The exit code comes
      from `kopia repo disconnect`. A failed snapshot or a failed B2 sync
      ends as a completed Job. In the snapshot script, thaw the file system
      in a `trap`, or a failed snapshot leaves the app volume frozen. Fix:
      `set -euo pipefail` in each backup script, the exit code of the
      backup command as the exit code of the Job, and the thaw in a `trap`.
- [ ] F7. **Postgres cannot restore from git.** `buvis-pg-cluster.yaml` has
      no `bootstrap.recovery`. A recovered cluster needs a new `serverName`
      to archive ("Expected empty archive"). Step 15 gives the manifest.
      Notes for the runbook, from the review (not tested): never set the
      annotation `cnpg.io/skipEmptyWalArchiveCheck` on a cluster that
      archives with the old `serverName`, because it then writes a new
      timeline into the production archive. Check the end of a recovery as
      in step 16. Give a `targetTime` in UTC with `Z`. Fix: the runbook
      holds the manifest of step 15 and these notes (decision D2). The
      manifest of the live cluster does not change.
- [ ] F8. **Postgres has one backup and 7 days of history.**
      `retentionPolicy: "7d"` also deletes the weekly and monthly backups.
      Fix: decision D1 (30 days, and a nightly logical dump to a volume
      that Kopia snapshots).
- [ ] F9. **No runbook or tool for B2 to volume.** Two ways exist: connect
      Kopia to the bucket (step 13), or sync the bucket back to a new NAS
      path and use `buvisctl restore`. Fix: the runbook gives both ways. The
      first is the way for one volume, with the Job of step 14; the tests
      prove it. The second is the way after a loss of the NAS: it builds
      the NAS repository again with the same repository ID, and the tools
      then work with no change. The runbook marks it as not tested. No
      change of a tool.
- [ ] F10. **B2 is a mirror with `--delete`.** Damage in the NAS repository
      reaches B2 at the next sync. Both buckets keep all versions (user,
      2026-12-05), so a delete or an overwrite only hides the old file. That
      is a safety net, with two costs. One: no procedure exists to get
      hidden versions back; Kopia and barman read only the visible files.
      Two: the storage grows without limit, also for the Postgres backups
      that the 7-day window removes. A re-created NAS repository has a new
      ID and Kopia then refuses to sync, but F6 hides that refusal. Fix:
      decision D8 (a hidden version stays for 90 days), and the procedure
      to get a hidden version back in the runbook.
- [ ] F11. **Secrets are plain values in job specs** (Kopia password, B2
      key). Use `secretKeyRef`, as done for the VPN keys.
- [ ] F12. **Recovery order trap.** After a NAS loss the first snapshot job
      creates a new empty repository. After a rebuild, "latest" is the empty
      volume. A runbook must suspend the snapshot and sync CronJobs first and
      restore by snapshot ID. Fix: that order in the runbook, and an option
      of `buvisctl restore` for a named snapshot (with the fix of F1).
- [ ] F13. **Small defects in the restore tool.** The job manifest with the
      plain password is written to the current directory and stays there if
      the tool stops early (`restore.py:93-95`, `146`). The manual-stop path
      fails on `self.stopped_apps` (`restore.py:105`, `129`). The namespace
      default is `default`, not an error. `bin/restore-pvcs` runs the tool
      in a `while read` loop, so the tool's question about a manual stop
      reads the list of volumes as its answer (`console.py:36`,
      `bin/restore-pvcs:6-11`). Fix: repair the four defects together with
      F1.
- [ ] F14. **Sync log noise.** Kopia cache directories are inside the
      repository path. The sync lists their files as blobs and skips them
      ("ignoring BLOB not found: cache..."). The counts in the log are too
      high. Move the caches out of the repository path.
- [ ] F15. **One control plane node, and no etcd backup.** `buvis-master`
      is the only control plane node. That is a decision
      (`src/cluster/high-availability.md` in buvis/docs). No etcd backup
      exists, and Proxmox does not back up the VM (user, 2026-12-05). The
      volume data is on the data disks of the workers. Longhorn keeps its
      index of that data in etcd.
      - Control plane VM lost, workers intact: the data stays on the disks,
        but without etcd Longhorn cannot use it. The recovery is a rebuild
        from git and a restore of all volumes (up to 24 hours lost) and of
        Postgres. With a recent etcd snapshot,
        `talosctl bootstrap --recover-from` brings the cluster and the
        volumes back with current data.
      - House lost: an etcd snapshot does not help. Git holds the cluster
        state.

      Fix: see decision D6. The recovery also needs the control plane
      machine config (`generated-config/controlplane.yaml`, which is only on
      the workstation): Talos needs the same secret material so that the
      workers join the recovered control plane. Test the recovery in a
      throwaway Talos cluster. Limit from the Longhorn documentation: copies
      that Longhorn rebuilt after the snapshot need manual work, so the
      snapshot must be recent. Not tested here.
- [ ] F16. **The published rebuild procedure has gaps.**
      `src/cluster/recreate.md` in buvis/docs has four parts: backup
      (`backup-pvcs`), destroy, bootstrap, restore (`recreate-backup-jobs`,
      `restore-pvcs`), then `trigger-outpost-creation`. The four scripts are
      in `bin/` of this repo. The gaps: the page lists app backups for
      baikal (replaced by radicale) and linkace (now in Postgres). It has no
      Postgres recovery and no B2 path. It assumes a fresh backup and a live
      NAS. Its restore step has the defects F1, F12 and F13. Fix: repair
      the page and add the disaster branch (decisions D2 and D3, task 13
      of the PRD).
- [ ] F17. **Postgres backups have no encryption setting.** The ObjectStore
      sets no `encryption`, so the protection is the B2 access control and
      the bucket default. The Kopia backups are encrypted with the
      repository password. Check the bucket encryption setting in step 12.
      Fix: if the bucket has no default encryption, the user turns it on
      in the B2 console (it acts on new files only). The plugin can only
      ask B2 for encryption on the server (`AES256`, `aws:kms`), so a B2
      read key still reads the Postgres backups. The runbook says so. The
      nightly dump of decision D1 goes through Kopia, which encrypts it
      with the repository password.
- [ ] F18. **12 of 25 Longhorn volumes have all copies on one Proxmox
      host.** The control plane and workers 01 to 03 are on higgs. Workers
      04 to 07 are on feynman. In git the default is two copies of a
      volume; `hass-config` and the Postgres volumes ask for three. No
      node has a
      zone label, so Longhorn cannot spread the copies over the two hosts
      (measured 2026-12-05; before a cleanup on that day the count was 14
      of 27). A loss of higgs loses these 12 volumes and the control plane.
      Among them are `hass-config`, `radicale-data`, `lidarr-config` and the
      volume of the Postgres primary. A loss of feynman loses no volume.
      Fix: label each node with its host as zone, so that Longhorn keeps a
      copy on each host. feynman has the room for one copy of each of the
      12, except `tdarr-cache` (100Gi, a cache). Existing copies do not
      move by themselves (`replica-auto-balance` is off): the PRD must move
      them one volume at a time.
- [ ] F19. **The barman plugin runs two versions, and the old sidecar
      prints the B2 key.** The plugin operator is 0.16.0. The sidecar in
      each Postgres pod is 0.6.0 (live, 2026-12-06). The CRD and the RBAC
      rules are from 0.6.0 too
      (`operations/storage/cnpg-plugin-barman-cloud/README.md`). Cause: the
      sidecar image is a base64 value in a Secret of `manifest.yaml`
      (`SIDECAR_IMAGE`), so Renovate updated only the Deployment image.
      Upstream: "Running a sidecar whose version differs from the
      operator's is not recommended." The WAL archive, the base backups and
      the retention run on 0.6.0 code. The restore code of 0.6.0 writes its
      environment, with the B2 key, into the sidecar log
      (`internal/cnpgi/restore/restore.go:141`; upstream removed that in
      0.10.0). A real recovery prints the production key in the same way.
      It is not known if a recovery works with this mix: step 15 tests it.
      Fix: one version for the operator, the sidecar, the CRD and the RBAC
      rules. The change restarts the three Postgres pods. Time of the fix:
      decision D7. Until then: after a recovery, do not keep or share the
      log of the container `plugin-barman-cloud` of the recovery Job. If
      a real recovery is necessary before the fix, change the B2 key of
      the Postgres bucket after it.

## Out of scope

- A full rebuild rehearsal. See decision D3. Hazard of each rehearsal next
  to production: a second cluster on the same git takes the same service
  IPs, writes snapshots of empty volumes into the live Kopia repository and
  points Postgres at the live archive.
- Backup of the NAS shares.

## Sources

- Kopia source, tag v0.17.0: `cli/command_repository_sync.go`,
  `cli/command_restore.go`, `cli/command_repository_connect.go`,
  `cli/command_repository_status.go`, `cli/storage_providers.go`,
  `cli/app.go`, `cli/password.go`, `cli/command_snapshot_verify.go`,
  `repo/open.go`, `repo/blob/readonly/readonly_storage.go`,
  `repo/maintenance/maintenance_run.go`, `repo/blob/sharded/sharded.go`
- Linux stable source, tag v6.18.34 (the running kernel):
  `fs/nfs/internal.h` (`NFS_SB_MASK` holds `SB_RDONLY`), `fs/nfs/super.c`
  (`nfs_compare_mount_options`, `nfs_get_tree_common`). An earlier version
  of this plan cited mainline v6.18, which has other code (commits
  52cb7f8f1778, 8cd9b785943c and 80c4de6ab44c). The result is the same in
  both: a read-only mount cannot make another mount read-only. Read again
  for the third review. The Talos package set (siderolabs/pkgs, branch
  `release-1.13`, `kernel/build/patches`) has no patch for NFS.
- Kopia source, tag v0.17.0, read for the third review:
  `snapshot/snapshotfs/snapshot_verifier.go`,
  `snapshot/snapshotfs/snapshot_tree_walker.go`,
  `repo/object/object_reader.go`, `repo/content/content_manager.go`,
  `repo/content/content_manager_iterate.go`,
  `repo/content/committed_content_index.go`,
  `repo/content/committed_read_manager.go`,
  `cli/command_content_stats.go`, `cli/storage_providers.go`
- Kopia source, tag v0.17.0, read for the check of the repairs
  (2026-12-07): `cli/command_blob_stats.go`,
  `internal/cache/content_cache.go`,
  `repo/content/committed_read_manager.go` (the cache keeps directory
  data for 24 hours, up to its hard limit), and again
  `cli/command_content_verify.go`, `cli/command_snapshot_verify.go`,
  `snapshot/snapshotfs/snapshot_verifier.go`
- Kopia commits (GitHub API, 2026-12-07): the tag `v0.17.0` is commit
  `89c8eb47` (2024-04-16). The image tag `20240412.0.225911` agrees to the
  second with the time of commit `b55d5b47` (2024-04-13 05:59:11 UTC,
  which is 2024-04-12 22:59:11 at UTC-7). The tag is three commits after
  it (#3801, #3803, #3802). Their file lists hold only `go.mod`, `go.sum`
  and one workflow file, so no source file of Kopia changed.
- Go source 1.27.4, `syscall/zerrors_linux_amd64.go`: the text of the
  error `EROFS` is `read-only file system`, with a small `r`.
- Kopia source, tag v0.17.0, read for the review: `cli/command_cache_set.go`,
  `cli/command_content_verify.go`, `cli/command_repository_disconnect.go`,
  `cli/command_snapshot_list.go`, `repo/connect.go`,
  `internal/logfile/logfile.go`, `internal/cache/persistent_lru_cache.go`
- barman plugin source, tags v0.6.0 and v0.16.0:
  `internal/cnpgi/restore/restore.go`,
  `internal/cnpgi/operator/lifecycle_resources.go`,
  `internal/cnpgi/operator/config/config.go`, `CHANGELOG.md`
- CloudNativePG source, tag v1.30.2: `pkg/management/postgres/restore.go`,
  `pkg/specs/jobs.go`
- <https://www.backblaze.com/docs/cloud-storage-data-caps-and-alerts>
- <https://www.backblaze.com/docs/cloud-storage-application-key-capabilities>
- <https://kubernetes.io/docs/concepts/security/pod-security-standards/>
- <https://kopia.io/docs/advanced/maintenance/>
- <https://kopia.io/docs/advanced/consistency/>
- <https://kopia.io/docs/reference/command-line/common/server-start/>
- <https://github.com/kopia/kopia/releases>
- <https://cloudnative-pg.io/plugin-barman-cloud/docs/usage/>
- <https://cloudnative-pg.io/plugin-barman-cloud/docs/retention/>
- <https://cloudnative-pg.io/docs/1.30/recovery>
- <https://www.backblaze.com/cloud-storage/pricing>
- <https://www.backblaze.com/docs/cloud-storage-lifecycle-rules>
- <https://www.backblaze.com/docs/cloud-storage-s3-compatible-app-keys>
- buvis/docs (docs.buvis.net): `src/cluster/recreate.md`,
  `src/cluster/high-availability.md`
- <https://docs.siderolabs.com/talos/v1.13/build-and-extend-talos/cluster-operations-and-maintenance/disaster-recovery.md>
- <https://documentation.suse.com/cloudnative/storage/latest/en/snapshots-backups/restore-cluster-rancher-snapshot.html>
- <https://longhorn.io/kb/restoring-data-from-an-orphaned-replica-directory/>

## Decisions

The user decided D1 to D6 in a walk-through: D4 on 2026-12-05, the others
on 2026-12-06. Each time the user took the recommended option. Each
decision is reversible. Only D4 changed a step of the tests.

D7 to D10 are decisions of the agent (D7 to D9 on 2026-12-06, D10 on
2026-12-07). The user gave the instruction to leave no decision open, and
each one is reversible until its step runs. The user can overrule each
one.

### D1. Postgres backup history (question 3)

Facts: the recovery window is 7 days. The backup list holds nothing older
than 2026-11-28, so the weekly and monthly schedules add no history. One
mechanism, one location (B2). More history costs less than 1 USD each month
(estimate: a base backup takes 80 seconds; B2 costs 6.95 USD for each TB
and month).

- A. Set the recovery window to 30 days (`retentionPolicy: "30d"`) and
  remove the weekly and monthly schedules. Good: one line, point-in-time
  recovery for 30 days. Bad: still one mechanism and one location. Ugly: one
  expired B2 key or one plugin fault stops all Postgres backups, and no copy
  is on site.
- B. Add a nightly logical dump of each database to a volume with the
  snapshot label. Kopia then keeps it on the NAS and in B2 with its long
  history (6 monthly snapshots). Good: a second, independent mechanism, an
  on-site copy, a restore with plain `pg_restore`. Bad: one more CronJob and
  volume; this path loses up to 24 hours. Ugly: it depends on the Kopia
  tier, which has its own findings (F3 to F6).
- C. A second barman object store on site (an S3 service on the NAS). Good:
  the same tooling, and point-in-time recovery without the internet. Bad:
  needs an S3 service on the NAS; not verified that the plugin archives to
  two stores. Ugly: the same mechanism, so one plugin fault hits both
  copies.
- **D. A and B together. Decided by the user, 2026-12-06.** A is one line.
  B removes the single point of failure. The two cover different faults.
  The work goes into the PRD of step 27.

### D2. Place of the runbook (question 6)

Facts: buvis/clusters has no user documentation. Its README points to
docs.buvis.net. That site is the repo buvis/docs on GitHub Pages, so it
stays readable when the cluster is down. It holds the rebuild procedure
`src/cluster/recreate.md`.

- **A. buvis/docs: a new page `src/cluster/restore.md`, and a repair of
  `recreate.md` (F16). Decided by the user, 2026-12-06.** Good: the
  existing place for procedures, readable in a disaster, one site. Bad: a
  second repo, so a change of a tool and of its page are two commits. Ugly:
  the page can drift from the code again, as `recreate.md` did. The PRD
  must add a check that the commands in the pages exist.
- B. buvis/clusters: `docs/runbooks/restore.md`. Good: next to the manifests
  and the tools, one commit for code and procedure. Bad: starts a second
  place for documentation. Ugly: readers of docs.buvis.net find the old
  procedure first.
- C. README files next to the components (`operations/storage/kopia/`, the
  cnpg plugin README). Good: nearest to the manifest that a step uses. Bad:
  one procedure in several files. Ugly: in a disaster no single page gives
  the order of the steps.

### D3. Full rebuild rehearsal (question 7)

Facts: a procedure for a planned rebuild exists (`recreate.md`: backup,
destroy, bootstrap, restore). Its scripts are in `bin/`. It assumes a fresh
backup and a live NAS, and it has gaps (F16). The cluster runs on two
Proxmox hosts (higgs, feynman). feynman was 3.5 times oversubscribed in
2026-08, so no spare capacity for a second cluster is known. Stages B and C
prove the data path. They do not prove a bootstrap from git with the SOPS
key only.

- **A. No separate rehearsal now. Repair the rebuild procedure on paper:
  compare `recreate.md` with the repo of today and add the disaster branch
  (no fresh backup, NAS lost, B2 only). Use the next planned rebuild as the
  rehearsal. Decided by the user, 2026-12-06.** Good: no hardware and no
  risk; it closes the known gaps (F16, F12) first. Bad: a paper check
  proves no bootstrap and no duration. Ugly: the first real run of the
  repaired procedure is on production.
- B. A rehearsal in VMs on the laptop (Talos in Docker or QEMU) from a
  rehearsal branch that disables the snapshot and sync jobs, the
  LoadBalancer addresses and the Postgres archiving. Restore two or three
  apps and Postgres from B2 only. Good: proves the chain SOPS key, Flux,
  operators, restore, at no cost. Bad: some days of work for the branch;
  storage and network differ from production. Ugly: one isolation mistake
  writes into the live Kopia repository or the live Postgres archive.
- C. A rehearsal on rented cloud VMs for one day. Good: nearest to a lost
  house: new hardware, no NAS, internet only, no route to the home network.
  Bad: cost and time; differences of the cloud. Ugly: the SOPS private key
  and all cluster secrets go onto rented machines, so a rotation of the
  secrets is necessary after the test.
- D. A rehearsal on the Proxmox hosts in an isolated VLAN. Good: the same
  hypervisor and Talos path as production. Bad: no spare CPU is known;
  production slows down. Ugly: an isolation mistake puts duplicate service
  addresses and BGP routes on the live network.

No second look at D3 is planned (2026-12-06). The decision stands: the
next planned rebuild is the rehearsal. Task 13 of the PRD repairs the
procedure before that.

### D4. The in-place drill (stage D)

Facts: stage D is the only stage that deletes live data. `buvisctl restore`
empties the volume of one app and restores it from the last snapshot. The
tool has a defect (F1): when the restore fails, the volume stays empty and
the app starts. The rebuild procedure uses the same tool for all 19 volumes
(`bin/restore-pvcs`).

- **A. Move the drill out of this plan. The PRD that repairs the tool gets
  it as the acceptance test of the F1 fix. Decided by the user,
  2026-12-05.** Good: this plan then cannot change production data. Bad:
  the in-place tool stays unproven until that PRD is done. Ugly: the
  rebuild procedure depends on the same unproven tool for all 19 volumes.
- B. Keep the drill as stage D. It runs only after the F1 fix, on
  `media/jellyseerr-config` (512Mi, low value), with a Longhorn snapshot as
  the rollback. Good: one plan proves all three restore paths. Bad: the plan
  waits for a code fix in the middle. Ugly: the rollback (a revert of a
  Longhorn snapshot) is a manual procedure that nobody tested here.
- C. Do the drill on a dummy app: a small throwaway app with its own volume
  and the snapshot label, one backup, then the drill. Good: the real tool
  runs and no app data is at risk. Bad: it writes a new source into the live
  Kopia repository, so the read-only rule for the backups breaks. Ugly: the
  cleanup is a delete command against the live repository.

### D5. Time of the F1 and F2 fixes

Facts: F1 and F2 are the two highest findings. F1: the restore tool can
empty a volume. F2: the Kopia server has no authentication and has an
address on the LAN, so each device on the LAN can read and delete the
backups. Both are old. The tests do not depend on them. A fix is a change
of production (Flux) or of a tool.

- **A. Tests first. Then one PRD for all findings, with F1 and F2 as its
  first tasks. Decided by the user, 2026-12-06.** Good: each change of the
  backup system then has a proven restore and a verify result to compare
  with (step 7 before and after). One PRD is one review cycle. Bad: F2
  stays open for some days more. Ugly: if the tests slip, the two highest
  findings wait with them.
- B. Fix F2 now, the rest after the tests. Remove the LoadBalancer address
  of the Kopia server (one Flux change, one revert restores it). Good: the
  open door on the LAN closes at once. Bad: a change of production
  immediately before tests that need a quiet baseline. Ugly: a device that
  uses that address outside git stops without a message, and the server
  stays without a password inside the cluster.
- C. Fix F1 and F2 now, in a small PRD before the tests. Good: the two
  highest risks close first, and the drill of D4 becomes possible. Bad: the
  tests wait; the backup tooling changes before a restore is proven. Ugly: a
  regression in the changed restore tool shows only in a drill on live
  data.

### D6. Backup of the control plane (F15)

Facts: one control plane VM. No etcd backup, and Proxmox does not back up
the VM (user, 2026-12-05). If the VM is lost, the volume data stays on the
workers, but Longhorn cannot use it without etcd. The recovery is then a
rebuild and a restore of all volumes.

- **A. A scheduled etcd snapshot. A CronJob runs `talosctl etcd snapshot`
  every few hours and writes the file to a volume that Kopia backs up (NAS
  and B2, encrypted). The control plane machine config is stored with it,
  encrypted. Decided by the user, 2026-12-06.** Good: small (some MB),
  recent, off the VM and off site. Bad: needs a Talos API credential in the
  cluster with the etcd backup role, and one test of
  `talosctl bootstrap --recover-from` in a throwaway cluster. Ugly: the
  snapshot holds each secret of the cluster, so its protection is the Kopia
  password.
- B. A scheduled Proxmox backup of the VM `buvis-master` to the NAS. Good: a
  native function, nothing new in the cluster, and one restore brings back
  etcd, the machine config and the keys. Bad: 34 GB of disk for each
  backup; it stays on site; a restore also brings back an old Talos state.
  Ugly: the image holds each secret of the cluster without encryption on
  the NAS.
- C. A and B together. Good: two independent ways back. Bad: two things to
  maintain and to test. Ugly: two more stores of all cluster secrets.
- D. A manual snapshot before each upgrade, kept on the workstation. Good:
  no new part. Bad: a failure comes without a warning, and Longhorn needs a
  recent snapshot. Ugly: it looks like a backup and is not one.

### D7. Time of the F19 fix

Facts: the plugin operator is 0.16.0 and the sidecar is 0.6.0. The backups
run with this mix: the base backups and the WAL archive completed on each
day that was measured (2026-12-05 and 2026-12-06). It is not known if a
recovery works. A recovery with sidecar 0.6.0 prints
the B2 key into a pod log. In the test that key is a read-only test key,
and step 26 deletes it. The fix restarts the three Postgres pods.

- **A. Tests first, with the deployed sidecar. The fix is task 3 of the
  PRD, after F1 and F2. Steps 15 to 17 run again after the fix, as its
  acceptance test. Decided by the agent, 2026-12-06.** Good: the test shows
  what a disaster of today gives. Production does not change before a
  restore is proven (the reason of decision D5). Bad: the mix stays for
  some days more. Ugly: a real recovery before the fix prints the
  production key into a pod log, and the key must then change.
- B. Fix F19 before the tests. Good: the tests then prove the state of the
  future. Bad: a change of the only Postgres backup and a restart of the
  three Postgres pods, before a restore is proven. It is against decision
  D5. Ugly: if the new sidecar has a fault, the backups stop, and no
  tested restore exists at that time.
- C. Do not change production, and run the test with sidecar 0.16.0
  (plugin parameter `sidecarImage`). Good: no key in a log, no change of
  production. Bad: the test proves a state that production does not have.
  Ugly: a pass hides the question of today: can the deployed plugin
  restore? The parameter is the second run of step 15, not the first.

### D8. Old file versions in B2 (F10)

Facts: both buckets keep all versions (user, 2026-12-05). The sync runs
with `--delete`, and the Postgres retention deletes old backups. In both
cases B2 only hides the file. The hidden versions are the only guard
against damage that the sync copies to B2. They are also the only
Postgres history older than 7 days. They grow without limit (6.95 USD for
each TB and month). No procedure reads them.

- A. Keep all versions, as today. Good: B2 loses nothing. Bad: the cost
  has no limit. Ugly: the store grows, but nobody can say which hidden
  version is good, and nobody tested how to get one back.
- **B. A lifecycle rule on both buckets: B2 deletes a hidden version 90
  days after it was hidden. The user sets it in the B2 console, as task 12
  of the PRD, not before the monthly verify (F4) and the Postgres history
  of decision D1 are in use. Decided by the agent, 2026-12-06.** Good: a
  limit for the cost. 90 days are three verify runs, so damage shows while
  the old versions exist. Bad: the rule deletes for good. About one day
  after the user sets it, each version that was hidden more than 90 days
  before is gone. Ugly: the rule is a console setting outside git, so the
  runbook must record it.
- C. Object Lock on the buckets. Good: it also stops a delete with a
  stolen key, which a lifecycle rule does not. Bad: Kopia and barman then
  get refused deletes; the sync and the retention need new settings, and
  nobody tested them here. Ugly: Object Lock cannot be turned off for a
  bucket, and a wrong time locks data and cost.
- D. Delete a hidden version after one day. Good: the lowest cost. Bad: it
  removes the only guard against damage that the sync copies. Ugly: a
  fault of the NAS repository destroys the copy in B2 in one day.

The decision is reversible until the user sets the rule. The rule itself
is not: the task of the PRD is a hand-off to the user, with the bucket
sizes of step 12 before it.

### D9. How to verify the repository (steps 7 and 13, F4)

Facts: Kopia stores a file as chunks, and it stores each chunk one time.
`kopia snapshot verify --verify-files-percent=100` reads each file of each
snapshot. A file that changed is a new file for it, so it reads the chunks
that did not change again, for each of the about 40 snapshots of a volume
(`snapshot_verifier.go`, `snapshot_tree_walker.go`). Its size is thus a
multiple of the repository size, and the plan cannot give the factor. At
20 MiB for each second, a Job reads 302 GB at most in its 4 hours.

- A. Verify 100 percent of the files, with one Job for each group of
  sources. Good: the kind of verify that the Kopia documentation asks for
  each month (F4). Bad: the size and the time are not known before the run, and a Job can
  reach its time limit with no result. Ugly: many hours of reads through
  the house gateway, and again each month (F4).
- **B. Two commands. `snapshot verify` checks that each chunk of each file
  is in the index and that its blob exists. `content verify --full` reads,
  decrypts and checks each stored chunk one time. Decided by the agent,
  2026-12-06.** Good: each stored byte is read, and the size is the size
  of the repository (53 GB, about one hour). Bad: two commands and two
  results. Ugly: no command puts a file together again from its chunks;
  only the restores of step 8 do that, for three volumes.
- C. Verify 100 percent of the files of the newest snapshot of each volume
  only. Good: it reads what a restore of today reads. Bad: a first Job
  must get the snapshot IDs, so the step needs two Jobs and a script.
  Ugly: it does not read the older snapshots, so damage there stays
  hidden.

For B2 the same two commands run with a sample of 10 percent of the chunks
in place of `--full` (step 13). An earlier version of this plan used
option A in one Job and gave its size as 53 GB. That was wrong (third
review).

### D10. A NAS snapshot before the tests (step 2)

Facts: the tests read the repository through a read-only mount and with
`--readonly`, and their commands write nothing. B2 holds a copy of the
repository and keeps all versions. A snapshot of a NAS share keeps each
block that is deleted or changed after it. In git, the media folders have
the same base path as the repository; it is not known if they are in the
same share. A rollback of a share deletes each newer backup, and the next
sync deletes the same backups in B2 (third review). The agent cannot read
the free space of the NAS.

- **A. No NAS snapshot. Decided by the agent, 2026-12-07.** Good: no work
  on the NAS, no rollback trap, nothing that can fill the NAS, and one
  user step less. Bad: no on-site copy of the repository from before the
  tests. Ugly: if the repository gets damaged in the test days from
  another cause (F3, F5), the way back is the hidden versions in B2, and
  no procedure for that is tested (F10). That is the state of each day
  today.
- B. A snapshot of the repository folder only, and only if the NAS has
  more than 100 GB free. Good: an on-site copy; the snapshot cannot keep
  more than the 53 GB of the repository. Bad: the user must know the
  layout of the NAS, and must delete the snapshot after the tests. Ugly:
  the rollback trap stays.
- C. A snapshot of the share, as in the earlier versions of this plan.
  Good: one action in the NAS console. Bad: if the share holds the media
  folders, each media file that is deleted or encoded again stays on the
  NAS. Ugly: a full NAS stops the nightly backups, and the backup scripts
  hide that (F6).

## Resolved questions

1. **Custody** (step 1): the SOPS PGP private key, the Kopia password and
   the B2 login each exist outside the house (user, 2026-12-05).
2. **Bucket lifecycle**: both buckets keep all versions (user, 2026-12-05).
   See F10. The bucket size stays a measurement of step 12.
3. **Postgres history**: decision D1.
4. **Users of the Kopia LoadBalancer IP** (F2): none found. Git has no
   user. All 26 sources in the repository are cluster paths, so no other
   machine makes backups through the server. The hostname goes through the
   ingress. Default: the fix of F2 removes the LoadBalancer; one revert
   restores it.
5. **App for the in-place drill**: `media/jellyseerr-config` (512Mi,
   232 MB used, low value). The drill moved to the PRD (decision D4).
6. **Place of the runbook**: decision D2.
7. **Full rebuild rehearsal**: decision D3.
8. **Backup of the control plane state** (F15): none. No etcd backup
   exists, and Proxmox does not back up VMs (user, 2026-12-05). The fix is
   decision D6; it does not change a test step.
9. **The rebuild scripts** (F16): they are in `bin/` (user, 2026-12-05).
10. **Decisions D1 to D6**: decided by the user (2026-12-05 and
    2026-12-06). See "Decisions".
11. **Independent review for harm**: done 2026-12-06. See "Independent
    review".
12. **Points that were open on 2026-12-06**: the user said to leave no
    follow-up and no decision open. The agent decided each point. Each
    one is reversible until its step runs.
    - Time of the F19 fix: decision D7.
    - Old file versions in B2 (F10): decision D8.
    - Values of the tests: they are fixed as the steps give them. Test
      node: the node that the preflight selects (2026-12-06:
      `buvis-worker-02`). Speed limits: 20 MiB for each second from the
      NAS, 5 MiB from B2. Work window: rule 8. Volumes of step 8:
      `radicale-data`, `prowlarr-config`, `hass-config`.
    - NAS snapshot (step 2): none. Decided again on 2026-12-07 (decision
      D10).
    - B2 caps (step 12): a cap below 5 dollars stops the stage until the
      user sets 5 dollars. The agent does not make a test smaller.
    - B2 verify (step 13): each blob, and 10 percent of the stored chunks
      (decision D9). No 100 percent run in the tests. It is 53 GB and 3 hours on the internet
      link of the house. The NAS repository is read 100 percent, and the
      bucket is a copy of it. The regular verify is task 7 of the PRD.
    - Point-in-time recovery (step 17): it runs. It is the only test of
      an older base backup and of the WAL of more than one day. Decision
      D1 depends on both.
    - A failed recovery (step 15): one more run with the sidecar of the
      operator's version, to learn if the backups are good.
    - The second look at decision D3 is removed. The decision of the user
      stands.
    - Fixes that had a choice: F2, F4, F7, F9, F12 and F17 now give one
      fix.
    - The three items of "Seen outside the scope": items 25 to 27 of
      `docs/dev/project-management/notes/follow-ups-2026-11-29.md`, and
      one hygiene PRD after the tests (action 8).
13. **Findings of the third review** (2026-12-06): each one is applied or
    answered in "Independent review". The verify commands changed
    (decision D9).
14. **Findings of the check of the repairs** (2026-12-07): each one is
    applied. See "Independent review". The NAS snapshot is removed
    (decision D10).
15. **Findings of the check of 2026-12-08**: each one is applied. See
    "Independent review".

## Seen outside the scope (2026-12-05)

Not part of the tests. Recorded on 2026-12-06 as items 25 to 27 of
`docs/dev/project-management/notes/follow-ups-2026-11-29.md`, each with its
next action. Action 8 of "Planned actions" makes one hygiene PRD from them
after the tests.

- CronJobs `media/tqm-cleanup` and `media/tqm-tagging`: last success
  2026-05-04. `media/tqm-orphan` and `security/outpost-restart`: no success
  on record. Cause not checked. In git each of the four has a schedule and
  is not suspended. (Follow-up item 26.)
- Longhorn volume of the claim `security/redis-data-authentik-redis-master-0`
  (8Gi): detached. No StatefulSet for redis exists in `security`. It looks
  like a leftover. The HelmRelease of authentik still has a `redis:` block
  with `persistence.enabled: false`. (Follow-up item 27.)
- Descheduler (2026-12-06): the policy in git does not run. The HelmRelease
  gives it under the key `strategies` of an old API version. The running
  ConfigMap holds that key next to the default `profiles` of the chart, and
  the descheduler reads only the `profiles`. So the values from git (for
  example `RemoveFailedPods`, restart threshold 50) are not in effect.
  (Follow-up item 25.)

## Independent review (2026-12-06)

Two agents with no knowledge of this session read the plan. Each got the
instruction to assume that the plan is wrong. One looked at the backups, one
at the running cluster. Both were read-only. Result: no way was found for
stages A, B, C and E to change, delete or expire production data or a
backup. No critical finding. One high finding (F19), five medium.

Applied, after a check of each main claim against the source or the live
cluster:

- The Kopia cache had no hard limit and would fill `rt-work` in about two
  minutes (both reviewers). Hard limits, 8Gi, disconnect at the end
  (rule 6, steps 7 and 13).
- The old sidecar prints the B2 key into its log (F19, rule 10, steps 15
  and 26).
- A recovery that stops early still gives a healthy cluster. New check of
  the end of the recovery (step 16).
- The 10 percent verify does not prove that each blob is in B2.
  `kopia content verify` added (step 13).
- The service account is not a hard boundary. Pod Security `baseline`, a
  quota and two more access checks added (steps 4 to 6, "Access of the
  agent").
- The preflight was a one-time check. It now repeats on each test day
  (rule 15).
- The work window let a Job run until 01:00 UTC, and it did not know the
  weekly and monthly Postgres backups. New window (rule 8). A hand-off for
  an agent that stops ("Stop and abort").
- The kernel evidence was for mainline 6.18, not for the running 6.18.34.
  The guard holds in both. New evidence and a version check (step 6).
- NAS speed limit 20 MiB, because the reads go through the house gateway
  (step 7).
- Smaller points: limits for the Postgres copy and its sidecar (step 15),
  the descheduler check (step 6), the password file and the B2 key on
  `rt-work` (rule 6), safer hand-off steps (5, 11, 25, 26), the delete
  order of the Postgres objects (step 16), a check of old data and of
  owner errors (step 8), stop conditions for automatic updates.

Not applied:

- Use sidecar 0.16.0 for the test (plugin parameter `sidecarImage`). The
  test must show what the deployed plugin does (decision D7). The parameter
  is the second run of step 15, only after a failed recovery.
- A Job that reads the capabilities of the B2 keys from the B2 API. The
  user reads them in step 10, and two other guards stop a write
  (`--readonly`; no `plugins` section).
- A kubeconfig with a token of the service account for the writes of the
  agent. The session still holds the admin kubeconfig, so the boundary
  stays soft, and the user gets one more step on each test day.
- Kopia without a cache for step 7. Hard limits do the same for the NAS and
  for B2 with one mechanism.
- The 100 percent verify of B2. It is not in the tests (resolved question
  12); see "What the tests do not prove".

Not verified. Each one fails safe, or the test itself shows it:

- That Pod Security `baseline` accepts the pods of the Postgres copy. A
  refusal stops step 15 before data moves.
- That a recovery works with operator 0.16.0 and sidecar 0.6.0. Step 15
  shows it.
- The capability list of the B2 preset "Read Only". The user checks it in
  steps 10 and 11.
- The answer of the B2 S3 API at a reached cap. The Backblaze pages do not
  give it (read again 2026-12-06). The stage stops when a cap is below 5
  dollars, and a day of tests cannot cost that much (step 12).
- That the Postgres lines of step 16 are in the log of the container
  `full-recovery`. If not, the row check stays.
- The usual sizes of a B2 key ID and of an application key (step 10).

### Third review, of the final text (2026-12-06)

One more agent with no knowledge of this session read the final text and
the changes since the first two reviews. It had no access to the cluster.
Result: no way was found for steps 3 to 27, as written, to change, delete
or expire production data or a backup. One way to harm the backups was in
a note of user step 2. Nine findings: four medium, one between low and
medium, four low.

Applied, after a check of each main claim against the source or git:

- Step 2 named a rollback of the NAS share as possible. A rollback deletes
  each newer backup and puts the other folders of the share back, and the
  sync then deletes the same backups in B2. Now: never roll back (step 2).
  The NAS snapshot and the cap change are in "What the tests add". (On
  2026-12-07 the snapshot step was removed, decision D10.)
- The verify of step 7 had no limit. A verify of 100 percent of the files
  reads the chunks of a changed file again for each snapshot. "53 GB, 45
  minutes" was thus wrong, and the Job could reach its time limit with no
  result. The estimate of step 13 had the same fault. Now: two commands
  with a known size (decision D9, steps 7 and 13, F4).
- Steps 10 and 11 were in an order that loses the first key. Now: one key
  and its secret, then the other.
- Steps 9 and 18 did not read the logs that the guard table named. Now
  they read the logs of the snapshot jobs, of the sync job and of the pods
  that mount the NAS. The guard table names these pods.
- The hand-off to abort had `--all`, and no check of the cluster. Now it
  names one test object ("Stop and abort").
- Smaller points: the second run of step 13 (rule 12), "report it and
  continue" (steps 8 and 16), the wait before the second run of step 15,
  the decision after a stop ("Planned actions"), the missing speed limit
  of the Postgres recovery, the requests of the test in the preflight (40
  percent), F18 (two copies, not three), the tasks of F10 and F17.
- Found in the check of the points that the reviewer could not verify: a
  pod can end with no run of its `trap`, so the config file with the B2
  key could stay on `rt-work`. The config file is now on a memory volume
  (rule 6).

Not applied:

- One Job for each group of sources in step 7. The new commands have a
  known size, so the split is not necessary.

Checked again for this review: the NFS code of Linux v6.18.34, and the
kernel patches of Talos 1.13 (none for NFS).

Not verified. Each one fails safe, or the test itself shows it:

- The number of chunks, and thus the number of B2 calls of step 13. The
  preflight records it. The time limit of the Job is the guard.
- That the log of `full-recovery` shows the cause of a failed recovery. If
  it does not, the stage stops (step 15).

Three more points of this list changed on 2026-12-07. See the next
section.

### Check of the repairs (2026-12-07)

One more agent with no knowledge of this session read only the changes
that the third review caused. It had no access to the cluster. Result: no
way was found for these changes to harm production data, the backups, B2
or the cluster. Seven findings: two medium, five low. All were in text
that was new on 2026-12-06.

Applied, after a check of each main claim against the source or with a
local test:

- The log check searched for `Read-only file system` with a capital `R`.
  Go programs, and thus Kopia, print a small `r`, so the check could not
  find an error of a snapshot job. Now the search takes capital and small
  letters as equal (rule 16, step 9).
- The log check used the pod list of the first preflight. The test node
  and its pods can change from day to day, and a pod that starts during a
  test was not in the list. Now each check makes a new list and reads the
  logs from a start time (rules 15 and 16).
- The log check printed the logs of production apps into the session of
  the agent. Now it counts lines only (rule 16). The count command was
  tested on local sample files: the new search found 3 of 3 lines, the
  old one 1 of 3. The tool of the agent permits the output of a `kubectl`
  command to go into a file (tested with `kubectl version --client`,
  which contacts no cluster).
- `content verify` has 16 readers by default, and the edit of 2026-12-06
  removed "two workers at a time" from the guard table. Now step 7 has
  `--parallel=2`, and the guard table says so.
- The plan said that a deleted Job or a reached time limit does not run
  the `trap`. That was wrong. Both send the signal SIGTERM first, and a
  local test (bash 5.3 on macOS) shows that bash then runs the `trap`,
  also while a command runs. The plan does not depend on the `trap` in
  either case (rule 6).
- "53 GB at most" in step 7 had a condition that the text did not give:
  the directory data must be below the cache limit. Now the text gives
  it, and the script prints the size of that data. `Total Packed` does
  not count the chunks that are marked as deleted (step 6).
- Step 11 was a reference to step 10. A copy of the delete command of
  step 10 would delete the secret of the other key. Now step 11 has its
  own commands.
- Smaller points: `kubectl get namespace` prints a header line ("Stop and
  abort", step 25). The claim `rt-pg-1` goes away with the copy ("Stop
  and abort"). "Long enough", not "the right length" ("What the tests do
  not prove").

Changed by the agent in the same pass:

- Step 2, the NAS snapshot, is removed (decision D10). The check could
  not verify that the NAS has room below a snapshot that stays. A
  snapshot of a share with media folders keeps each deleted file. No step
  needs the snapshot. The point "the media folders are in the same share"
  is thus not necessary any more.
- The Kopia build is now verified: the image is the build of the commit
  that is three commits before the tag `v0.17.0`, and these three commits
  change only versions of dependencies (see "Sources"). The rule stays: a
  refused flag stops the step.
- Pod Security `baseline` permits the memory volume of rule 6: this level
  forbids only `hostPath` volumes (the Kubernetes page in "Sources", read
  again on 2026-12-07).

Not applied: none.

Not verified. Each one fails safe, or the test itself shows it:

- What the bash of the Kopia image does at SIGTERM as process 1 of a
  container. The local test ran on macOS, not in that image. The plan
  does not depend on it.
- The size of the blobs with the prefix `q`. Step 7 prints it.

### Check of the changes of 2026-12-07 (2026-12-08)

One more agent with no knowledge of this session read only the changes of
2026-12-07. It had no access to the cluster. Result: no way was found for
these changes to harm production data, the backups, B2 or the cluster.
Three findings: one medium, two low. All were in the NAS mount check and
in its text in the guard table, which were new on 2026-12-07.

Applied, after a check against the text and the source:

- The NAS mount check could pass after harm. A line that a pod printed
  after the check of the end of a day was in no time window, and the
  24-hour count of the next day then removed that pod from the check.
  Now each check after the first Job that mounts the NAS counts from the
  start of that Job. The check also runs in each preflight and on the day
  after a stage. It does not remove a pod by itself (rules 15 and 16,
  steps 9 and 18).
- An error of `kubectl logs` gave an empty file, and thus the count 0.
  Now such a pod has no count, and the agent reports it (rule 16).
- "Two readers at a time on the NAS" was true only for the verify of
  step 7. The restores of steps 8 and 14 have the 8 readers of the
  production restore command (`cli/command_restore.go`). The guard table
  now says so. The restore command stays as production has it.
- Step 13 now gives the condition of step 7 for the directory data.

Verified in this pass: the three commits between the image build and the
tag `v0.17.0` change only `go.mod`, `go.sum` and one workflow file (file
lists from GitHub). The tool of the agent can delete a file in its
scratchpad directory.

Not verified. Each one fails safe, or the test itself shows it:

- How much of an old log `kubectl logs` gives. The NAS mount check has
  this limit (rule 16).
- The run time of step 7 with two readers. The time limit of the Job is
  the guard.

The agent that found these faults then read the repair one time
(2026-12-08). Result: the fault of the late line is closed, and no way to
harm production was found. Two low points stayed in rule 16. A pod with
an old line was left out with no look at its lines. A pod that prints the
text again and again stopped each check. Now the check counts all pods,
and it leaves a workload out only after the user saw its lines and
decided (rule 16). Two wordings were not exact and are repaired: "counts
lines only" in the guard table, and "two readers" for `snapshot verify`.
This last repair had no independent read.

## Unresolved questions

None. The user decided D1 to D6 (2026-12-05 and 2026-12-06). Three
independent reviews ran (2026-12-06) and two checks of the changes after
them (2026-12-07 and 2026-12-08), and the plan has their supported
findings. The agent decided the points that were left (decisions D7 to
D10, resolved question 12), and "Planned actions" lists each action with
its owner. No follow-up is open.

The next action is action 1: the user's go-ahead for stage A. Until then
nothing runs. The user said so on 2026-12-05 and again on 2026-12-06.
