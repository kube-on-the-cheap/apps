# arr stack — operations reference

Rollout landed via PR #24 (deploy) + follow-up fixes on `main`. This file captures the *live* configuration snapshots taken after we fought through the initial issues, plus the load-bearing platform quirks (Synology DSM + NFSv4 + Kubernetes) that shape how the stack has to be operated. Read this before touching Transmission, DSM shares, or the Radarr/Sonarr root folders.

The NAS was rebuilt on DSM 7.4 in December 2026: the media tree moved from `/volume1/Media/data` to `/volume2/data/media`, and Transmission moved to the NVMe volume. The DSM quirks section was written on DSM 6.2 and is kept as reference.

For the deploy checklist and post-install wizard steps, see `README.md`. This file is the *maintenance* companion.

## Snapshot of live config

### Radarr download client

```
name           = Transmission
enabled        = true
host           = torrents.homelab.internal
port           = 9091
category       = radarr
movieDirectory = (default, uses <download-dir>/<category>)
```

### Radarr Remote Path Mappings

```
host        = torrents.homelab.internal
remotePath  = /volume2/data/media/downloads/complete/
localPath   = /media/downloads/complete/
```

Radarr does prefix-match on the mapping. When it queries Transmission and Transmission reports a completed file at `/volume2/data/media/downloads/complete/radarr/<name>.mkv`, Radarr strips the mapped prefix and joins the remainder to arrive at `/media/downloads/complete/radarr/<name>.mkv` inside the pod. So this single mapping covers both category subdirs and top-level completions.

The mapping `host` must match the download client `host` string exactly. Change both together: on 2026-12-12 only the client host was changed, and every completed download stalled in `importPending` with "No files found are eligible for import in /volume2/...".

### Radarr root folders

```
/media/grownups/movies
/media/kids/movies
```

