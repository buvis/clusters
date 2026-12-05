# Plan: backup restore test (cluster-home)

Status: not started. No restore has run. The user said on 2026-12-05: do
not start a test yet.

- 2026-12-05: stored at the user's request (restore from B2).
- 2026-12-05: updated at the user's request. The Kopia tests are part of the
  plan and run first.
- 2026-12-05: open questions addressed at the user's request. See
  "Decisions" and "Resolved questions".
- 2026-12-05: reviewed for harm to the live cluster at the user's request.
  See "No harm to the live cluster". Some step numbers changed.
- 2026-12-05: correction. The rebuild scripts exist in `bin/` (the user gave
  the path). An earlier version said that they were not found. See F16.

Each test stage (B, C, D) needs the user's go-ahead before its first step.
No stage starts while "Unresolved questions" has an entry.

Research (2026-12-05, read-only): manifests, `buvisctl` code, the scripts in
`bin/`, last night's job logs, Postgres status, node and Longhorn capacity,
Kopia 0.17 source, CloudNativePG barman plugin 0.16 docs, Backblaze docs,
Linux 6.18 NFS source. Sources are at the end.

## Goal

Prove that the backups restore, without risk to production data.
Record the procedure that works. Turn the findings into a PRD.

## What exists (measured 2026-12-05)

| Data | Mechanism | Copies |
|---|---|---|
| 19 Longhorn app volumes | Kyverno-generated CronJob per PVC at 03:00 UTC. Kopia snapshot into one repository. | NAS (`${FAST_NAS_PATH_PV}/storage/kopia/snapshots`) and a mirror in B2 bucket `backup-buvis-home-kopia` (04:00 UTC, `sync-to --delete`, 4460 blobs, 52.9 GB) |
| Postgres `buvis-pg-cluster` (authentik, linkace, windmill) | barman-cloud plugin 0.16.0. Base backup at 02:30 UTC and WAL. | B2 bucket `backup-buvis-home-cnpg` only. Recovery window 7 days. |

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
3. The in-place drill last. It deletes live data, and the tool has a defect
   (finding F1). Decision D4 says where the drill goes.

## No harm to the live cluster (reviewed 2026-12-05)

Stages A, B, C and E obey these limits. Stage D does not: see decision D4.

1. They change no production object. They run no command in a production
   pod.
2. They read production through the Kubernetes API only (`get`, `logs`,
   `top`).
3. They read the Kopia repository on the NAS through a read-only mount.
4. They read B2 with read-only keys.
5. Each object of a test is in namespace `restore-test`. Its name starts
   with `rt-`.
6. To undo the tests, delete namespace `restore-test`. No other rollback is
   necessary, because nothing else changes.

### What the tests add

| What | Where | Removed by |
|---|---|---|
| Namespace `restore-test`: a service account, a role, three secrets, Jobs, volume claims, one Postgres copy | Kubernetes API | steps 24 and 25 |
| Longhorn volumes: `rt-work` (5Gi) and one more at a time (20Gi at most), two copies each | data disks of the workers | deleted with the claim |
| Images on the test node: Python (about 50 MB), Postgres (240 MB), barman sidecar (172 MB) | system disk of one worker | the kubelet, when the disk needs space |
| Two read-only application keys | B2 account | step 26 |

Load: about 53 GB of reads from the NAS (step 7). About 5 GB of download
from B2 (step 13). The newest Postgres backup from B2 (step 15).

### Possible harm and the guard

