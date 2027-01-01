# Shared Postgres (understairs)

Two CloudNativePG instances in namespace `databases`, one database and role per app:

| Instance | Databases | Backups kept |
|---|---|---|
| `pg-critical` | vaultwarden, netbox | 30 days |
| `pg-apps` | bookorbit, jellystat, linkwarden, open_webui, reactive_resume, readeck | 7 days |

Apps connect to `<instance>-rw.databases.svc.cluster.local:5432`. Each role can reach only the database that has its own name (`pg_hba`). Passwords are generated into the Secrets `role-<app>`.

## Backups

CronJob `postgres-backup` runs `pg_dump` on every database at 03:00 Europe/Rome and copies the dumps to the NAS (`/volume1/backups/understairs/postgres`), then to the OCI bucket `understairs-postgres`. That is the only upload of the day, capped at 250 KiB/s. There is no WAL archiving, so a restore goes back to the last dump: up to 24 hours can be lost.

Old dumps are pruned only after a night where everything worked. `postgres-backup-check` runs at 05:30 and alerts the ntfy topic `k8s-backup` if the bucket has no fresh `last-success` marker.

### Turning backups on

Both CronJobs are suspended until these exist:

1. The bucket: apply `configs/blacksd/object-storage` in `cloud-infra`.
2. The NFS export: allow `minipc1` on the NAS share `backups`, and create `understairs/postgres` in it, writable by `k8s-nfs` (1027:100).
3. The Secret `postgres-backup-credentials`, as `overlays/understairs/backup-credentials.sops.yaml` and listed in `kustomization.yaml`:

   ```yaml
   apiVersion: v1
   kind: Secret
   metadata:
     name: postgres-backup-credentials
     namespace: databases
   stringData:
     aws_access_key_id: # terragrunt output -json s3_credentials
     aws_secret_access_key:
     ntfy_token: # the understairs token of ntfy user k8s
   ```

Then set `suspend: false` on both CronJobs, and run one by hand. Don't move any app here before a restore has been tested.

```sh
kubectl -n databases create job --from=cronjob/postgres-backup backup-manual
```

A manual run uploads too.

## Restoring one database

Stop the app, then restore as the `postgres` superuser from inside the instance. Superuser rights are needed for extensions such as pgvector.

```sh
kubectl -n databases exec -i pg-apps-1 -c postgres -- \
  pg_restore -U postgres -d readeck --clean --if-exists --exit-on-error < readeck-<date>.dump
```

## Adding an app

1. Copy a file in `overlays/understairs/databases/` and add it to `kustomization.yaml`.
2. Add the role to `managed.roles` of the instance. Role and database need the same name.

The nightly backup picks up new databases by itself.
