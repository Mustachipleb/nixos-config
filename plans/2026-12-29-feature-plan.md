# Feature Plan — 2026-12-29

Agreed scope after discussion. Four phases; each phase lands as its own commit(s) and is
independently deployable. `nix fmt` after every change, update `README.md` and check off
`TODOs.md` items as we go.

## Decisions log

| Decision            | Choice                                                                 |
| ------------------- | ---------------------------------------------------------------------- |
| VPN                 | Tailscale (not self-hosted WireGuard)                                   |
| restic scope        | Condor data **and** home dirs of all hosts                             |
| LLM service         | API only, on andromeda (no Open WebUI)                                 |
| Nightly update check| GitHub Actions (not a local timer)                                     |
| Cachix              | Required (not optional follow-up)                                      |
| `deploy-andromeda`  | Dropped entirely, including its git-tagging behavior                   |
| SSH key separation  | **Dropped for now** — existing shared-key model stays as-is            |
| Deploy machine      | andromeda (dev machine); colmena runs from there                       |

## Host reference

| Host       | Role                              | LAN IP        |
| ---------- | --------------------------------- | ------------- |
| andromeda  | Dev machine / gaming / deploys    | (see mounts)  |
| circinus   | Server (samba, rootless docker)   | 192.168.1.12  |
| condor     | NAS-ish (swraid, docker, HA)      | 192.168.1.20  |
| triangulum | Being rebuilt                     | (was .10)     |
| Synology   | NAS (`/Backups`, `/volume1/media`)| 192.168.1.112 |
| pinwheel   | qBittorrent box                   | 192.168.1.11  |

---

## Phase 0 — mysql backup fix (standalone, prio 0)

Single commit touching `machines/condor/configuration.nix`. Deploy immediately with
`nixos-rebuild switch --flake .#condor` — no dependency on anything below.

### Verified state on condor (2026-12-28)

- `docker-backup` writes the mysql dump to `/home/mustachio/docker/databases/backups/`
  (root fs, `md127`), while the rsync source is `/mnt/data/dragonlegion/` and the prune
  loop scans `/mnt/data/dragonlegion/databases/backups/`. Result: mysql dumps are
  **never pruned and never go offsite**.
- 40 orphaned dumps accumulated (1.3 GB), newest 2026-12-28. Dumps are valid
  (`gzip -t` OK, `-- Dump completed` present).
- `/home/mustachio/excluded-docker.txt` does not exclude `databases/backups`, so fixing
  the path is sufficient to get dumps offsite.
- Prune `find` patterns (`postgres_*`, `mysql_backup_*`, `immich_postgres_*`) miss
  `authentik_postgresql_*` and `nametag_db_*` — those also never get pruned.
- Local `postgres_`/`immich_postgres_` dumps are 21 days old (23 files each): the script
  dies at the rsync step (exit 23, sshfs IO errors) before reaching prune, so pruning is
  effectively dead. `.backup` marker last updated 2026-07-30.
- Journal also shows daily `FAILED: dockhand` / `FAILED: immich` pg_dumpall errors
  (socket missing — those containers aren't running postgres; immich is covered by
  `immich_postgres`).

### Changes

1. mysql dump path → `"$BACKUP_DB_DIR/mysql_backup_${timestamp}.sql.gz"`.
2. Prune `find` name patterns → `*.sql.gz` (everything in that dir is a dump).
3. Move the prune step **before** the rsync so local accumulation stops even while the
   rsync/sshfs issues persist.
4. Rescue the orphans: move the 40 dumps from `/home/mustachio/docker/databases/backups/`
   into `BACKUP_DB_DIR` so the next run copies them offsite.

### Explicitly out of scope (Phase 2 supersedes)

- rsync/sshfs IO errors and the stale `.backup` marker — rsync is replaced by restic.
- `FAILED: dockhand`/`immich` noise — make "pg server not reachable" a skip, not a
  failure, when the dump job gets reworked.

---

## Phase 1 — Foundations

### 1. colmena

- Add flake input `colmena` (follows `nixpkgs`); expose the hive via
  `colmena.lib.makeHive self`.
- `colmena build` / `colmena apply` across all four hosts, run **from andromeda**.
  Deploy over SSH as root.
- Prerequisite: add the shared key to `users.users.root.openssh.authorizedKeys.keys` on
  **andromeda** (circinus/condor already have it). Hardcoded like the existing style —
  no new module.
- Remove the `deploy-andromeda` package and app from `flake.nix` (git tagging goes with
  it).
- Add `deploy = "colmena apply"` alias to andromeda's Home Manager config.
- Document colmena usage in `README.md`.

### 2. CI quality gates

- `.github/workflows/ci.yml` on push/PR: Determinate Nix installer →
  `nix flake check --no-build` (fast eval of all hosts) → deadnix → statix.
- Restructure `checks` in `flake.nix`:
  - Keep `formatting`.
  - Add `deadnix` and `statix` checks.
  - Move the four `*-build` toplevel checks **out** of the default `checks` set so
    `nix flake check` stays fast; they move to the nightly job (Phase 2).
