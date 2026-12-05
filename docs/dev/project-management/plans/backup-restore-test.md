# Plan: backup restore test (cluster-home)

Status: not started. No restore has run.

- 2026-12-05: stored at the user's request (restore from B2).
- 2026-12-05: updated at the user's request. The Kopia tests are part of the
  plan and run first.
- 2026-12-05: open questions addressed at the user's request. See
  "Decisions" and "Resolved questions".

Each test stage (B, C, D) needs the user's go-ahead before its first step.
No stage starts while "Unresolved questions" has an entry.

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

The Kopia repository holds 26 sources (server log, 2026-12-05), all as
`root@cluster`: the 19 volumes and 7 from removed volumes
(`gtd/baikal-config`, `gtd/baikal-data`, `gtd/baikal-db`, `gtd/linkace-db`,
`gtd/xandikos-data`, `media/tdarr-data`, `security/authentik-db`). No other
machine writes to the repository.

Restore tooling: `buvisctl restore` (NAS repository, in place, one PVC).
Nothing for B2. Nothing for Postgres. The published procedure for a planned
rebuild is `src/cluster/recreate.md` in buvis/docs (docs.buvis.net). It is
stale (finding F16).

The cluster has one control plane node (finding F15).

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

   Expected: 26 sources (see "What exists"). Each of the 19 volumes has a
   snapshot from the last night. The verify reads an estimated 40 to 50 GB
   from the NAS and ends with no error. Keep the log: it is the reference
   snapshot list.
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

12. **User.** In the B2 console, read the total size and the encryption
    setting of both buckets. Write them into the results table. The
    lifecycle setting is known: both buckets keep all versions (user,
    2026-12-05). The size of `backup-buvis-home-kopia` above 52.9 GB is the
    volume of the hidden old versions.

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

26. **Agent.** Write the runbook from the commands that worked, at the
    place of decision D2. Create the PRD from the findings and from
    decisions D1 to D3 with `/create-prd`. Then remove this plan file.

## Results

| Step | Date | Result | Duration | Notes |
|---|---|---|---|---|
| 1 custody | 2026-12-05 | Pass | | SOPS key: yes. Kopia password: yes. B2 login: yes. Answer of the user, not tested. |
| 5 NAS verify | | | | |
| 6-8 scratch restores | | | | |
| 12 bucket settings | | | | |
| 13 B2 verify | | | | |
| 14 B2 restore | | | | |
| 15-16 Postgres recovery | | | | |
| 17 Postgres point in time | | | | |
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
      success. Fix: fail fast, check that the snapshot exists before the
      delete, stop when the job fails.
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
      default is `default`, not an error.
- [ ] F14. **Sync log noise.** Kopia cache directories are inside the
      repository path. The sync lists their files as blobs and skips them
      ("ignoring BLOB not found: cache..."). The counts in the log are too
      high. Move the caches out of the repository path.
- [ ] F15. **One control plane node, and no etcd backup.** `buvis-master`
      is the only control plane node. That is a decision
      (`src/cluster/high-availability.md` in buvis/docs). No etcd backup
      exists (user, 2026-12-05; repo and CronJob list). The volume data is
      on the data disks of the workers. Longhorn keeps its index of that
      data in etcd.
      - Control plane VM lost, workers intact: the data stays on the disks,
        but without etcd Longhorn cannot use it. The recovery is a rebuild
        from git and a restore of all volumes (up to 24 hours lost) and of
        Postgres. With a recent etcd snapshot,
        `talosctl bootstrap --recover-from` brings the cluster and the
        volumes back with current data.
      - House lost: an etcd snapshot does not help. Git holds the cluster
        state.

      Fix: an etcd snapshot every few hours, stored on the NAS and
      encrypted in B2, with a copy of the control plane machine config
      (`generated-config/controlplane.yaml`, which is only on the
      workstation). Talos needs the same secret material so that the
      workers join the recovered control plane. Test the recovery in a
      throwaway Talos cluster. Limit from the Longhorn documentation: copies
      that Longhorn rebuilt after the snapshot need manual work, so the
      snapshot must be recent. Not tested here.
