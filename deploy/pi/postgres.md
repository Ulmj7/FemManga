# Switch the Pi from SQLite to PostgreSQL

The API keeps its HTTPS address and media volume. The PostgreSQL 17 database lives in `novelle-postgres-data` on a private Compose network. Plan for up to **30 minutes of downtime**. Measure an off-Pi backup transfer and a restore using a realistic copy before scheduling the switch. Set a rollback deadline that leaves time to bring SQLite back within that window.

## Prepare the Pi

1. Finish the read-only inventory as `novelle-runner`. Record the running API image ID and Git SHA, rootless Docker context, mounts, database schema and row counts, library size, free disk space, and health. Confirm the SQLite file is `/var/lib/novelle/novelle.sqlite3` and that `novelle-library` is the mounted volume. Check for other writers, timers, queued Actions runs, and extra routes to the API. Resolve any differences before scheduling maintenance.
2. Review the candidate on the private `Ulmj7/NovelleDeploy` repository. Run the workflow against the migration branch with **Deploy** unchecked. Save the candidate SHA and the runtime image ID reported by the SQLite smoke test. The test job also runs the PostgreSQL suites and smoke test on the ARM64 runner.
3. Work from a reviewed checkout on the Pi outside the runner’s replaceable Actions directory. Run the commands as `novelle-runner` with rootless Docker. Install the release gate **before** the candidate reaches private `main`. Wait for the previous workflow’s queued or running deployments to finish before publishing the gated workflow. Private `main` must point to the reviewed candidate at cutover.

```bash
bash deploy/pi/novelle-ops init
bash deploy/pi/novelle-ops status
```

An existing gate can be reused. Check that it records `sqlite`, turn auto-deploy off with `bash deploy/pi/novelle-ops auto-deploy off`, and verify the live API is still SQLite. Create the separate secret files once. The protected parent directory keeps the files private while allowing rootless-mapped container users to read them.

```bash
export NOVELLE_SECRETS_DIR="$HOME/.config/novelle"
install -d -m 700 "$NOVELLE_SECRETS_DIR"
chmod 700 "$NOVELLE_SECRETS_DIR"
(
    set -euo pipefail
    set -o noclobber
    umask 022
    for secret in pg_bootstrap_password pg_migrator_password pg_app_password pg_viewer_password pgadmin_password; do
        openssl rand -hex 32 > "$NOVELLE_SECRETS_DIR/$secret"
    done
)
```

If some files already exist, review which are missing and create only those. The approved files must be readable inside their respective containers. PostgreSQL only applies the initial bootstrap password when initializing an empty volume.

## Rehearse before scheduling downtime

Run the suites and smoke test with the reviewed test and runtime images.

```bash
docker run --rm --network none "$TEST_IMAGE"
bash deploy/pi/ci-postgres suites "$TEST_IMAGE"
NOVELLE_IMAGE="$CANDIDATE_IMAGE" bash deploy/pi/ci-postgres smoke
```

For the cutover drill, use a separate project with `deploy/pi/compose.rehearsal.yaml`, private networks, and synthetic secret files in a separate directory. Set `NOVELLE_REHEARSAL_PROJECT` to a unique project name and pass the same name with `-p`. Resolve `config --format json` and check that every volume and network is unique to that project, all secret paths belong to its directory, and there are no ports or external volumes. The CI smoke test checks this automatically for its own project. Generate a sample library through the API with `server/make_test_library.py` using the test image. For a size and timing rehearsal, use only a separately approved copy of the library. Restore into an empty rehearsal volume, then practice the archive, dry run, committed import, dump, restore, verification and pre-write rollback below. Use `-p` and the rehearsal overlay for every rehearsal Compose command, and use only the scratch volume names in explicit Docker commands. Never run cleanup against live volumes.

## Record the release and the last SQLite image

In a fresh Bash session in the reviewed checkout, set `TESTED_IMAGE_ID` to the exact image ID saved from the trusted workflow. The container image must be present locally on the Pi.

