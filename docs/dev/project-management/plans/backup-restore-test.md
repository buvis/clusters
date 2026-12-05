# Plan: backup restore test (cluster-home)

Status: not started. No restore has run.

- 2026-12-05: stored at the user's request (restore from B2).
- 2026-12-05: updated at the user's request. The Kopia tests are part of the
  plan and run first.

Each test stage (B, C, D) needs the user's go-ahead before its first step.

Research (2026-12-05, read-only): manifests, `buvisctl` code, last night's job
logs, Postgres status, Longhorn capacity, Kopia 0.17 source, CloudNativePG
barman plugin 0.16 docs, Backblaze docs. Sources are at the end.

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

Not covered: NAS shares, `tdarr-cache`, `minio-buckets`, authentik redis,
koolna test volumes.

Restore tooling: `buvisctl restore` (NAS repository, in place). Nothing for
B2. Nothing for Postgres.

## Why this order

1. Kopia on the NAS first. It needs no B2 key. It is the source of the B2
   copy, so a fault there is a fault in both copies. It is also the restore
   that is used most.
2. B2 second. The volume test is then a comparison with stage B. Postgres is
   the only new restore path.
3. The in-place drill last. It deletes live data, and the tool has a defect
   (finding F1).

## Rules for every step

1. Backups are read-only for a test. B2: read-only application keys. NAS
   repository: NFS mount with `readOnly: true`. Kopia: `--readonly` on
   connect. Each Kopia client is the maintenance owner (`root@cluster`); a
   read-only client runs no maintenance.
2. Restore to scratch volumes in namespace `restore-test`. Never to a live
   PVC. The only exception is stage D.
3. Do not put the `snapshot.home.arpa/enabled` label on a scratch PVC.
   Kyverno would create a snapshot job that writes to the live repository.
4. Start no copy of an app. Check the data offline.
5. A test Postgres cluster has no `plugins` section, no LoadBalancer and no
   managed roles.
6. Kopia config, cache and logs go to the `work` PVC. Not to the worker
   system disk (22.8 GiB, evicts pods). Not into the repository path.
7. Use the production Kopia image and
   `--override-hostname=cluster --override-username=root`.
8. Work outside 02:30 to 06:30 UTC (03:30 to 07:30 CET): base backup,
   snapshots, sync, maintenance.
9. Each script starts with `set -euo pipefail`. Jobs use `restartPolicy:
   Never` and `backoffLimit: 0`.
10. Never print the YAML of the Kopia CronJobs, Jobs or Pods in the app
    namespaces or in `storage`. They hold secrets as plain values. Use
    `-o custom-columns` and `kubectl logs`.
11. Validate each manifest with `kubectl apply --dry-run=server` before the
    apply. The manifests in this plan are drafts; nothing has run.
12. Stop at the first result that is not the expected result. Report it. Do
    not change a backup or a live volume to continue.

## Steps

### Stage A: prepare

1. **User.** Do the custody check. It needs no cluster access. Confirm that
   each item exists outside the house: the B2 login and its second factor,
   the Kopia password, the SOPS PGP private key (see `.sops.yaml`), GitHub
   access. Write yes or no for each item into the results table, not the
   location. Without the Kopia password the Kopia backups are unreadable.

2. **User.** Go to `cluster-home/`. Run `test -n "$KOPIA_PASSWORD" && echo set`.
   Expected: `set`. If not, mise did not load the environment. Stop.

3. **User.** In the same shell, create the namespace and the Kopia secret:

   ```sh
   kubectl create namespace restore-test
   kubectl -n restore-test create secret generic kopia --from-literal=KOPIA_PASSWORD="$KOPIA_PASSWORD"
   ```

   Expected: `namespace/restore-test created` and `secret/kopia created`.

4. **Agent.** Preflight. Stop if a check fails.
   - The time is outside the backup window (rule 8).
   - No node reports `DiskPressure`.
   - Longhorn has 60 GB free on three nodes or more (2026-12-05: 156 to
     363 GB free on each node).
   - The snapshot jobs and the sync job of the last night completed.
   - List the Kyverno ClusterPolicies that match Pods, PVCs or Namespaces.
     Read what they do to a new namespace.

### Stage B: Kopia repository on the NAS

