# BookOrbit

Self-hosted library for ebooks and audiobooks. Replaces Grimmory (ebooks) and
Audiobookshelf (audiobooks) on understairs, at `https://library.homelab.blacksd.dev`,
restricted to LAN (192.168.20.0/24) and Tailscale (100.64.0.0/10).

- **Database:** CNPG cluster `bookorbit-pg` (PostgreSQL 16 with `uuid-ossp`,
  `pg_trgm`, `unaccent` and `vector` created at bootstrap).
- **App data:** `bookorbit-data` (openebs-lvm) at `/data`: covers and the
  upload bucket.
- **Books:** NFS `nas.homelab.blacksd.dev:/volume2/data/media`, the same tree as
  the arr stack. Only these subpaths are mounted:

  | NAS path | Container path |
  |---|---|
  | `/volume2/data/media/grownups/books` | `/books/grownups/books` |
  | `/volume2/data/media/grownups/audiobooks` | `/books/grownups/audiobooks` |
  | `/volume2/data/media/kids/books` | `/books/kids/books` |
  | `/volume2/data/media/kids/audiobooks` | `/books/kids/audiobooks` |

## NAS directories

The `library-dirs` init container runs as `1027:207066` and creates the four
directories (`mkdir -p`) before the app's `subPath` mounts resolve, so they are
owned `k8s-nfs:synocommunity` with the inherited setgid bit. No `sudo` on the
NAS is needed. Without it, kubelet would create a missing `subPath` as root and
the app could not write to it.

Files copied in over SMB from a DSM-ACL share can arrive with mode `0000`; fix
them with `chmod -R u=rwX,g=rwsX,o=rX` as their owner, or from a pod.

The pod uses `fsGroup: 207066` (`synocommunity`), the same as the arr pods. See
`../arr/OPERATIONS.md` ("Shared group: synocommunity") for why every pod that
mounts this tree must use that group.

## First run

1. Read the setup token:
   ```bash
   kubectl -n bookorbit get secret bookorbit-setup-token -o jsonpath='{.data.password}' | base64 -d
   ```
2. Open `https://library.homelab.blacksd.dev`, create the admin account with that token.
3. Create four libraries, scan mode **Folder as Book** (one folder per book or
   audiobook):

   | Library | Folder | Grid shape |
   |---|---|---|
   | Books | `/books/grownups/books` | Tall cells |
   | Audiobooks | `/books/grownups/audiobooks` | Square cells |
   | Kids Books | `/books/kids/books` | Tall cells |
   | Kids Audiobooks | `/books/kids/audiobooks` | Square cells |

## Grownups and kids

BookOrbit separates them by **library access**, set per account:

- Admin → Users → **Default library access**: Kids Books and Kids Audiobooks
  only. Every new account, including OIDC auto-provisioned ones, starts there
  as Viewer.
- Admin → Users: grant each grownup account its permissions and **Editor** on
  all four libraries by hand, once. Since 3.14, uploading needs both **Upload
  books** and Editor on the library.

OIDC group mappings are not used. They allow only one permission per group
([#969](https://github.com/bookorbit/bookorbit/issues/969)) and never grant
library access ([#1187](https://github.com/bookorbit/bookorbit/issues/1187)).
Do not map a permission that is also granted by hand: the login sync removes it
from users whose groups do not grant it.

Removing someone from the Zitadel `grownups` role therefore changes nothing in
BookOrbit: remove their permissions and library access by hand.

## OIDC (Zitadel)

The client is `configs/zitadel/module/bookorbit.tf`: a public client with PKCE
(no client secret). Redirect URIs:

- `https://library.homelab.blacksd.dev/oauth2-callback` (web)
- `bookorbit://oauth2-callback` (iOS app, untested)

It is a NATIVE app in Zitadel because Zitadel accepts the custom-scheme iOS
redirect only on NATIVE apps; the browser flow works the same.

Settings → OIDC → Add Provider:

- Issuer URI: `https://auth.cloud.blacksd.dev`
- Client ID: `terragrunt output -raw bookorbit_client_id` (in `configs/zitadel/freeloader`)
- Client secret: empty
- Scopes: `openid profile email`
- Enable **Auto-provision users** and **Allow local account linking**.

Keep `DISABLE_LOCAL_AUTH` unset until an admin account has linked OIDC.