```bash
set -euo pipefail
umask 077
sha=$(git rev-parse HEAD)
export NOVELLE_IMAGE="novelle-api:$sha"
test "$(docker image inspect --format '{{.Id}}' "$NOVELLE_IMAGE")" = "$TESTED_IMAGE_ID"
pg=(docker compose -p novelle -f compose.yaml -f compose.postgres.yaml)
verify=("${pg[@]}" -f deploy/pi/compose.verify.yaml)
"${pg[@]}" config --quiet
"${pg[@]}" pull db
bash deploy/pi/novelle-ops status

stamp=$(date -u +%Y%m%dT%H%M%SZ)
backup="$HOME/novelle-ops/backups/$stamp"
install -d -m 700 "$HOME/novelle-ops/backups"
mkdir -m 700 "$backup"
cid=$(docker ps -q --filter label=com.docker.compose.project=novelle \
    --filter label=com.docker.compose.service=api)
test -n "$cid" && [[ "$cid" != *$'\n'* ]] || { echo 'Expected exactly one running API'; exit 1; }
old_image=$(docker inspect --format '{{.Image}}' "$cid")
old_tag=$(docker inspect --format '{{.Config.Image}}' "$cid")
old_sha=${old_tag#novelle-api:}
[[ $old_tag == novelle-api:* && $old_sha =~ ^[0-9a-f]{40}$ ]]
docker image tag "$old_image" "novelle-api:pre-postgres-$stamp"
git show "$old_sha:compose.yaml" > "$backup/compose.sqlite.yaml"
printf '%s\n' "$old_sha" "$old_image" "$old_tag" > "$backup/previous-image.txt"
test "$(docker volume inspect novelle-library --format '{{.Name}}')" = novelle-library
docker inspect --format '{{range .Mounts}}{{println .Name .Destination .RW}}{{end}}' "$cid"
df -h "$backup"
```

Save any live Compose overrides and compatible runtime settings privately alongside the old Compose file. Verify the image tag, mounts and exact previous configuration against the inventory. Check that the current stack and independent backup destination have enough free space. Fetch the tested images and pre-stage the restore project before downtime starts.

## Stop writes and make the final SQLite backup

Get explicit approval to begin downtime. Gate Cloudflare and Tailscale access as agreed with the operator. Confirm any older deploy path is paused. Keep the durable maintenance flag on through the entire switch, including verification and any failed attempt.

```bash
bash deploy/pi/novelle-ops maintenance on "PostgreSQL cutover $stamp"
exec 9>>"$HOME/novelle-ops/state/lock"
flock --nonblock 9
docker stop --time 60 "$cid"
test -z "$(docker ps -q --filter volume=novelle-library)"

docker run --rm --network none --user 0 \
    --mount type=volume,source=novelle-library,target=/source,readonly \
    --entrypoint tar "$old_image" -C /source -cpf - . > "$backup/library.tar.partial"
tar -tf "$backup/library.tar.partial" >/dev/null
mv "$backup/library.tar.partial" "$backup/library.tar"
mkdir -m 700 "$backup/extracted"
tar --no-same-owner -xf "$backup/library.tar" -C "$backup/extracted"

python3 - "$backup" <<'PY'
import sqlite3
import sys
from contextlib import closing
from pathlib import Path

root = Path(sys.argv[1]).resolve()
source = root / "extracted" / "novelle.sqlite3"
snapshot = root / "novelle-consistent.sqlite3"
if not source.is_file() or snapshot.exists():
    raise SystemExit("Expected the extracted SQLite file and an unused snapshot path")
with closing(sqlite3.connect(source)) as live_copy, closing(sqlite3.connect(snapshot)) as target:
    live_copy.backup(target)
with closing(sqlite3.connect(snapshot.as_uri() + "?mode=ro", uri=True)) as db:
    if db.execute("PRAGMA integrity_check").fetchall() != [("ok",)]:
        raise SystemExit("SQLite integrity check failed")
    if db.execute("PRAGMA foreign_key_check").fetchone() is not None:
        raise SystemExit("SQLite foreign key check failed")
print("SQLite integrity and foreign keys verified")
PY

(cd "$backup" && sha256sum library.tar novelle-consistent.sqlite3 > sqlite.sha256 && sha256sum -c sqlite.sha256)
```

Transfer the archive, snapshot and checksum file to the agreed encrypted independent storage, then verify the checksums there. Restore the library archive to a fresh scratch volume and check ownership, SQLite integrity, and media contents before proceeding. Record the result and keep the original library offline. If recovery or verification exceeds the rollback deadline, restore SQLite service before attempting the switch again.

## Import the final snapshot

Start only the database. Confirm `novelle-postgres-data` is the intended new, empty data volume. Reusing a database from an earlier attempt requires review. Provision the roles and use Alembic to create the schema.