5. **Agent.** Verify the repository. Apply this manifest. Take the image
   line from `operations/storage/kopia/jobs/kopia-sync-to-b2.yaml` and the
   NAS values from `operations/flux-system/extras/cluster-config.yaml`.
   Prefer workers 01 to 03. The Job runs as root, as the production jobs do,
   but not privileged.

   ```yaml
   apiVersion: v1
   kind: PersistentVolumeClaim
   metadata:
     name: work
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
     name: kopia-nas-verify
     namespace: restore-test
   spec:
     backoffLimit: 0
     template:
       spec:
         restartPolicy: Never
         automountServiceAccountToken: false
         containers:
           - name: kopia
             image: <production Kopia image with digest>
             env:
               - name: KOPIA_PASSWORD
                 valueFrom:
                   secretKeyRef:
                     name: kopia
                     key: KOPIA_PASSWORD
               - name: KOPIA_CONFIG_PATH
                 value: /work/repository.config
               - name: KOPIA_CACHE_DIRECTORY
                 value: /work/cache
               - name: KOPIA_LOG_DIR
                 value: /work/logs
             command: ["/bin/bash", "-c"]
             args:
               - |
                 set -euo pipefail
                 kopia repository connect filesystem --path=/snapshots --readonly \
                   --override-hostname=cluster --override-username=root \
                   --content-cache-size-mb=500 --metadata-cache-size-mb=500
                 kopia snapshot list --all
                 kopia snapshot verify --verify-files-percent=100 --file-parallelism=4
             volumeMounts:
               - name: work
                 mountPath: /work
               - name: snapshots
                 mountPath: /snapshots
                 readOnly: true
         volumes:
           - name: work
             persistentVolumeClaim:
               claimName: work
           - name: snapshots
             nfs:
               server: <FAST_NAS_SERVER_IP>
               path: <FAST_NAS_PATH_PV>/storage/kopia/snapshots
               readOnly: true
   ```

   Expected: each of the 19 volumes has a snapshot from the last night. More
   sources can exist from removed apps; list them. The verify reads an
   estimated 40 to 50 GB from the NAS and ends with no error. Keep the log:
   it is the reference snapshot list.
   If Kopia reports an invalid password: the value in mise is not the
   repository password. Stop.
   If the connect fails on the read-only mount: stop and report. Do not mount
   read-write without the user's OK.

6. **Agent.** Scratch restores. Do this for `gtd/radicale-data` (512Mi),
   `media/prowlarr-config` (2Gi) and `smarthome/hass-config` (20Gi), one at a
   time. Use the Job from step 5 with these changes: add a scratch PVC of the
   size of the source, mounted read-write at `/data/<namespace>/<pvc>`, and
   replace the two `kopia snapshot` lines with:

   ```sh
   kopia restore --snapshot-time latest /data/<namespace>/<pvc>
   ```

   This is the production restore command without the `rm -rf`.
   Expected: the Job completes and the scratch volume holds the files.

7. **Agent.** Check the radicale restore. Make a sorted checksum list of the
   restored tree. Make the same list of the live volume with one read-only
   `kubectl exec` in the radicale pod. Pass: the lists are equal, except
   files with a change time after the snapshot time.

8. **Agent.** Check the SQLite restores (prowlarr, Home Assistant). Run a Job
   with a Python image that mounts the scratch PVC read-write and opens each
   `*.db` file, so that SQLite replays its journal as the app does at start.
   Pass: `PRAGMA integrity_check` gives `ok` for each file. Compare owner and
   mode of the top-level entries with the live volume (`stat` through one
   read-only `kubectl exec`). Pass: they are equal.

9. **Agent.** Write the results of steps 5 to 8 into the results table.
   Delete the three scratch PVCs. Keep the namespace and the `work` PVC for
   stage C.

### Stage C: restore from B2

10. **User.** In the B2 console, open Application Keys and add a key:
    - Name of Key: `restore-test-kopia`
    - Allow access to Bucket(s): `backup-buvis-home-kopia`
    - Type of Access: Read Only
    - Allow List All Bucket Names: on (S3 clients need it to find the bucket)

    Add a second key `restore-test-cnpg` for bucket `backup-buvis-home-cnpg`
    with the same settings. The console shows each key one time only.

11. **User.** In `cluster-home/`, create one secret for each key. The command
    reads from the terminal, so the key does not go into the shell history.

    ```sh
    kubectl -n restore-test create secret generic b2-kopia-ro --from-env-file=/dev/stdin
    ```

    Paste these two lines with the values of `restore-test-kopia`, then press
    Ctrl-D:

    ```text
    AWS_ACCESS_KEY_ID=<keyID>
    AWS_SECRET_ACCESS_KEY=<applicationKey>
    ```

    Expected: `secret/b2-kopia-ro created`. Do the same for `b2-cnpg-ro` with
    the values of `restore-test-cnpg`.