| Asset | Possible harm | Guard |
|---|---|---|
| Kopia repository on the NAS. It is the only backup of the volumes. | A client writes to it: a snapshot, an index, a log, maintenance. | Three layers. One: the commands of the tests (`snapshot list`, `snapshot verify`, `restore`) write nothing and start no maintenance (Kopia source). Two: `--readonly` makes Kopia refuse each write. Three: the NFS mount is read-only, and each Job checks that before it starts Kopia. No scratch claim has the snapshot label (rule 3). |
| Nightly backups on the test node | A read-only mount of the share changes the read-write mounts of the snapshot jobs on the same node. | Linux 6.18 keeps "read-only" for each mount, not for the share (kernel source). No test pod runs in the backup window (rule 8). Steps 9 and 18 read the logs of the next snapshot jobs. |
| B2 buckets | A write, a delete, a retention run. | Read-only keys. `--readonly`. The test ObjectStore has no `retentionPolicy`. The Postgres copy has no `plugins` section, so it archives nothing. |
| B2 account | A daily cap stops the nightly uploads. | The user reads the caps before the first download (step 12). |
| Live volumes | A restore over live data. A delete of a live claim. | A pod can mount only the claims of its own namespace. The agent can write only in `restore-test` (see "Access of the agent"). |
| Live Postgres | The copy writes into the live archive. An app connects to the copy. | No `plugins` section. Read-only key. No LoadBalancer. A different name and namespace. The copy is deleted on the same day (step 16). |
| System disks of the workers (24 GB) | Images, caches or logs fill a disk. The kubelet then evicts pods. | One test node with 8 GB free or more. Kopia writes its files to `rt-work`. Each container has an `ephemeral-storage` limit of 1Gi. |
| CPU and memory of the workers | A verify takes all cores. Kyverno removes CPU limits. | `GOMAXPROCS=2` and `--file-parallelism=2`. Memory limit 2Gi. |
| Longhorn capacity | Scratch volumes take the room that production needs. | Not more than `rt-work` and one more volume at a time (25 GiB). Preflight. |
| Node maintenance | A PodDisruptionBudget of the Postgres copy blocks a drain. | `enablePDB: false`. The copy is deleted on the same day. |
| NAS and house network | Long reads slow other users. | Speed limits (`--max-download-speed`). Two workers at a time. |
| Secrets | A value shows in a log or in the session of the agent. | `secretKeyRef`. The role of the agent cannot read secrets. Rule 10. The B2 Jobs do not print `kopia repository status` (it shows the key ID). |

### Access of the agent

The agent has the admin kubeconfig. For the tests it uses it in two ways
only:

- Read: `kubectl get`, `logs`, `top` and `auth can-i`.
- Write: each `create`, `delete` and `exec` has the flags
  `--as=system:serviceaccount:restore-test:rt-agent -n restore-test`. The
  API server then permits only what role `rt-agent` permits: Jobs, volume
  claims and the Postgres test objects in `restore-test`. It refuses a write
  in each other namespace. It refuses a read of a secret.

The agent uses no other write command in stages A to C: no `apply`, `patch`,
`edit`, `scale`, `label`, `flux`, `talosctl` or `buvisctl`, and no script
from `bin/`. The user does the three writes that need the admin role:
step 5, step 11 and step 25.

### Stop and abort

Stop a stage when one of these occurs. Report it. Do not repair.

- A node is not Ready, or reports a pressure condition.
- A Longhorn volume of production is not `healthy`.
- The test node has less than 5 GB free on its system disk.
- A check of a step fails (rule 12).
- A verify reports an error. This is a finding about the backups. Do not
  run `kopia maintenance`, `kopia snapshot fix`, `kopia blob delete` or a
  repair of any kind.

To abort a test: delete its Job as the service account. To remove
everything: steps 24 and 25.

### What the tests do not prove

- That a snapshot holds each file of the live volume. The tests do not read
  live volumes.
- A bootstrap of the cluster from git (decision D3).
- The in-place restore tool (decision D4).
- A restore of hidden file versions in B2 (F10).
- The restore time of all 19 volumes. The tests restore three.

### Measured for this review (2026-12-05)

- Nodes: kernel 6.18.34. Workers: 6.95 CPU, 11.7 to 12.7 GB of memory, 24 GB
  system disk. Use: 11 to 25 percent CPU, 26 to 35 percent memory.
  `buvis-worker-02`: 12 GB free on the system disk.
- Longhorn: 25 volumes, all healthy (one is detached). Workers 01 to 03:
  545 GB disks, 285 to 365 GB available, 106 to 120 GB of scheduling room.
  Workers 04 to 07: 182 GB disks, 156 to 171 GB available, 77 to 104 GB of
  room. Settings: over-provisioning 100 percent, minimal available 25
  percent. Storage class `longhorn`: two copies.
