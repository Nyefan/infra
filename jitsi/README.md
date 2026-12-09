## Jitsi Meet on fly.io

[docker-jitsi-meet](https://github.com/jitsi/docker-jitsi-meet) (the `docker-jitsi-meet/` submodule, pinned to a `stable-*` tag) split into one fly app per service. The apps talk to each other over fly's private network (`<app>.internal`):

| app | public | notes |
|---|---|---|
| `nyefan-jitsi-prosody` | no | XMPP server; volume `nyefan_jitsi_prosody_data` keeps host accounts |
| `nyefan-jitsi-jicofo` | no | conference focus |
| `nyefan-jitsi-jvb` | UDP 10000 on a dedicated IPv4 | media; binds `fly-global-services` (see `jvb/Dockerfile`) |
| `nyefan-jitsi-jibri` | no | records at 1920x1080 and uploads to Tigris (`jibri/finalize.sh`); volume `nyefan_jitsi_jibri_storage` |
| `nyefan-jitsi-web` | HTTPS | `https://jitsi.nyefan.org` |

Every app builds a thin `Dockerfile` on top of the stock image. The stock images run s6-overlay as the `s6` user, which only works as PID 1, but fly's init is always PID 1. Each Dockerfile's entrypoint starts as root, chowns the app's volume (if it has one), runs `/init` as `s6` in its own PID namespace, and forwards SIGTERM to it.

Meetings are screen share + audio only: the camera is removed from the UI (`web/fly.toml`, `web/custom-config.js`) and there is no Jigasi or dial-in. Hosts log in; guests join without an account.

All commands are run from this directory. `flyctl` and `sops` are provided by mise (`mise x -- flyctl ...`); log in once with `mise x -- flyctl auth login`.

### Secrets

Secrets are committed encrypted with [sops](https://github.com/getsops/sops), using the KMS key `alias/sops-infra` (us-east-2) in the `personal` AWS profile; see `../.sops.yaml`. Only the values are encrypted, so the variable names stay readable in diffs. You need working `personal` credentials (`aws --profile personal sts get-caller-identity`) to decrypt or edit them.

- `secrets.sops.env`: internal XMPP passwords (created by `mise run secrets:generate`)
- `tigris.sops.env`: Tigris bucket credentials: `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_ENDPOINT_URL_S3`, `AWS_REGION` and `BUCKET_NAME`

Edit them with `mise run secrets:edit secrets` or `mise run secrets:edit tigris` (opens the decrypted file in `$EDITOR` and re-encrypts on save). Never write decrypted copies into the repo.

## 1. First deploy

1. Create the apps (in the `JITSI_ORG` org from `mise.toml`), the JVB dedicated IPv4, the web app's shared IPv4 and IPv6, and the certificate for `jitsi.nyefan.org`:
   ```shell
   mise run setup
   ```
   It is safe to re-run: it skips anything that already exists.

2. Copy the dedicated IPv4 that `setup` printed for `nyefan-jitsi-jvb` into `jvb/fly.toml`:
   ```toml
   JVB_ADVERTISE_IPS = '<dedicated ipv4>'
   ```
   You can also find it later with `mise x -- flyctl ips list -a nyefan-jitsi-jvb`. Use the `v4` address, not the shared one.

3. Create the CNAME record:

   | subdomain | type  | record                   |
   |-----------|-------|--------------------------|
   | jitsi.    | CNAME | nyefan-jitsi-web.fly.dev |

   Check the certificate with `mise x -- flyctl certs check jitsi.nyefan.org -a nyefan-jitsi-web`.

4. Generate the internal passwords and stage all secrets. `tigris.sops.env` must already exist; for a new bucket, create it with `sops edit tigris.sops.env`.
   ```shell
   mise run secrets:generate
   mise run secrets:push
   ```
   Secrets are staged, so they don't restart anything. They take effect on the next deploy.

5. Deploy every app in start order (prosody, jicofo, jvb, jibri, web):
   ```shell
   mise run deploy
   ```
   The first deploy also creates the prosody and jibri volumes. Each app ends up with one machine running.

6. Create a host account. The password is printed once.
   ```shell
   mise run user:add <name>
   ```

7. Check it works:
   - `mise run status`: one `started` machine per app.
   - `mise x -- flyctl logs -a nyefan-jitsi-jibri` must not show `/dev/shm must be at least 2GB`.
   - Open `https://jitsi.nyefan.org`, log in, share a screen from two browsers, then start and stop a recording.
   - The recording should appear under `recordings/` in the bucket. The upload log is at `/storage/logs/finalize.log` (`mise x -- flyctl ssh console -a nyefan-jitsi-jibri -C "cat /storage/logs/finalize.log"`).
   - If browsers connect but there is no audio or screen share, UDP isn't reaching JVB. Check `JVB_ADVERTISE_IPS` and the JVB logs.

## 2. Subsequent deploys

Deploy one app after changing its `fly.toml`, Dockerfile or `custom-config.js`:
```shell
mise run deploy web        # prosody | jicofo | jvb | jibri | web
```
To deploy everything in start order, leave the app name off: `mise run deploy`.

To change secrets:
```shell
mise run secrets:edit secrets   # or: tigris
mise run secrets:push
mise run deploy
```
If you change the internal XMPP passwords, deploy all apps so they stay in sync.

To upgrade Jitsi, run:
```shell
mise run update-jitsi              # latest stable-* tag, or pass a tag: mise run update-jitsi stable-XXXXX-N
mise run deploy
```
`update-jitsi` moves the submodule to the tag and rewrites the image tags in every `fly.toml` and Dockerfile. Read the docker-jitsi-meet CHANGELOG first. The JVB Dockerfile patches an upstream script and fails the build if that script has changed.

A deploy rolls the affected machines, which drops any meeting or recording in progress on them. Deploying updates stopped machines without starting them, so a deploy while scaled to 0 stays at 0; run `mise run up` to use the new release.

## 3. Scale to 0

```shell
mise run down
```
This stops every machine in reverse start order (web, jibri, jvb, jicofo, prosody). Machines, volumes, IPs, the certificate and secrets are kept. Only the stopped machines' disk storage, the volumes and the dedicated IPv4 are billed.

A recording in progress when you run this is cut short and not uploaded. Its files stay on the jibri volume under `/storage/recordings/`. To upload them after the next `up`, run:
```shell
mise x -- flyctl ssh console -a nyefan-jitsi-jibri -C "/usr/local/bin/finalize-recording.sh /storage/recordings/<dir>"
```

## 4. Scale to 1

```shell
mise run up
```
This starts each app's machine in start order (prosody, jicofo, jvb, jibri, web). If an app has no machines at all, it creates one in `ord` with `flyctl scale count 1`. The site is usable once web is up, which takes about a minute. Check with `mise run status`.

During a meeting, run `mise run monitor` in a spare terminal. It follows the jibri logs and sends a desktop notification if a recording receives no audio for more than 60s (for example, when the speaker's mic is not actually sending even though their mic button looks unmuted), and another when audio comes back.

## 5. Permanently delete

This can't be undone. It deletes the machines, volumes (including host accounts and any un-uploaded recordings), the dedicated IPv4, the certificate and the secrets.

1. Download anything you want to keep from the jibri volume (`/storage/recordings/`) first.
2. Destroy the apps:
   ```shell
   for a in web jibri jvb jicofo prosody; do mise x -- flyctl apps destroy "nyefan-jitsi-$a" --yes; done
   ```
3. Remove the `jitsi.nyefan.org` CNAME record.
4. Recordings already uploaded to the Tigris bucket are **not** deleted. The bucket is managed separately with `flyctl storage`. Delete the `recordings/` prefix or the bucket yourself if you no longer want them.
5. Optionally delete `secrets.sops.env` and `tigris.sops.env` (and their git history if the credentials still work). The KMS key `alias/sops-infra` is shared by the whole repo; schedule its deletion only if nothing else uses it.

After this, a new deployment starts again at [1. First deploy](#1-first-deploy). `setup` allocates a new dedicated IPv4, so update `JVB_ADVERTISE_IPS` again.