- Closes the "quality gates" TODO in `TODOs.md`.

---

## Phase 2 — Network, backups, updates

### 3. Tailscale

- `services.tailscale.enable = true` on all four hosts.
- Auth key as an agenix secret (`TS_AUTHKEY` → `services.tailscale.authKeyFile`).
- Firewall is enabled everywhere: add `tailscale0` to `networking.firewall.trustedInterfaces`.
- No extra flake input — `services.tailscale` is in nixpkgs.
- Manual step (user): enable MagicDNS in the Tailscale admin console. With MagicDNS,
  `ssh mustachio@andromeda` works from every machine — no matchBlocks or IPs needed.

### 4. restic (`drlg.backup` module) + smartd/ntfy

New `modules/nixos/backup.nix` exporting `drlg.backup`:

- Options: `repoPath`, `passwordFile` (agenix secret), `paths`, `exclude`, `onCalendar`,
  forget/prune policy (`keepDaily`/`keepWeekly`/`keepMonthly`).
- systemd timer + oneshot service running `restic backup` (+ `forget --prune`) with
  `RESTIC_REPOSITORY` / `RESTIC_PASSWORD_FILE` env.

Repo layout ("both" scope):

- **condor**: `/mnt/data/dragonlegion` (+ dump dir) → repo on `/mnt/backups/restic/condor`
  (existing sshfs mount of Synology `192.168.1.112:/Backups`).
- **andromeda + circinus**: home directories → repos
  `sftp:mustachio@condor:/mnt/backups/restic/<host>`, pushed over Tailscale using the
  existing shared SSH key (already authorized on condor).
- Repo password: new agenix secret distributed to all pushers.

Condor `docker-backup` rework:

- **Keep** the pg_dumpall/mysqldump job — logical dumps are the consistency mechanism;
  restic file snapshots of running DB dirs are crash-consistent only.
- **Drop** the rsync step (restic supersedes it) and the `compose down/up` freeze around
  it (dumps provide consistency). Flag to user before removing the freeze.
- Store the dump files in the restic repo for versioning.
- The old `/mnt/backups/docker` mirror goes stale — cleanup note.

Also:

- `services.smartd.enable = true` on condor; route SMART failures to the existing ntfy
  topic `dragonlegion-be-status` (via smartd `-M exec` hook if the NixOS module exposes
  it, otherwise a small companion timer running `smartctl -j` + jq + curl — verify
  module options during implementation).
- Delete the stale `common/backup.nix` (CIFS-era leftover).
- triangulum gets restic when it's rebuilt out of its current state.

### 5. Cachix (required)

- Create a cachix cache — name must be globally unique; suggested
  `dragonlegion-nixos-config` (user to create or pick a name).
- Nightly workflow pushes built toplevels (`nix copy --to cachix://…`, needs a
  `CACHIX_AUTH_TOKEN` repo secret).
- All hosts pull: wire `nix.settings.binary-caches` + `nix.settings.trusted-public-keys`
  via `mkHost` in `flake.nix`, so daytime `nh os switch` hits the nightly-built artifacts.

### 6. Nightly update check (GitHub Actions)

- `.github/workflows/nightly.yml`: cron ~02:30 Brussels + `workflow_dispatch`.
- Steps: checkout → Nix installer → `nix flake update` → build all four host toplevels
  → push to cachix → ntfy notification with pass/fail (`if: always()`, existing
  `dragonlegion-be-status` topic).

---

## Phase 3 — LLM service

### 7. `drlg.llama-cpp` module (andromeda)

Wrap `/mnt/mayall/models/qwen4/start.sh` (local ext4 disk, confirmed present) — its flags
are newer than the commented-out systemd block in `configuration.nix`:

- Model: `UD-Q3_K_XL/Qwen4-35B-A3B-UD-Q3_K_XL-00001-of-00002.gguf`
  + `mmproj-BF16.gguf` (vision), `--no-mmproj-offload`
- `-c 252144`, `-ngl 99`, `--n-cpu-moe 40`, `-fa on`, `-ctk q8_0 -ctv q8_0`, `-ub 2048`
- `--spec-type draft-mtp --spec-draft-n-max 4 --spec-draft-p-min 0.5`
- Sampling: `--temp 1.0 --top-p 0.95 --top-k 20 --min-p 0.0`
- `--load-mode mmap --lazy-mode on -ot per_layer_token_embd=CPU`
- `--reasoning-budget 4096` + budget message, `--no-ui`
- Bind `127.0.0.1:8080` by default; `host` option to flip to tailnet-only exposure later
  (firewall stays closed on LAN).
- Use `llama-cpp` from `nixpkgs-master` with `cudaSupport` (as currently packaged).
- Retire `start.sh` once the service works (it lives on the data disk, outside the repo).

---

## Sequencing

0 → 1 → 2 → 3.

Within Phase 2: Tailscale before restic push-over-sftp and before tailnet LLM access.
Phase 0 is independent and lands first.