- Images: Kopia (70 MB) is on workers 01, 02 and 04 to 07. Postgres and the
  barman sidecar are on workers 03, 06 and 07. The Postgres primary is on
  worker 03. The Kopia server is on worker 01.
- Network: NetworkPolicies exist only in `flux-system`. A new namespace has
  no network limit.
- Kyverno: five cluster policies. `inject-timezone` adds an init container
  to each pod. `remove-cpu-limits` removes each CPU limit.
  `snapshot-cronjob-controller` acts only on a claim with the snapshot
  label. Two policies act on Ingress objects only.
- The CloudNativePG operator watches all namespaces (chart default).

## Rules for every step

1. Backups are read-only for a test. B2: read-only application keys. NAS
   repository: NFS mount with `readOnly: true`. Kopia: `--readonly` on
   connect. Each Kopia client is the maintenance owner (`root@cluster`); a
   read-only client runs no maintenance.
2. Restore to scratch volumes in namespace `restore-test`. Never to a live
   PVC. The only exception is stage D.
3. Do not put the `snapshot.home.arpa/enabled` label on a scratch PVC.
   Kyverno would create a snapshot job that writes to the live repository.
   After each new claim, `kubectl -n restore-test get cronjobs` must show
   nothing.
4. Start no copy of an app. Check the data offline.
5. The Postgres copy has no `plugins` section, no `backup` section, no
   LoadBalancer, no managed roles and `enablePDB: false`. The test
   ObjectStore has no `retentionPolicy`. The copy holds all production
   data: read counts and times from it, no row content.
6. Kopia config, cache and logs go to the `rt-work` PVC. Not to the worker
   system disk. Not into the repository path. The NAS repository and the B2
   copy have separate directories there (`/work/nas`, `/work/b2`), so that
   a B2 check never reads from the cache of a NAS check.
7. Use the production Kopia image and
   `--override-hostname=cluster --override-username=root`.
8. Start a Job only between 07:00 and 21:00 UTC (08:00 to 22:00 CET). Each
   Job has `activeDeadlineSeconds: 14400`. At the end of a work day no pod
   runs in `restore-test`. The backup window is 02:30 to 06:30 UTC: base
   backup, snapshots, sync, maintenance.
9. Each script starts with `set -euo pipefail`. Jobs use `restartPolicy:
   Never` and `backoffLimit: 0`.
10. Never print the YAML of the Kopia CronJobs, Jobs or Pods in the app
    namespaces or in `storage`. They hold secrets as plain values. Use
    `-o custom-columns` and `kubectl logs`.
11. Before each `create`, run it with `--dry-run=server -o yaml` as the
    service account. Check the output: the namespace is `restore-test`,
    each `nfs` volume has `readOnly: true`, no container is privileged, no
    `hostPath`, no snapshot label, and the node selector is the test node.
    The manifests in this plan are drafts; nothing has run. Keep the
    manifests of a test in `docs/dev/tmp/restore-test/` (not in git: Flux
    reads each YAML file of the repository).
12. Stop at the first result that is not the expected result. Report it. Do
    not change a backup or a live volume to continue.
13. Do not run `buvisctl restore`, `bin/restore-pvcs`, `bin/backup-pvcs` or
    `bin/recreate-backup-jobs` in stages A to C. They act on production
    volumes and on the live repository.
14. One test at a time. Do not start a stage during an upgrade of Talos,
    Kubernetes or Longhorn, or while another session changes the cluster.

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

2. **User. Optional.** If the NAS can make a snapshot of a share, make one
   of the share that holds the Kopia repository. It is a rollback point for
   the backups. The tests do not write to the repository, so no step
   depends on this snapshot.

3. **User.** Go to `cluster-home/`. Run `test -n "$KOPIA_PASSWORD" && echo set`.
   Expected: `set`. If not, mise did not load the environment. Stop.

4. **Agent.** Write this manifest to `docs/dev/tmp/restore-test/access.yaml`.
   This step changes nothing in the cluster.

   ```yaml
   apiVersion: v1
   kind: Namespace
   metadata:
     name: restore-test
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
   ```