```bash
"${pg[@]}" up -d --wait --wait-timeout 120 db
db_cid=$("${pg[@]}" ps -q db)
test "$(docker inspect --format '{{range .Mounts}}{{if eq .Destination "/var/lib/postgresql/data"}}{{.Name}}{{end}}{{end}}' "$db_cid")" = novelle-postgres-data
"${pg[@]}" run -T --rm --no-deps dbadmin provision
"${pg[@]}" run -T --rm --no-deps dbadmin migrate
"${pg[@]}" run -T --rm --no-deps dbadmin check --as app > "$backup/empty-postgres.json"
```

Review `empty-postgres.json`. It must show database `novelle`, role `novelle_app`, the expected Alembic revision, and zero rows in every application table. Run the importer as root inside rootless Docker so the protected host snapshot is readable. The snapshot and media mount are read-only.

```bash
source_sha=$(sha256sum "$backup/novelle-consistent.sqlite3" | cut -d ' ' -f 1)
import_snapshot=("${pg[@]}" run -T --rm --no-deps --user 0
    --volume "$backup/novelle-consistent.sqlite3:/tmp/novelle-consistent.sqlite3:ro"
    dbadmin import --source /tmp/novelle-consistent.sqlite3
    --media /var/lib/novelle/media --code-sha "$sha")
"${import_snapshot[@]}" > "$backup/import-dry-run.json"
```

Review the dry-run JSON before committing. Require `result: ok`, `committed: false`, matching counts, primary keys and row digests, zero referenced media problems, and an explanation for any legacy defaults or absent tables. Use the snapshot checksum and target database name to confirm the approved import.

```bash
"${import_snapshot[@]}" --execute --confirm-target novelle \
    --confirm-source-sha256 "$source_sha" > "$backup/import-committed.json"
"${pg[@]}" run -T --rm --no-deps dbadmin check --as app > "$backup/imported-postgres.json"
```

Require `committed: true`, the same row/media results as the dry run, and matching live PostgreSQL counts. Stop on any discrepancy. A failed transaction leaves the target empty. An already committed import is deliberately refused on retry.

## Verify the PostgreSQL dump on a separate cluster

The official image allows the bootstrap role through the local Unix socket inside the database container. These commands run from that container without a TTY. Never run a restore against the production database.

```bash
"${pg[@]}" exec -T --user postgres db pg_dump -w -U novelle_bootstrap -d novelle -Fc \
    > "$backup/novelle.dump.partial"
"${pg[@]}" exec -T --user postgres db pg_restore --list < "$backup/novelle.dump.partial" > "$backup/novelle.dump.list"
mv "$backup/novelle.dump.partial" "$backup/novelle.dump"
(cd "$backup" && sha256sum novelle.dump > postgres.sha256 && sha256sum -c postgres.sha256)
```

Use a fresh isolated rehearsal project with the same pinned PostgreSQL image. Set `restore_secrets` to a protected directory containing separate synthetic secret files. Check the resolved configuration as described in the rehearsal section. Provision roles so the archive can restore ownership and grants. Start with an empty restore database.

```bash
restore_project="novelle-restore-$stamp"
restore=(env NOVELLE_REHEARSAL_PROJECT="$restore_project" NOVELLE_SECRETS_DIR="$restore_secrets"
    docker compose -p "$restore_project" -f compose.yaml -f compose.postgres.yaml
    -f deploy/pi/compose.rehearsal.yaml --profile ops)
"${restore[@]}" config --format json
"${restore[@]}" up -d --wait --wait-timeout 120 db
"${restore[@]}" run -T --rm --no-deps dbadmin provision
"${restore[@]}" exec -T --user postgres db pg_restore -w -U novelle_bootstrap -d novelle \
    --exit-on-error --single-transaction < "$backup/novelle.dump"
"${restore[@]}" run -T --rm --no-deps dbadmin check --as app > "$backup/restored-postgres.json"
diff -u "$backup/imported-postgres.json" "$backup/restored-postgres.json"
```

