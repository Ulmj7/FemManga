# Deploy Novelle with Docker Compose on the Raspberry Pi

The public source stays at `Ulmj7/FemManga`. The runner registers with the separate private `Ulmj7/NovelleDeploy` repository. Publish reviewed commits to both repositories from your laptop. A push to private `main` runs the API tests and deploys the Docker image on the Pi using zero GitHub-hosted minutes.

## Publish to both repositories

Verify `Ulmj7/NovelleDeploy` has visibility **Private**. For the first push, use an empty repository or reconcile any existing commits before publishing. From the laptop, commit only the Compose file, Dockerfile and Docker ignore file, the deployment workflow, and this guide. Keep local database files, credentials, and Vercel edits out of the commit. Merge any Novelle feature changes you want deployed into `main` before publishing it.

Set up a `publish` remote once. It pushes to both repositories using your normal GitHub authentication. The existing `origin` still fetches from the public repository.

```bash
git remote add publish https://github.com/Ulmj7/FemManga.git
git remote set-url --add --push publish https://github.com/Ulmj7/FemManga.git
git remote set-url --add --push publish https://github.com/Ulmj7/NovelleDeploy.git
git config branch.main.pushRemote publish
git push publish main
```

Subsequent plain `git push` from local `main` goes to both remotes when `main` tracks `origin/main`. A GitHub web merge or a push directly to `origin` updates only the public repository. Pull it into local `main` and publish it to both, or push the reviewed commit directly to private `main`. Review both results of each dual push because one remote may succeed when the other rejects it.

## Install and register the Pi runner

Connect over the existing Tailscale SSH alias `ssh pi-remote`. Confirm `uname -m` prints `aarch64`. Install [Docker Engine and the Compose plugin for Ubuntu](https://docs.docker.com/engine/install/ubuntu/) from the official repository if they are missing.

Create a dedicated non-administrator Linux account and use [Rootless Docker](https://docs.docker.com/engine/security/rootless/) under that account. This keeps the runner off the root-owned Docker socket. The runner account should own its Docker data and volumes. If other projects need separation, give them separate runner accounts and rootless engines.

```bash
# Run from your SSH administrator account on the Pi.
sudo apt install git curl uidmap docker-ce-rootless-extras
sudo adduser --disabled-password --gecos '' novelle-runner
sudo loginctl enable-linger novelle-runner
sudo -iu novelle-runner
export XDG_RUNTIME_DIR="/run/user/$(id -u)"
export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"
dockerd-rootless-setuptool.sh install
systemctl --user enable --now docker.service
docker info --format '{{json .SecurityOptions}}'
docker compose version
```

If the setup tool reports a rootful Docker daemon already running, follow its instructions for `--force` to keep that existing daemon running alongside the separate rootless engine. Check that `docker info` includes `rootless` in the runner account before continuing.

In the private GitHub repo open **Settings → Actions → Runners → New self-hosted runner**. Select **Linux** and **ARM64**. Run its generated download, checksum and registration commands under `novelle-runner`. Add `--labels novelle-pi` to the generated `./config.sh` command. Keep the one-time registration token in that terminal. Then exit to the Pi administrator shell and install the runner service for the dedicated account.

```bash
exit
cd /home/novelle-runner/actions-runner
sudo ./svc.sh install novelle-runner
sudo ./svc.sh start
sudo ./svc.sh status
```

If the installation directory differs, use the directory where you ran `config.sh`. In the GitHub **Actions** tab, look for **Deploy Novelle to the Raspberry Pi** after pushing to private `main`. A manual run from private `main` also works. The workflow tests the API against temporary data, builds a commit-tagged image, waits for the service health check, and restores the previous image if the new service fails that check. The API may briefly restart during each deployment. If the earlier timer setup is running on this Pi, stop its timer and API before the first Compose deployment so port `8765` is available.

## Keep Novelle running after a reboot

Four things must start on their own when the Pi boots or regains power:

- **The runner account's services.** Rootless Docker runs as that account's service, so the account needs lingering. Run `sudo loginctl enable-linger novelle-runner`.
- **Rootless Docker.** Run `systemctl --user enable docker.service` as the runner account.
- **The API container.** `compose.yaml` sets `restart: unless-stopped`, so Docker starts the container again. A container stopped with `docker stop` stays stopped until the next deployment.
- **Tailscale and the runner.** Run `sudo systemctl enable tailscaled`. `tailscale serve --bg` keeps its proxy across reboots, and `svc.sh install` enables the runner service.

Run `bash deploy/pi/check-boot` as the runner account to check all four. Each deployment runs it too, and the workflow fails when any item is missing. To test the setup, run `sudo reboot`, wait about a minute, and check `curl --fail http://127.0.0.1:8765/api/health` without logging in as the runner account.

## Bring the existing library over

The Docker volume `novelle-library` holds the current FastAPI server's SQLite database and media. Both survive application rebuilds. PostgreSQL support and a data migration are separate from this first deployment. Back up the volume before database schema changes. Image rollback uses the same database and media.

For an existing library, take a consistent snapshot of `server/data/` with the existing FastAPI server stopped. Transfer the snapshot to the Pi, then run the following as `novelle-runner` before first deployment. `novelle-api:local` can be built with `docker compose build api` from a checkout of this repository. Use an empty volume when restoring a snapshot.

```bash
docker volume create novelle-library
tar -C /path/to/library-snapshot -cf - . | docker run --rm -i \
  --user 0 --mount type=volume,source=novelle-library,target=/var/lib/novelle \
  --entrypoint sh novelle-api:local \
  -ec 'test -z "$(ls -A /var/lib/novelle)" && tar -xf - -C /var/lib/novelle && chown -R 10001:10001 /var/lib/novelle'
```

After deployment, check `curl --fail http://127.0.0.1:8765/api/health` on the Pi. For a fresh library, create an administrator from a checkout with `docker compose exec api python manage.py create-admin you@example.com`. The command prompts for a password inside the terminal.

## Give the reader a stable HTTPS address

The Compose port is bound to loopback. Use Tailscale for private access. For teacher access without Tailscale, configure a [Cloudflare Tunnel](https://developers.cloudflare.com/tunnel/get-started/) public HTTPS hostname with `http://127.0.0.1:8765` as the origin. Keep this origin on loopback because Uvicorn accepts proxy headers in this topology. Verify `/api/health` and that the catalog returns usable HTTPS media URLs before sharing the APK. Cloudflare Free has a [100 MB request-body limit](https://developers.cloudflare.com/network/maximum-upload-size/); larger Admin uploads need the private Tailscale route or a separate upload solution.

Build the Android APK from the laptop with the Pi's HTTPS hostname. Hosted mode enables Novelle's Admin and reader features and requires an HTTPS API address. For private access, run `sudo tailscale serve --bg http://127.0.0.1:8765` on the Pi and use the URL it prints. Phones using that URL must be connected to the same Tailscale network.

```bash
flutter build apk --debug --flavor staging \
  --dart-define=APP_ENV=hosted \
  --dart-define=API_BASE_URL=https://novelle.example.com/api
```