5. **User.** In the shell of step 3, create the namespace with the access
   of the agent, then the Kopia secret:

   ```sh
   kubectl apply -f ../docs/dev/tmp/restore-test/access.yaml
   kubectl -n restore-test create secret generic rt-kopia --from-literal=KOPIA_PASSWORD="$KOPIA_PASSWORD"
   ```

   Expected: four lines that end with `created` (namespace, service account,
   role, role binding), then `secret/rt-kopia created`.

6. **Agent.** Preflight. Stop if a check fails.
   - The time is in the work window (rule 8).
   - Access: `kubectl auth can-i create jobs -n restore-test --as=system:serviceaccount:restore-test:rt-agent`
     gives `yes`. The same question for `delete persistentvolumeclaims -n media`
     gives `no`. The same question for `get secrets -n restore-test` gives
     `no`.
   - Each node is Ready and reports no pressure condition. The kernel is
     6.18 or later (the read-only mount guard depends on it).
   - Each attached Longhorn volume is `healthy`. Three nodes or more each
     have more than 50 GB of scheduling room and more than 100 GB available
     (2026-12-05: all seven workers).
   - Select the test node: a worker on higgs (01 to 03) that has the Kopia
     image and does not run the Postgres primary. It must have 8 GB or more
     free on the system disk and 4 GB or more of free memory
     (`kubectl get --raw /api/v1/nodes/<node>/proxy/stats/summary`).
     2026-12-05: `buvis-worker-02`.
   - The snapshot jobs, the sync job and the Postgres backup of the last
     night completed. Read the logs of two snapshot jobs and of the sync
     job: a completed Job can hide a failure (F6).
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
         storage: 5Gi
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
                 value: /work/nas/repository.config
               - name: KOPIA_CACHE_DIRECTORY
                 value: /work/nas/cache
               - name: KOPIA_LOG_DIR
                 value: /work/nas/logs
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
                 kopia repository connect filesystem --path=/snapshots --readonly \
                   --override-hostname=cluster --override-username=root \
                   --max-download-speed=52428800 \
                   --content-cache-size-mb=500 --metadata-cache-size-mb=500
                 status=$(kopia repository status)
                 echo "$status"
                 [[ $status =~ Read-only:[[:space:]]+true ]]
                 kopia snapshot list --all
                 kopia snapshot verify --verify-files-percent=100 --file-parallelism=2 --max-errors=100
             volumeMounts:
               - name: work
                 mountPath: /work
               - name: snapshots
                 mountPath: /snapshots
                 readOnly: true
         volumes:
           - name: work
             persistentVolumeClaim:
               claimName: rt-work
           - name: snapshots
             nfs:
               server: <FAST_NAS_SERVER_IP>
               path: <FAST_NAS_PATH_PV>/storage/kopia/snapshots
               readOnly: true
   ```

   The script stops before Kopia starts if the mount is not read-only. It
   stops before the verify if Kopia does not report `Read-only: true`. The
   speed limit is 50 MiB for each second.
   Expected: 26 sources (see "What exists"). Each of the 19 volumes has a
   snapshot from the last night. The verify reads an estimated 40 to 50 GB
   from the NAS and ends with no error. Keep the log: it is the reference
   snapshot list.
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
      Replace the two `kopia snapshot` lines with:

      ```sh
      kopia snapshot list /data/<namespace>/<pvc>
      kopia restore --snapshot-time latest /data/<namespace>/<pvc>
      cd /data/<namespace>/<pvc>
      find . -type f | wc -l
      find . -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum
      ```

      This is the production restore command without the `rm -rf`. With one
      path, Kopia uses the path as the source and as the target (Kopia
      source).
      Expected: the Job completes. The file count is the `files:` number of
      the newest snapshot line (the directory `lost+found` can add one
      difference). The last line is the checksum of the tree.
   3. For prowlarr and Home Assistant: create the Job `rt-sqlite-<pvc>`.
      Image: `docker.io/library/python:3-alpine` with its digest. Same
      node, same resource limits, no NFS volume, no secret. It mounts the
      claim at `/data` and runs:

      ```python
      import pathlib, sqlite3, sys
      bad = 0
      for path in sorted(pathlib.Path("/data").rglob("*.db")):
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
      as the app does at start. Pass: each file gives `ok`.
   4. Delete the Jobs and the claim. Expected: the Longhorn volume of the
      claim goes away.