12. **User.** In the B2 console, read the Lifecycle Settings of both buckets
    and the total size of `backup-buvis-home-kopia`. Write them into the
    results table. A size much larger than 52.9 GB means that old versions
    accumulate.

13. **Agent.** Kopia bucket, read-only. Use the Job from step 5 with these
    changes: no NFS volume, the two keys from secret `b2-kopia-ro` as
    environment variables, and this script:

    ```sh
    set -euo pipefail
    kopia repository connect s3 --bucket=backup-buvis-home-kopia \
      --endpoint=s3.us-west-000.backblazeb2.com --readonly \
      --override-hostname=cluster --override-username=root \
      --content-cache-size-mb=500 --metadata-cache-size-mb=500
    kopia snapshot list --all
    kopia snapshot verify --verify-files-percent=10 --file-parallelism=4
    ```

    On the same day, run the Job of step 5 again without the verify line.
    The NAS repository gets new snapshots at 03:00 UTC and B2 gets them at
    04:00 UTC. Outside the backup window the two lists must be equal.
    Expected: the two snapshot lists are equal. The verify ends with no
    error. Use 100 percent if time permits: about 53 GB of download, no cost.

14. **Agent.** Restore `gtd/radicale-data` from B2 to a new scratch PVC
    (step 6 with the connect command of step 13). On the same day, restore
    it again from the NAS to a second scratch PVC. Pass: the two checksum
    lists are equal.

15. **Agent.** Postgres recovery. Apply the ObjectStore, then the Cluster.
    Take `imageName` from
    `operations/storage/cnpg/databases/buvis-pg-cluster.yaml`.

    ```yaml
    apiVersion: barmancloud.cnpg.io/v1
    kind: ObjectStore
    metadata:
      name: pg-restore-source
      namespace: restore-test
    spec:
      configuration:
        destinationPath: "s3://backup-buvis-home-cnpg"
        endpointURL: "https://s3.us-west-000.backblazeb2.com"
        s3Credentials:
          accessKeyId:
            name: b2-cnpg-ro
            key: AWS_ACCESS_KEY_ID
          secretAccessKey:
            name: b2-cnpg-ro
            key: AWS_SECRET_ACCESS_KEY
        wal:
          compression: gzip
        data:
          compression: gzip
    ---
    apiVersion: postgresql.cnpg.io/v1
    kind: Cluster
    metadata:
      name: pg-restore-test
      namespace: restore-test
    spec:
      instances: 1
      imageName: <same image as buvis-pg-cluster>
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
              barmanObjectName: pg-restore-source
              serverName: buvis-pg-cluster
    ```

    Expected: the cluster becomes healthy.

16. **Agent.** Compare the recovered Postgres with production. Use read-only
    `psql` queries through `kubectl exec` on both sides: the database list,
    the table count for each database (2026-12-05: authentik 244, windmill
    147, linkace 23), the newest row of one busy table for each database.
    Pass: the counts are equal, and the newest row is not older than 60
    minutes before the recovery started (`archive_timeout` is 30 minutes).

17. **Agent. Optional.** Point-in-time recovery. Delete `pg-restore-test`
    and apply it again with `recoveryTarget.targetTime` three days back. Give
    the time with a time zone. Pass: the newest row is at or before that
    time.

18. **Agent.** Write the results of steps 13 to 17 into the results table:
    commands that worked, durations, sizes, deviations.

### Stage D: in-place drill with `buvisctl restore`

This stage deletes the live data of one app and restores it.

19. **Agent.** Check that finding F1 is fixed in
    `buvisctl/commands/restore/`. If it is not fixed, do not do stage D: go
    to step 24. The PRD of step 26 then gets this drill as the acceptance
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

24. **Agent.** Delete namespace `restore-test`. Expected: no PersistentVolume
    of that namespace stays, and Longhorn shows no leftover volume.

25. **User.** Delete the two read-only B2 keys, or keep them for the next
    drill.

26. **Agent.** Write the runbook from the commands that worked. Create the
    PRD from the findings with `/create-prd`. Then remove this plan file.

## Results