(Sonarr's equivalents: `/media/grownups/tv`, `/media/kids/tv`. Bazarr auto-discovers via Sonarr/Radarr, no roots of its own.)

### Radarr media management (relevant subset)

```
copyUsingHardlinks             = true
skipFreeSpaceCheckWhenImporting = false
minimumFreeSpaceWhenImporting   = 100
importExtraFiles                = false
```

`copyUsingHardlinks` only applies to the automatic download-client → import flow. Manual imports use whatever mode you pick in the wizard (Move / Copy / Hardlink).

### Transmission (on DSM)

```
Package        = SynoCommunity transmission, installed on /volume3 (NVMe)
Config dir     = /volume3/@appdata/transmission
Runs as user   = sc-transmission (uid 177169)
Runs in group  = synocommunity (gid 207066)
download-dir   = /volume2/data/media/downloads/complete
incomplete-dir = /volume2/data/media/downloads/incomplete
umask          = 002 (files created 664, dirs 775, group-writable)
port-forwarding-enabled = false (static dst-nat for 51413 on the edge router)
```

Only the package binaries and config live on the NVMe; every download lands on Volume 2 next to the library. See "Shared group: synocommunity" below for how Transmission and the pods share write access.

### ntfy notifications

All apps publish to topic `k8s-arr` with the `k8s` user's `understairs`-labelled token (setup in README step 9).

```
Sonarr   = On Import Complete, On Upgrade, On Health Issue (errors only), On Health Restored,
           On Application Update, On Manual Interaction Required
Radarr   = On Import (Radarr has no Import Complete event), plus the same five as Sonarr
Prowlarr = On Health Issue (errors only), On Health Restored, On Application Update
Bazarr   = subtitle downloads (Bazarr has no per-event selection)
Seerr    = Request Pending Approval, Request Automatically Approved, Request Available,
           Request Processing Failed, Issue Reported (types bitmask 410)
```

On Grab is off everywhere: it fires for every release sent to Transmission, including ones that later fail.

## Quality profiles (Recyclarr)

Recyclarr 9.0.0 (official chart `oci://ghcr.io/recyclarr/charts/recyclarr`, HelmRelease `flux-system/recyclarr`, target namespace `arr`) syncs TRaSH Guides quality profiles, custom formats and quality sizes into Radarr and Sonarr. It runs as a server Deployment with a built-in schedule: daily at 04:00 Europe/Rome. Config: `base/recyclarr/values.yaml`; local custom formats: `base/recyclarr/custom-formats/`.

| App | Profile name (id), guide profile | Qualities, best first | Notes |
|---|---|---|---|
| Radarr | 1080p - ITA preferred (7), TRaSH "HD Bluray + WEB" | Bluray-1080p, WEB 1080p, Bluray-720p | TRaSH `d1d67249d3890e49bc12e275d989a7e9`; language overridden from Original to Any. No Remux, no 2160p. Cutoff Bluray-1080p |
| Sonarr | 1080p - ITA preferred (7), TRaSH "WEB-1080p" | WEB 1080p, Bluray-1080p, HDTV-1080p | TRaSH `72dae194fc92bf828f32cde7744e51a1`; Bluray and HDTV added. Cutoff WEB 1080p |
| Radarr | 2160p - Original audio (8), TRaSH "UHD Bluray + WEB" | Bluray-2160p, WEB 2160p, Bluray-1080p, WEB 1080p | TRaSH `64fb5f9858489bdac2af690e27c8f42f`; opt-in per title. 1080p added as fallback. Language Original, no Italian scoring. Cutoff Bluray-2160p |
| Sonarr | 2160p - Original audio (8), TRaSH "WEB-2160p (Combined)" | WEB 2160p, WEB 1080p | TRaSH `c4cadd6b35b95f62c3d47a408e53e2f7`; opt-in per series. "Language: Not Original" stays at -10000 (original audio only), no Italian scoring. Cutoff WEB 2160p |

Language preference ("prefer Italian, allow any"). TRaSH has no Italian formats, so two local ones exist in both apps:

| Custom format | Spec | Score |
|---|---|---|
| Language: Italian only (`local-language-italian`) | Italian, original language absent | 2000 |
| Language: Italian + Original (`local-language-italian-plus-original`) | Italian and Original (dual audio, or an Italian film) | 2500 |
| Language: Not Original (Sonarr, TRaSH `ae575f95ab639ba5d15f663bf019e3e8`) | | 0 (TRaSH default -10000 would reject Italian dubs) |

The two are exclusive (until 2026-12-12 they stacked as +2000 and +500 more, same totals but confusing in the UI). Dual-audio ITA+ENG (2500) beats Italian only (2000), which beats any tier of a non-Italian release (at most 1800). Releases tagged `ITA-ENG`, `ITA.ENG` or `ITA/ENG` parse as Italian + English; untagged ones parse as Unknown and get no bonus. The Italian scores apply to profiles 7 only.

Profiles 8 (2160p, original audio) add on top of the TRaSH defaults:

| Custom format | Score | Why |
|---|---|---|
| x265 (Radarr `9170d55c319f4fe40da8711ba9d8050d`, Sonarr `c9eafd50846d299b862ca9bb6ea91950`) | +100 | Tie-breaker over x264/VP9 at 2160p; nearly all 2160p releases are HEVC already, AV1 is in TRaSH's Unwanted |
| DV (w/o HDR fallback) (Radarr `923b6abef9b17f937fab56cfcf89e1f1`, Sonarr `9b27ab6498ec0f31a3353992e19434ca`) | -10000 | Not in TRaSH defaults; DV-only files show wrong colours on non-DV clients and when Jellyfin tone-maps |

The TRaSH Golden Rule UHD default (`x265 (no HDR/DV)` -10000) rejects SDR x265 below 2160p, so the 1080p fallback prefers x264 or HDR encodes. English subtitles cannot be required in the *arrs: streaming 2160p releases usually carry them; otherwise Bazarr (not configured yet).

Operations:

```bash
# Dry run: the CLI talks to the in-pod server; details are in the JSON job result
kubectl -n arr exec deploy/recyclarr -- recyclarr sync --preview
kubectl -n arr exec deploy/recyclarr -- recyclarr sync --preview --log verbose   # full diff in "HTTP response body"
# Real sync, one app or both
kubectl -n arr exec deploy/recyclarr -- recyclarr sync [radarr|sonarr]
```

- Recyclarr does not assign profiles to existing or new titles. On 2026-12-11/12 all movies (391) and series (29) were moved to profile 7 with `PUT /api/v3/movie/editor` and `PUT /api/v3/series/editor`. Pick profile 7 when adding titles by hand; Seerr defaults to it. For 2160p, pick profile 8 in Seerr's advanced request options, or switch an existing title to profile 8 in Radarr/Sonarr and run a search (changing the profile does not search).
- `reset_unmatched_scores` and `delete_old_custom_formats` are on: custom formats and scores edited in the UI are overwritten on the next sync. Change them in `values.yaml`.
- Renaming a local custom format (`name` in `base/recyclarr/custom-formats/*.json`) makes Recyclarr create a new format; the old one stays in Radarr/Sonarr with score 0 and is not removed by `delete_old_custom_formats`. Delete it by hand (`DELETE /api/v3/customformat/<id>`, or Settings > Custom Formats). Seen 2026-12-12 with "Language: Italian" -> "Language: Italian only".
- Secrets: `recyclarr-arr-api-keys` (SOPS, `overlays/understairs/`, keys `RADARR_API_KEY`, `SONARR_API_KEY`, read with `!env_var`) and `recyclarr-api-key` (External Secrets Password generator, the server's own API key). If the Radarr or Sonarr API key is rotated, re-encrypt the SOPS file.
- A sync that fails with `401` means the API key in the secret does not match. If the secret value starts with `ENC[AES256_GCM`, Flux applied it without decryption: the `arr` Kustomization (`clusters/understairs/arr.yaml`) must have `decryption.provider: sops`.

## Filesystem layout (authoritative)

```
NAS (DSM 7.4, Volume 2 = RAID1 btrfs):
  /volume2/data                           (shared folder, NFS export to 192.168.20.0/24)
    media/                                (k8s-nfs:synocommunity, 2775)
      downloads/
        complete/                         (k8s-nfs:synocommunity 2775)
          radarr/                         (created by Radarr on first grab)
          sonarr/                         (created by Sonarr on first grab)
        incomplete/
      grownups/
        audiobooks/                       (BookOrbit library)
        books/                            (BookOrbit library)
        movies/                           (Radarr root folder, .gitkeep sentinel present)
        tv/                               (Sonarr root folder, .gitkeep sentinel present)
      kids/
        audiobooks/                       (BookOrbit library)
        books/                            (BookOrbit library)
        movies/                           (Radarr root folder, .gitkeep sentinel present)
        tv/                               (Sonarr root folder, .gitkeep sentinel present)

Pods (mounted view, via nfs.csi.k8s.io):
  /media                                  (= NAS:/volume2/data/media)
    downloads/complete/…                  (Transmission writes; *arrs read/hardlink)
    grownups/movies/…                     (Radarr writes)
    grownups/tv/…                         (Sonarr writes)
    kids/movies/…
    kids/tv/…
```

Everything the *arrs need lives on a single NFS export. Hardlinks between `downloads/complete/` and `grownups/{tv,movies}` or `kids/{tv,movies}` succeed because the whole tree is a single filesystem from the client's perspective. If any of those paths ever migrate to a different shared folder or a different volume, hardlinks silently degrade to copies.

## DSM platform quirks (learned the hard way on DSM 6.2)

### Shared-folder root NFS mounts don't work

DSM's NFS server exports a shared folder but the mount point at the share root (e.g. `nas:/volume2/data`) returns ENOENT to clients. Same shared folder mounted one level deep (e.g. `nas:/volume2/data/media`) works fine. This is a DSM quirk — every working NFS mount in this cluster (`arr-media` and `bookorbit-media`, both on `/volume2/data/media`) targets a subdirectory. Never point a new PV at a shared-folder root.

### Newly-created shared folders can be poisoned by initial failed mounts

If a client mounts a fresh DSM share while permissions are still wrong, DSM's rmtab and kernel export cache can get into a state where the export appears in `showmount -e` but the kernel refuses to serve it — every mount attempt returns ENOENT and no amount of `exportfs -ra` fixes it. The only reliable escape is deleting the shared folder in DSM UI and recreating it. This bit us on `Media`; if it happens to a future share, don't sink hours into `nfsd`/`rmtab` archaeology — just recreate.

### DSM ACL-managed shares report POSIX mode 0000

Shared folders show `d---------+` in `ls -la` when they're DSM-ACL-managed. The `+` bit means DSM's synoacl decides access, not POSIX. That's fine for NFS clients: idmapd translates the ACL entries into UID/GID grants at mount time, and `k8s-nfs` (uid 1027) inherits the R/W it was granted through the DSM UI. Don't try to `chmod` the shared folder itself to something more permissive — that toggles DSM out of ACL mode entirely and breaks synoacltool, requiring UI re-enable to restore.

### The `crossmnt` NFS export option (Allow subfolder mounts) breaks fresh shares

DSM's UI checkbox "Allow users to access mounted subfolders" sets `crossmnt` on the NFS export. On newly-created shares, this interacts badly with NFSv4 pseudo-root resolution and causes ENOENT for the share root itself.

**Rule:** leave the checkbox OFF while a share is fresh and until every intended cluster mount has succeeded at least once. Subpath mounts still work fine without it — see `pv-media.yaml` which mounts `/volume2/data/media`, not the share root.

**Safe to enable later on an established share.** Once the share has been mounted successfully and pods are Ready, enabling the checkbox does NOT retroactively break existing mounts (`exportfs -ra` reloads the export table but doesn't unmount live clients). Verified on 2026-08-09 when we enabled it on `Media` to let Kodi mount `/volume2/data/media/grownups/movies` — all six arr pods stayed 1/1 Running, zero restarts, writes still worked. If you need to enable it for a downstream consumer (Kodi, Plex, another workstation), do it and just watch `kubectl -n arr get pods -w` for a minute afterward.

### DSM NFSv4 identity mapping shows nobody:nobody in pods

Files written on the NAS as `sc-transmission:synocommunity` show up as `4294967294:4294967294` (nobody) inside the pod's `ls -la`. This is cosmetic — the kernel still compares the raw UIDs on the wire against the pod's UID for POSIX checks, so reads/writes work despite the confusing labels. The reason is idmapd domain mismatch between DSM (`Domain=homelab.blacksd.dev` in `/etc/idmapd.conf`) and the pod's client, which we haven't reconciled. Don't chase this unless something actually breaks.

## Shared group: synocommunity

The media tree is owned `k8s-nfs:synocommunity` with the setgid bit, so every new file and directory inherits group `synocommunity` (gid 207066). Two parties write into it:

- **Transmission** runs as `sc-transmission` with primary group `synocommunity`, so it can write into the group-writable tree with no DSM-side group edits.
- **Sonarr / Radarr / Bazarr** run as `1027:100` (`k8s-nfs:users`) with `fsGroup: 207066`. NFS AUTH_SYS sends that gid on the wire, so the pods can rename, chmod and delete what Transmission wrote (files 664, dirs 775).

**fsGroup must stay `synocommunity`.** The NFS CSI driver has `fsGroupPolicy: File`, so kubelet recursively chgrps the whole mounted tree to the pod's `fsGroup` and adds `g+rws`. With `fsGroup: 100` this silently flipped `/volume2/data/media` to `users` on the first remount and Transmission started failing with `Permission denied (13)`. `fsGroupChangePolicy: OnRootMismatch` keeps later restarts from re-walking the whole library once the root has the right group. Any other pod that mounts `arr-media` must use the same `fsGroup`.

This replaces the DSM 6.2 workaround of hand-editing `/etc/group` to add `sc-transmission` to `users`, which DSM stripped on package updates. Everything is now declared in the deployments.

If imports start failing with permission errors, check:

```bash
# On the NAS: Transmission still in synocommunity?
id sc-transmission
# In a pod: supplementary group present?
kubectl -n arr exec deploy/radarr -- id
```

## Radarr / Sonarr root folder failsafe

Radarr and Sonarr refuse to touch monitored items if their configured root folder appears empty (`readdir()` returns nothing). Log message:

```
[Warn] DiskScanService: Movie's root folder (/media/grownups/movies) is empty.
Rescan will not update movies as a failsafe.
```

This is defensive behavior for when NFS silently goes missing — the *arr doesn't want to mark all your movies as "missing" and re-grab them. But it also blocks manual imports when the root is legitimately empty (fresh setup, no movies imported yet).

Workaround: drop a sentinel file in each empty root folder:

```bash
sudo touch /volume2/data/media/grownups/movies/.gitkeep
sudo touch /volume2/data/media/grownups/tv/.gitkeep
sudo touch /volume2/data/media/kids/movies/.gitkeep
sudo touch /volume2/data/media/kids/tv/.gitkeep
sudo chgrp synocommunity /volume2/data/media/{grownups,kids}/{movies,tv}/.gitkeep
```

Radarr's next scan will see the folder as non-empty and stop the failsafe warnings. Once real movies are imported, the sentinels are optional (safe to leave in place).

## Manual Import UI quirks

Radarr's Manual Import dialog has two panels that behave very differently:

- **"Select Folder" file browser (folder-picker icon)** — shows only directories, hides files. This is a folder chooser, not a file browser. The .mkv you're looking for will NEVER appear here even if it's readable and Radarr's API sees it.
- **The wizard that opens after selecting a folder** — scans the selected folder for movie files, matches them to TMDB entries, and lets you approve import per file.

If you can't see a file in the picker, that's normal — pick the parent folder and the wizard will show the file. To confirm Radarr's backend sees files correctly, hit the API directly:

```bash
API_KEY=$(kubectl -n arr exec deploy/radarr -- grep -oP '(?<=<ApiKey>)[^<]+' /config/config.xml)
kubectl -n arr exec deploy/radarr -- sh -c \
  "wget -qO- --header='X-Api-Key: $API_KEY' \
   'http://localhost:7878/api/v3/manualimport?folder=/media/downloads/complete/&filterExistingFiles=false'" \
  | jq -r '.[] | "\(.path)  →  \(.movie.title // "(no match)")"'
```

## Hardlink verification

Hardlinks are the whole point of importing on the same filesystem — they let both the download client and the *arr library point at the same inode, so importing costs zero extra disk and seeding continues from the same file.

To confirm hardlinks are actually happening after an auto-import:

```bash
kubectl -n arr exec deploy/radarr -- sh -c '
for f in $(find /media/downloads -name "*.mkv" -type f); do
  inode=$(stat -c "%i" "$f")
  match=$(find /media/grownups /media/kids -name "*.mkv" -inum "$inode" 2>/dev/null | head -1)
  if [ -n "$match" ]; then
    echo "HARDLINK ✓  inode=$inode  library=$match"
  else
    echo "COPY (or missing)  inode=$inode  download=$f"
  fi
done
'
```

Same inode number = hardlink succeeded. Different inode = Radarr fell back to copy (both files exist independently, downloads dir uses double the space).

Common reasons hardlinks silently degrade to copies:
- Source and destination are on different filesystems (shouldn't happen with our setup, but if data/media ever spans mounts, they will)
- `copyUsingHardlinks: false` in Radarr's media management config
- Manual Import wizard was set to Move or Copy (only "Hardlink" mode preserves the source)
- File was moved/deleted before Radarr saw it complete

## Category behavior in Transmission

Vanilla Transmission has no concept of "categories". Radarr fakes it by prefixing the download directory with the category name — completions land in `/volume2/data/media/downloads/complete/radarr/`, not directly in `complete/`. Sonarr does the same with `.../complete/sonarr/`. When Radarr polls Transmission for its queue, it looks for torrents whose `download-dir` starts with the expected category prefix.

**This means manually-added torrents (added directly in Transmission's UI, not grabbed by Radarr) are INVISIBLE to Radarr's auto-import**, because they lack the category prefix. For those, you have to either move the files to `.../complete/radarr/` and rescan, or use the Manual Import flow.

## Common troubleshooting flow

If Radarr isn't seeing/importing a completed download:

1. **Check the queue via API** — does Radarr even know about it?
   ```bash
   kubectl -n arr exec deploy/radarr -- sh -c \
     "wget -qO- --header='X-Api-Key: <key>' 'http://localhost:7878/api/v3/queue'" | jq
   ```
   Empty = Radarr doesn't see the torrent. Usually means missing category prefix.
2. **Check Radarr's log for the DiskScanService warning** — if the root folder is empty, the failsafe blocks everything.
3. **Confirm the file is readable from the pod:**
   ```bash
   kubectl -n arr exec deploy/radarr -- ls -la /media/downloads/complete/
   ```
   Mode `----------` on a file = it was moved from a DSM-ACL share (Grownups, Kids) and inherited POSIX 0000. Fix: `sudo chmod 664` on the file, `sudo chgrp synocommunity`.
4. **Verify Remote Path Mapping** — the API endpoint `/api/v3/remotepathmapping` shows what's active; the host has to exactly match what Radarr uses to talk to Transmission.

## Related files

- `README.md` — deploy checklist and first-run configuration wizard
- `docs/superpowers/specs/2026-07-26-arr-stack-understairs-design.md` — original design spec (local-only per repo gitignore)
- `docs/superpowers/plans/2026-07-31-arr-stack-understairs.md` — implementation plan (local-only)
- `docs/superpowers/specs/dsm-share-compare.sh` (if present) — the diagnostic script that surfaced the DSM ACL / crossmnt / rmtab problems

Also worth reading before touching NFS/DSM:
- `../bookorbit/README.md` — BookOrbit mounts the books/audiobooks subpaths of the same tree, with the same fsGroup