9. **Agent.** Close stage B.
   - Write the results of steps 7 and 8 into the results table.
   - Check that no pod runs in `restore-test`. Keep the namespace and the
     `rt-work` PVC for stage C.
   - Compare the cluster with the baseline of step 6. Report each
     difference outside `restore-test`.
   - On the next day after 06:30 UTC: the snapshot jobs and the sync job
     completed. Read the logs of the snapshot jobs that ran on the test
     node. Expected: no error, no `read-only file system`.

### Stage C: restore from B2

10. **User.** In the B2 console, open Application Keys and add a key:
    - Name of Key: `restore-test-kopia`
    - Allow access to Bucket(s): `backup-buvis-home-kopia`
    - Type of Access: Read Only
    - Allow List All Bucket Names: on (S3 clients need it to find the bucket)

    Add a second key `restore-test-cnpg` for bucket `backup-buvis-home-cnpg`
    with the same settings. The console shows each key one time only.
    Expected: the key list shows no capability with `write` or `delete` in
    its name for the two keys.

11. **User.** In `cluster-home/`, create one secret for each key. The command
    reads from the terminal, so the key does not go into the shell history.

    ```sh
    kubectl -n restore-test create secret generic rt-b2-kopia --from-env-file=/dev/stdin
    ```

    Paste these two lines with the values of `restore-test-kopia`, then press
    Ctrl-D:

    ```text
    AWS_ACCESS_KEY_ID=<keyID>
    AWS_SECRET_ACCESS_KEY=<applicationKey>
    ```

    Expected: `secret/rt-b2-kopia created`. Do the same for `rt-b2-cnpg`
    with the values of `restore-test-cnpg`.

12. **User.** In the B2 console, read these values and write them into the
    results table:
    - The total size and the encryption setting of both buckets. The
      lifecycle setting is known: both buckets keep all versions (user,
      2026-12-05). The size of `backup-buvis-home-kopia` above 52.9 GB is
      the volume of the hidden old versions.
    - Caps & Alerts: the daily caps for download and for Class B and
      Class C transactions.

    If a daily cap is set: stop. A test that uses up a cap can stop the
    nightly uploads until the next day. The user raises the cap for the
    test day, or the agent makes the test smaller.

13. **Agent.** Kopia bucket, read-only. Use the Job of step 7 with these
    changes: name `rt-b2-verify`, no NFS volume, no mount check, the
    directories `/work/b2/...` in the three `KOPIA_` variables, the two keys
    from secret `rt-b2-kopia` as environment variables, and this script:

    ```sh
    set -euo pipefail
    mkdir -p /work/b2
    kopia repository connect s3 --bucket=backup-buvis-home-kopia \
      --endpoint=s3.us-west-000.backblazeb2.com --readonly \
      --override-hostname=cluster --override-username=root \
      --max-download-speed=5242880 \
      --content-cache-size-mb=500 --metadata-cache-size-mb=500
    [[ $(kopia repository status) =~ Read-only:[[:space:]]+true ]]
    kopia snapshot list --all
    kopia snapshot verify --verify-files-percent=10 --file-parallelism=2 --max-errors=100
    ```

    The script does not print the status, because the status shows the key
    ID. The speed limit is 5 MiB for each second, so that the download does
    not take the internet link of the house. The user can give another
    value with the go-ahead.
    On the same day, run the Job of step 7 again as `rt-nas-list`, without
    the verify line. The NAS repository gets new snapshots at 03:00 UTC and
    B2 gets them at 04:00 UTC. Outside the backup window the two lists must
    be equal.
    Expected: the two snapshot lists are equal. The verify ends with no
    error.
    Optional, only with the user's OK: 100 percent. That is about 53 GB of
    download, at no cost, and about 3 hours at this speed limit.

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

    Before the create, check that the test node still has 8 GB free: the
    node pulls the Postgres image and the sidecar image.
    Expected: the cluster becomes healthy. The log of the recovery shows the
    base backup and the last WAL file.
    If the recovery fails: keep the logs, delete `rt-pg`, stop. Do not
    change the production ObjectStore or the production cluster.