| Step | Date | Result | Duration | Notes |
|---|---|---|---|---|
| 1 custody | | | | |
| 5 NAS verify | | | | |
| 6-8 scratch restores | | | | |
| 12 bucket settings | | | | |
| 13 B2 verify | | | | |
| 14 B2 restore | | | | |
| 15-16 Postgres recovery | | | | |
| 17 Postgres point in time | | | | |
| 19-23 in-place drill | | | | |

## Findings to fix (input for a PRD)

Found by reading. Nothing is fixed. Order is by risk.

- [ ] F1. **`buvisctl restore` can empty a volume and not restore it.** The
      job script has no `set -e`, so `rm -rf` runs after a failed repository
      connect (`buvisctl/commands/restore/restore-job-template.j2:24-25`).
      The password comes from the shell with an empty default
      (`restore.py:35`). Outside `cluster-home/` it is empty, and Kopia then
      exits 1. After a failed job the tool still starts the app
      (`restore.py:45-57`). A restore that fails in the middle reports
      success. Fix: fail fast, check that the snapshot exists before the
      delete, stop when the job fails.
- [ ] F2. **The Kopia server has no authentication.** It runs with
      `--insecure --without-password` on `0.0.0.0:80` and has a LoadBalancer
      IP (`operations/storage/kopia/helmrelease.yaml:72-89`). Kopia's text
      for this mode: "exposes full repository and control API to the network
      without authentication". Kopia refuses it from 0.23.0. The authentik
      login covers only the ingress. No NetworkPolicy exists. Nothing in git
      uses the LoadBalancer IP.
- [ ] F3. **Maintenance has more than one runner.** All clients connect as
      `root@cluster`, the maintenance owner. Kopia's maintenance lock is a
      local file for each client. The UI server runs the daily schedule
      (inferred from the run history) and the `kopia-maintenance` CronJob
      runs `--full` every third day. Both start within seconds of 06:00 UTC.
      Kopia needs one runner "for correctness reasons". No damage is known.
      Fix: one owner identity that only the CronJob uses.
- [ ] F4. **Nothing verifies the repository.** Kopia docs: verify 100
      percent monthly or 1 percent daily. Step 5 is the first verification.
- [ ] F5. **The Kopia build is from 2024-04-12.** Renovate cannot update it:
      the tag is a date and `.github/renovate/allowedVersions.json` permits
      only `<999`. Latest is 0.23.1 (2026-06-16), which fixes a race that
      can lose data (not confirmed that the 2024 build is affected). Upgrade
      traps: the F2 flags are refused from 0.23.0, and LZ4 support is gone
      (the policy here is zstd). Run step 5 before and after an upgrade.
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
      reaches B2 at the next sync. What survives depends on the bucket
      lifecycle setting (step 12). A re-created NAS repository has a new ID
      and Kopia then refuses to sync, but F6 hides that refusal.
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
      default is `default`, not an error.
- [ ] F14. **Sync log noise.** Kopia cache directories are inside the
      repository path. The sync lists their files as blobs and skips them
      ("ignoring BLOB not found: cache..."). The counts in the log are too
      high. Move the caches out of the repository path.

## Out of scope

- A full rebuild in isolation from git, the SOPS key and B2 only. It needs
  its own PRD. Hazard: a second cluster on the same git takes the same
  service IPs, writes snapshots of empty volumes into the live Kopia
  repository and points Postgres at the live archive.
- Backup of the NAS shares.

## Sources

- Kopia source, tag v0.17.0: `cli/command_repository_sync.go`,
  `cli/command_restore.go`, `cli/command_repository_connect.go`,
  `cli/app.go`, `cli/password.go`, `cli/command_snapshot_verify.go`,
  `repo/maintenance/maintenance_run.go`, `repo/blob/sharded/sharded.go`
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

## Unresolved questions

1. Do the Kopia password, the SOPS PGP private key and the B2 second factor
   exist outside the house (step 1)?
2. Which lifecycle setting do the two buckets have, and how large is
   `backup-buvis-home-kopia` in the console (step 12)?
3. Is 7 days of Postgres history sufficient? Must Postgres get a second
   backup through Kopia (F8)?
4. Does something outside git use the Kopia LoadBalancer IP (F2)?
5. Which app is acceptable for the in-place drill (step 20)?
6. Where must the runbook be (step 26)? Proposal: `docs/runbooks/restore.md`.
7. Is a full rebuild rehearsal necessary, and on which hardware?