Verify an encrypted off-Pi copy of the PostgreSQL dump and its checksum. A dump contains one database. The role setup and media archive are needed to recover the whole service. [PostgreSQL dump documentation](https://www.postgresql.org/docs/17/app-pgdump.html) · [PostgreSQL restore documentation](https://www.postgresql.org/docs/17/app-pgrestore.html)

## Verify the candidate and approve opening writes

Use the verification overlay to start the candidate on Pi loopback port `8766` with read-only transactions and a read-only library mount. Keep Cloudflare and Tailscale gated, with `8765` still offline.

```bash
"${verify[@]}" up -d --no-build --pull never --no-deps --wait --wait-timeout 90 api
curl --fail --silent --show-error --max-time 10 http://127.0.0.1:8766/api/health
"${verify[@]}" exec -T api python - <<'PY'
from sqlalchemy import text
from database import BACKEND, engine

assert BACKEND == "postgresql"
with engine.connect() as db:
    assert db.execute(text("SHOW transaction_read_only")).scalar_one() == "on"
    assert db.execute(text("SELECT current_database()")).scalar_one() == "novelle"
PY
```

Compare the catalog, seven-day schedule, Home layout and representative media responses to the pre-cutover baseline. Check response MIME types, cover and page content, and the logs. Use a protected existing session if an authenticated read is necessary. Sign-in, refresh, uploads, views and orders write data. Test those with disposable accounts during rehearsal. Obtain the operator’s explicit approval to open writes.

```bash
"${verify[@]}" stop api
flock -u 9
exec 9>&-
bash deploy/pi/novelle-ops backend postgresql
"${pg[@]}" up -d --no-build --pull never --no-deps --force-recreate --wait --wait-timeout 90 api
curl --fail --silent --show-error --max-time 10 http://127.0.0.1:8765/api/health
bash deploy/pi/check-boot
```

The regular Compose configuration replaces the verification container and enables writes at `8765`. Confirm local health before reopening external access. Treat the PostgreSQL database as authoritative as soon as any writes are accepted. Reopen the existing HTTPS routes, check public health and Android on mobile data, and confirm a controlled Admin change reaches the reader. Clear maintenance with `bash deploy/pi/novelle-ops maintenance off`. Enable `bash deploy/pi/novelle-ops auto-deploy on` once the operator approves. Verify a controlled Pi reboot later, including the API, database, tunnel and runner. Rotate the previously exposed Cloudflare token before public distribution.

## Recover before the first PostgreSQL write

Keep external access gated and automatic deployment off. Stop the candidate API and preserve its PostgreSQL volume. If the maintenance shell is still holding file descriptor 9, keep the lock during inspection and release it before running a `novelle-ops` command that needs it. Verify the original library still matches the archive. If it changed, restore the verified archive into a fresh rollback volume, check ownership and integrity, and use a reviewed copy of the previous Compose config that points to that verified volume.

Use the captured previous Compose file and any captured overrides. With the same `stamp` and `backup` values as the snapshot step, restart the old image using SQLite.

```bash
rollback=(docker compose -p novelle -f "$backup/compose.sqlite.yaml")
NOVELLE_IMAGE="novelle-api:pre-postgres-$stamp" "${rollback[@]}" up -d \
    --no-build --pull never --no-deps --force-recreate --wait --wait-timeout 90 api
curl --fail --silent --show-error --max-time 10 http://127.0.0.1:8765/api/health
```

Check the SQLite catalog and representative media. Once the lock is released, set `bash deploy/pi/novelle-ops backend sqlite` while maintenance is still on. Reopen traffic after approval, then clear maintenance and keep automatic deployment off while investigating.

## Recover after PostgreSQL writes

Gate traffic and pause deploys. Preserve a new PostgreSQL dump and a matching media archive. Fix forward, or use a previously tested image that explicitly supports the current PostgreSQL schema. Returning to SQLite at this point requires a separate approved migration that reconciles the new PostgreSQL rows and changed media. Keep the original library and both database backups.

## Operate PostgreSQL

- Follow the dump and restore steps above for regular backup drills. Coordinate the database dump with a media snapshot for a recoverable pair and keep encrypted copies off the Pi. Preserve the role setup and secret files separately. Agree on retention with the operator.
- Monitor API health, PostgreSQL connections and locks, storage and WAL growth, backup freshness, and runner health. After PostgreSQL minor updates or changes to the Pi services, verify a controlled restart.
- Start pgAdmin with `docker compose -p novelle -f compose.yaml -f compose.postgres.yaml --profile pgadmin up -d --no-deps pgadmin` after setting `NOVELLE_PGADMIN_EMAIL` to the intended login. On the laptop, use `ssh -N -L 5050:127.0.0.1:5050 pi-remote` and open `http://127.0.0.1:5050`. Connect to `db:5432`/`novelle` as `novelle_viewer`. That role cannot see user or login tables. Keep port `5050` private and stop pgAdmin when it is no longer needed.