16. **Agent.** Check the copy, then delete it on the same day. Use read-only
    `psql` queries through `kubectl exec` in the pod of `rt-pg`, as the
    service account. Print counts and times only.
    - The databases authentik, windmill and linkace exist.
    - The table count for each database. On 2026-12-05 production had
      authentik 244, windmill 147, linkace 23. A difference can come from an
      app update: report it.
    - The newest row of one busy table (for example the authentik events).
      Pass: it is not older than 60 minutes before the recovery started
      (`archive_timeout` is 30 minutes).

    Then delete `rt-pg` and `rt-pg-source`. Expected: the claim `rt-pg-1`
    and its Longhorn volume go away.

17. **Agent. Optional.** Point-in-time recovery. Create `rt-pg-source` and
    `rt-pg` again with `recoveryTarget.targetTime` three days back. Give the
    time with a time zone. Pass: the newest row is at or before that time.
    Delete both objects on the same day.

18. **Agent.** Close stage C.
    - Write the results of steps 13 to 17 into the results table: commands
      that worked, durations, sizes, deviations.
    - Check that no pod runs in `restore-test`.
    - Compare the cluster with the baseline of step 6. Report each
      difference outside `restore-test`.
    - On the next day after 06:30 UTC: the snapshot jobs, the sync job and
      the Postgres base backup completed, and `buvis-pg-cluster` still
      archives WAL (condition `ContinuousArchiving`).

### Stage D: in-place drill with `buvisctl restore`

This stage deletes the live data of one app and restores it. Decision D4
says if it stays in this plan.

19. **Agent.** Check that finding F1 is fixed in
    `buvisctl/commands/restore/`. If it is not fixed, do not do stage D: go
    to step 24. The PRD of step 27 then gets this drill as the acceptance
    test of the F1 fix.

20. **User.** Select a low-value app. Default: PVC `jellyseerr-config` in
    namespace `media`.

21. **Agent.** Take a Longhorn snapshot of the volume of that PVC. Expected:
    the snapshot shows in Longhorn. Without it, stop.

22. **User.** Go to `cluster-home/`. Run
    `test -n "$KOPIA_PASSWORD" && echo set`. Expected: `set`. If not, stop:
    with an empty password the unfixed tool empties the volume. Then run:

    ```sh
    buvisctl restore jellyseerr-config -n media
    ```

    Expected: the tool reports the restore and starts the app.

23. **Agent.** Check the app and its data. If the data is wrong, revert the
    volume to the Longhorn snapshot. Delete the Longhorn snapshot after one
    day.

### Stage E: close

24. **Agent.** Delete what is left in `restore-test`, as the service
    account: the Postgres copy, the Jobs, the claims. Expected:
    `kubectl -n restore-test get pvc,jobs,clusters.postgresql.cnpg.io` shows
    nothing.

25. **User.** Run `kubectl delete namespace restore-test`. Expected:
    `namespace "restore-test" deleted`. The agent then checks: no
    PersistentVolume of that namespace stays, Longhorn shows no leftover
    volume and no orphan, and the cluster is equal to the baseline of
    step 6.

26. **User.** Delete the two read-only B2 keys, or keep them for the next
    drill.

27. **Agent.** Write the runbook from the commands that worked, at the
    place of decision D2. Create the PRD from the findings and from the
    decisions with `/create-prd`. Then remove this plan file and
    `docs/dev/tmp/restore-test/`.

## Results

| Step | Date | Result | Duration | Notes |
|---|---|---|---|---|
| 1 custody | 2026-12-05 | Pass | | SOPS key: yes. Kopia password: yes. B2 login: yes. Answer of the user, not tested. |
| 7 NAS verify | | | | |
| 8 scratch restores | | | | |
| 9 backups after stage B | | | | |
| 12 bucket settings and caps | | | | |
| 13 B2 verify | | | | |
| 14 B2 restore | | | | |
| 15-16 Postgres recovery | | | | |
| 17 Postgres point in time | | | | |
| 18 backups after stage C | | | | |
| 19-23 in-place drill | | | | |

## Findings to fix (input for a PRD)

Found by reading. Nothing is fixed. F1 to F14 are in order of risk. F15 to
F18 came later (2026-12-05); F15 and F16 are high.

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
      fails.
