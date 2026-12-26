# arr stack

Media automation stack (Sonarr, Radarr, Prowlarr, Bazarr, Trawl, Seerr) deployed to the `understairs` cluster in namespace `arr`.

- **Design spec:** `docs/superpowers/specs/2026-07-26-arr-stack-understairs-design.md`
- **External access:** `sonarr|radarr|prowlarr|bazarr|seerr.homelab.blacksd.dev`, restricted to LAN (192.168.20.0/24) and Tailscale (100.64.0.0/10)
- **Media root:** NFS `nas.homelab.blacksd.dev:/volume2/data/media`, mounted at `/media` in Sonarr/Radarr/Bazarr pods. Downloads and library share that tree so imports are hardlinks. The mount targets a subpath of the `data` shared folder because DSM's NFS server refuses to export shared-folder roots directly. BookOrbit mounts the `books`/`audiobooks` subpaths of the same tree.

## Prerequisites (one-time)

On the NAS as an account with sudo:

```bash
sudo mkdir -p /volume2/data/media/{downloads/complete,downloads/incomplete,grownups/tv,grownups/movies,kids/tv,kids/movies}
sudo chown -R k8s-nfs:synocommunity /volume2/data/media
sudo chmod -R g+rwsX /volume2/data/media
```

In DSM UI, add an NFS export for the `data` shared folder covering the understairs cluster CIDR: `rw`, `async`, squash `No mapping`, non-privileged ports allowed, "Allow users to access mounted subfolders" enabled. The pods mount the `/media` subpath, not the shared-folder root — DSM's NFS server refuses share-root mounts even when they're advertised by `showmount`.

## Post-deploy configuration

Everything below is done in the web UIs after Flux reports the stack healthy. None of it can be pre-baked into YAML — the *arr configs live in SQLite under `/config` and the ByParr URL is a UI-only setting in both Prowlarr and Bazarr.

Grab each *arr's API key first from Settings → General → Security → API Key.

### 1. Prowlarr → Apps

Settings → Apps → Add:

- **Sonarr:** Prowlarr Server `http://prowlarr.arr.svc.cluster.local:9696`, Sonarr Server `http://sonarr.arr.svc.cluster.local:8989`, paste Sonarr API key
- **Radarr:** Prowlarr Server `http://prowlarr.arr.svc.cluster.local:9696`, Radarr Server `http://radarr.arr.svc.cluster.local:7878`, paste Radarr API key

Test both. Once green, Prowlarr will push indexer configs to Sonarr/Radarr automatically.

### 2. Prowlarr → FlareSolverr URL

Settings → Indexers → FlareSolverr URL (Trawl is FlareSolverr-compatible):

```
http://trawl.arr.svc.cluster.local:8191
```

### 3. Sonarr / Radarr → Download Client

In each: Settings → Download Clients → Add → Transmission:

- Host: `nas.homelab.blacksd.dev` (Transmission runs as a DSM package)
- Port: Transmission's RPC port (usually 9091)
- URL Base: `/transmission/` (Transmission default)
- Username / Password: the RPC credentials
- Category: `sonarr` in Sonarr, `radarr` in Radarr (optional but keeps queues clean)

Test the connection.

### 4. Sonarr → Root Folders

Settings → Media Management → Root Folders → Add:

- `/media/grownups/tv`
- `/media/kids/tv`

### 5. Radarr → Root Folders

Settings → Media Management → Root Folders → Add:

- `/media/grownups/movies`
- `/media/kids/movies`

### 6. Bazarr → Sonarr / Radarr

Settings → Sonarr:

- Address: `sonarr.arr.svc.cluster.local`
- Port: `8989`
- API key: Sonarr's API key

Settings → Radarr:

- Address: `radarr.arr.svc.cluster.local`
- Port: `7878`
- API key: Radarr's API key

### 7. Bazarr → Trawl

Settings → Subtitles → Anti-Captcha Options → FlareSolverr URL:

```
http://trawl.arr.svc.cluster.local:8191
```

### 8. Seerr → Sonarr / Radarr

Complete the first-run wizard at `https://seerr.homelab.blacksd.dev`. When it asks for a media server, skip it (or point at a Plex/Jellyfin once you deploy one). Then Settings → Services:

- **Sonarr:** hostname `sonarr.arr.svc.cluster.local`, port `8989`, API key from Sonarr's Settings → General
- **Radarr:** hostname `radarr.arr.svc.cluster.local`, port `7878`, API key from Radarr's Settings → General

For each service, set the root folder (e.g., `/media/grownups/tv`) and quality profile to match what Sonarr/Radarr expect. Seerr will not accept requests until at least one service is configured.

### 9. Notifications → ntfy

Every app publishes to topic `k8s-arr` on `https://notifications.cloud.blacksd.dev` with the `k8s` ntfy user's token labelled `understairs`, which can only write to `k8s-*` topics. The token is provisioned in `apps/ntfy/overlays/freeloader/secrets.sops.yaml`; read it with:

```bash
kubectl --context=freeloader.bat-corn.ts.net -n ntfy get secret ntfy-secrets \
  -o jsonpath='{.data.NTFY_AUTH_TOKENS}' | base64 -d | tr ',' '\n' | awk -F: '$1=="k8s" && $3=="understairs"{print $2}'
```

- **Sonarr / Radarr / Prowlarr:** Settings → Connect → Add → ntfy: Server URL `https://notifications.cloud.blacksd.dev`, Access Token, Topics `k8s-arr`, Tags the app name, Click URL the app's own URL. Events in OPERATIONS.md.
- **Bazarr:** Settings → Notifications → ntfy, URL `ntfys://<token>@notifications.cloud.blacksd.dev/k8s-arr?tags=bazarr` (Apprise).
- **Seerr:** Settings → Notifications → ntfy: URL `https://notifications.cloud.blacksd.dev`, topic `k8s-arr`, token authentication.

Rotating that token means updating all five.

## Auth phase-2 (Authentik) — not yet implemented

To move any of these apps behind Authentik forward-auth later, follow <https://integrations.goauthentik.io/media/sonarr/> and replace the ip-filter `SecurityPolicy` in `apps/arr/overlays/understairs/httproute-<app>.yaml` with an ext-auth `SecurityPolicy` pointing at Authentik. Deployments and Services stay unchanged.