- [ ] F16. **The published rebuild procedure is stale.**
      `src/cluster/recreate.md` in buvis/docs names the commands
      `backup-pvcs`, `recreate-backup-jobs`, `restore-pvcs` and
      `trigger-outpost-creation`. They are not in buvis/clusters (files,
      ignored files, history), buvis/docs, buvis/gems or the tracked
      dotfiles. The page lists app backups for baikal (replaced by radicale)
      and linkace (now in Postgres). It has no Postgres recovery and no B2
      path. It assumes a fresh backup and a live NAS. No tool restores all
      volumes in one run.
- [ ] F17. **Postgres backups have no encryption setting.** The ObjectStore
      sets no `encryption`, so the protection is the B2 access control and
      the bucket default. The Kopia backups are encrypted with the
      repository password. Check the bucket encryption setting in step 12.
- [ ] F18. **14 of 27 Longhorn volumes have all copies on one Proxmox
      host.** The control plane and workers 01 to 03 are on higgs. Workers
      04 to 07 are on feynman. No node has a zone label, so Longhorn cannot
      spread the copies over the two hosts (measured 2026-12-05). A loss of
      higgs loses these 14 volumes and the control plane. A loss of feynman
      loses no volume. Fix: label each node with its host as zone, so that
      Longhorn keeps a copy on each host. One copy of each volume is about
      306 GiB nominal; feynman has 680 GB. Not checked against the Longhorn
      scheduling limits.

## Out of scope

- A full rebuild rehearsal. See decision D3. Hazard of each rehearsal next
  to production: a second cluster on the same git takes the same service
  IPs, writes snapshots of empty volumes into the live Kopia repository and
  points Postgres at the live archive.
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
- buvis/docs (docs.buvis.net): `src/cluster/recreate.md`,
  `src/cluster/high-availability.md`
- <https://docs.siderolabs.com/talos/v1.13/build-and-extend-talos/cluster-operations-and-maintenance/disaster-recovery.md>
- <https://documentation.suse.com/cloudnative/storage/latest/en/snapshots-backups/restore-cluster-rancher-snapshot.html>
- <https://longhorn.io/kb/restoring-data-from-an-orphaned-replica-directory/>

## Decisions (2026-12-05)

The agent made these decisions. Each one is reversible and changes no step
of the tests. The user can change a decision: tell the agent.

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
- **D. A and B together. Recommended, decided.** A is one line. B removes
  the single point of failure. The two cover different faults. The work
  goes into the PRD of step 26.

### D2. Place of the runbook (question 6)

Facts: buvis/clusters has no user documentation. Its README points to
docs.buvis.net. That site is the repo buvis/docs on GitHub Pages, so it
stays readable when the cluster is down. It holds the rebuild procedure
`src/cluster/recreate.md`.

- **A. buvis/docs: a new page `src/cluster/restore.md`, and a repair of
  `recreate.md` (F16). Recommended, decided.** Good: the existing place for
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
destroy, bootstrap, restore). It assumes a fresh backup and a live NAS, and
its restore commands are not found (F16). The cluster runs on two Proxmox
hosts (higgs, feynman). feynman was 3.5 times oversubscribed in 2026-08, so
no spare capacity for a second cluster is known. Stages B and C prove the
data path. They do not prove a bootstrap from git with the SOPS key only.

- **A. No separate rehearsal now. Repair the rebuild procedure on paper:
  compare `recreate.md` with the repo of today and add the disaster branch
  (no fresh backup, NAS lost, B2 only). Use the next planned rebuild as the
  rehearsal. Recommended, decided.** Good: no hardware and no risk; it
  closes the known gaps (F16, F12) first. Bad: a paper check proves no
  bootstrap and no duration. Ugly: the first real run of the repaired
  procedure is on production.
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
   in step 20.
6. **Place of the runbook**: decision D2.
7. **Full rebuild rehearsal**: decision D3.
8. **Backup of the control plane state** (new, F15): none. No etcd backup
   exists (user, 2026-12-05). The agent takes this as: no backup of the VM
   either. The agent cannot read the Proxmox backup jobs (SSH from its
   sandbox is refused). The fix is in F15; it does not change a test step.

## Seen outside the scope (2026-12-05)

- CronJobs `media/tqm-cleanup` and `media/tqm-tagging`: last success
  2026-05-04. `media/tqm-orphan` and `security/outpost-restart`: no success
  on record. Cause not checked.

## Unresolved questions

None (2026-12-05). All eight questions are in "Resolved questions".