- [ ] F2. **The Kopia server has no authentication.** It runs with
      `--insecure --without-password` on `0.0.0.0:80` and has a LoadBalancer
      IP (`operations/storage/kopia/helmrelease.yaml:72-89`). Kopia's text
      for this mode: "exposes full repository and control API to the network
      without authentication". Kopia refuses it from 0.23.0. The authentik
      login covers only the ingress. No NetworkPolicy exists. Nothing in git
      uses the LoadBalancer IP. On 2026-12-05 `kopia.buvis.net` resolved to
      Cloudflare proxy addresses, so on that path the authentik login is the
      only gate.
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
- [ ] F5. **The Kopia build is from 2024-04-12.** Renovate cannot update it:
      the tag is a date and `.github/renovate/allowedVersions.json` permits
      only `<999`. Latest is 0.23.1 (2026-06-16), which fixes a race that
      can lose data (not confirmed that the 2024 build is affected). Upgrade
      traps: the F2 flags are refused from 0.23.0, and LZ4 support is gone
      (the policy here is zstd). Run step 7 before and after an upgrade.
- [ ] F6. **Backup scripts hide failures.** No `set -e`. The exit code comes
      from `kopia repo disconnect`. A failed snapshot or a failed B2 sync
      ends as a completed Job. In the snapshot script, thaw the file system
      in a `trap`, or a failed snapshot leaves the app volume frozen.
- [ ] F7. **Postgres cannot restore from git.** `buvis-pg-cluster.yaml` has
      no `bootstrap.recovery`. A recovered cluster needs a new `serverName`
      to archive ("Expected empty archive"). Step 15 gives the manifest.
- [ ] F8. **Postgres has one backup and 7 days of history.**
      `retentionPolicy: "7d"` also deletes the weekly and monthly backups.
      Option: a nightly logical dump to a volume that Kopia snapshots.
- [ ] F9. **No runbook or tool for B2 to volume.** Two ways exist: connect
      Kopia to the bucket (step 13), or sync the bucket back to a new NAS
      path and use `buvisctl restore`.
- [ ] F10. **B2 is a mirror with `--delete`.** Damage in the NAS repository
      reaches B2 at the next sync. Both buckets keep all versions (user,
      2026-12-05), so a delete or an overwrite only hides the old file. That
      is a safety net, with two costs. One: no procedure exists to get
      hidden versions back; Kopia and barman read only the visible files.
      Two: the storage grows without limit, also for the Postgres backups
      that the 7-day window removes. Decide a lifecycle rule (for example
      keep old versions for 90 days) and write the procedure. A re-created
      NAS repository has a new ID and Kopia then refuses to sync, but F6
      hides that refusal.
- [ ] F11. **Secrets are plain values in job specs** (Kopia password, B2
      key). Use `secretKeyRef`, as done for the VPN keys.
- [ ] F12. **Recovery order trap.** After a NAS loss the first snapshot job
      creates a new empty repository. After a rebuild, "latest" is the empty
      volume. A runbook must suspend the snapshot and sync CronJobs first and
      restore by snapshot ID.
- [ ] F13. **Small defects in the restore tool.** The job manifest with the
      plain password is written to the current directory and stays there if
      the tool stops early (`restore.py:93-95`, `146`). The manual-stop path
      fails on `self.stopped_apps` (`restore.py:105`, `129`). The namespace
      default is `default`, not an error. `bin/restore-pvcs` runs the tool
      in a `while read` loop, so the tool's question about a manual stop
      reads the list of volumes as its answer (`console.py:36`,
      `bin/restore-pvcs:6-11`).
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
      NAS. Its restore step has the defects F1, F12 and F13.
- [ ] F17. **Postgres backups have no encryption setting.** The ObjectStore
      sets no `encryption`, so the protection is the B2 access control and
      the bucket default. The Kopia backups are encrypted with the
      repository password. Check the bucket encryption setting in step 12.
- [ ] F18. **12 of 25 Longhorn volumes have all copies on one Proxmox
      host.** The control plane and workers 01 to 03 are on higgs. Workers
      04 to 07 are on feynman. Each volume has three copies. No node has a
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
- Linux source, tag v6.18: `fs/nfs/super.c`, `fs/nfs/internal.h`, and the
  commits 52cb7f8f1778, 8cd9b785943c and 80c4de6ab44c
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

D1 to D3 are decisions of the agent from 2026-12-05. D4 to D6 are new. The
user goes through all six (walk-through, 2026-12-05). Each one is
reversible. Only D4 changes a step of the tests.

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
- **D. A and B together. Recommended.** A is one line. B removes the single
  point of failure. The two cover different faults. The work goes into the
  PRD of step 27.

### D2. Place of the runbook (question 6)

Facts: buvis/clusters has no user documentation. Its README points to
docs.buvis.net. That site is the repo buvis/docs on GitHub Pages, so it
stays readable when the cluster is down. It holds the rebuild procedure
`src/cluster/recreate.md`.

- **A. buvis/docs: a new page `src/cluster/restore.md`, and a repair of
  `recreate.md` (F16). Recommended.** Good: the existing place for
  procedures, readable in a disaster, one site. Bad: a second repo, so a
  change of a tool and of its page are two commits. Ugly: the page can drift
  from the code again, as `recreate.md` did. The PRD must add a check that
  the commands in the pages exist.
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
  rehearsal. Recommended.** Good: no hardware and no risk; it closes the
  known gaps (F16, F12) first. Bad: a paper check proves no bootstrap and no
  duration. Ugly: the first real run of the repaired procedure is on
  production.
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

Look at D3 again after stage C and after the fix of F15.

### D4. The in-place drill (stage D)

Facts: stage D is the only stage that deletes live data. `buvisctl restore`
empties the volume of one app and restores it from the last snapshot. The
tool has a defect (F1): when the restore fails, the volume stays empty and
the app starts. The rebuild procedure uses the same tool for all 19 volumes
(`bin/restore-pvcs`).

- **A. Move the drill out of this plan. The PRD that repairs the tool gets
  it as the acceptance test of the F1 fix. Recommended.** Good: this plan
  then cannot change production data. Bad: the in-place tool stays unproven
  until that PRD is done. Ugly: the rebuild procedure depends on the same
  unproven tool for all 19 volumes.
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
  first tasks. Recommended.** Good: each change of the backup system then
  has a proven restore and a verify result to compare with (step 7 before
  and after). One PRD is one review cycle. Bad: F2 stays open for some days
  more. Ugly: if the tests slip, the two highest findings wait with them.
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
  encrypted. Recommended.** Good: small (some MB), recent, off the VM and
  off site. Bad: needs a Talos API credential in the cluster with the etcd
  backup role, and one test of `talosctl bootstrap --recover-from` in a
  throwaway cluster. Ugly: the snapshot holds each secret of the cluster,
  so its protection is the Kopia password.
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
5. **App for the in-place drill** (step 20): `media/jellyseerr-config`
   (512Mi, 232 MB used, low value). Default; the user can name another app
   in step 20. See decision D4.
6. **Place of the runbook**: decision D2.
7. **Full rebuild rehearsal**: decision D3.
8. **Backup of the control plane state** (F15): none. No etcd backup
   exists, and Proxmox does not back up VMs (user, 2026-12-05). The fix is
   decision D6; it does not change a test step.
9. **The rebuild scripts** (F16): they are in `bin/` (user, 2026-12-05).

## Seen outside the scope (2026-12-05)

- CronJobs `media/tqm-cleanup` and `media/tqm-tagging`: last success
  2026-05-04. `media/tqm-orphan` and `security/outpost-restart`: no success
  on record. Cause not checked.
- Longhorn volume of the claim `security/redis-data-authentik-redis-master-0`
  (8Gi): detached. No StatefulSet for redis exists in `security`. It looks
  like a leftover.

## Unresolved questions

The user decides D1 to D6 in the walk-through of 2026-12-05. Until then
each one is open:

1. D4: where does the in-place drill go?
2. D5: when are F1 and F2 fixed?
3. D3: is a full rebuild rehearsal necessary now?
4. D1: which Postgres backup history?
5. D6: which backup of the control plane?
6. D2: where is the runbook?
