# Headscale (self-hosted tailnet)

This repository's hosts join a private mesh VPN ("tailnet") coordinated by a
self-hosted [Headscale](https://headscale.net/) server on `condor` instead of
Tailscale's managed coordination service. The client software is still
`tailscaled`; only the control server is self-hosted.

TLS is terminated by the existing Traefik stack on condor, so Headscale itself
only listens on plain HTTP on a host port that Traefik reaches via
`host.docker.internal`.

## Architecture

| Piece | Where | Notes |
| --- | --- | --- |
| Headscale `0.29.9` | `condor`, NixOS service | `services.headscale`, listens `0.0.0.0:8081` (plain HTTP), SQLite DB in `/var/lib/headscale` |
| Public URL | `https://headscale.dragonlegion.be` | DNS-only (grey-cloud) A record → home WAN IP; router forwards TCP 443 → `192.168.1.20:443` |
| TLS + reverse proxy | Traefik on condor (Docker stack in `/mnt/data/dragonlegion`) | `headscale-rtr` router, `headscale-svc` → `http://host.docker.internal:8081`, cert via existing Cloudflare DNS-01 resolver |
| NixOS client module | `modules/nixos/tailscale.nix` | `drlg.tailscale.{enable,authKeyFile,serverUrl}` wraps `services.tailscale` and trusts `tailscale0` in the firewall |
| Auth keys | agenix secrets `machines/<host>/secrets/tailscale-authkey.age` | One reusable pre-auth key per host secret; placeholder files are committed until encrypted with a real key |
| LAN DNS | AdGuard rewrite + `networking.extraHosts` | `headscale.dragonlegion.be` resolves to `192.168.1.20` inside the LAN (no NAT hairpinning on the router) |
| MagicDNS | `tailnet.dragonlegion.be` | `dns.magic_dns = true`, `base_domain = tailnet.dragonlegion.be`; nodes are `<host>.tailnet.dragonlegion.be` |
| DERP | Tailscale's public DERP map (default) | Only used to relay when direct peer-to-peer fails; can be self-hosted later |

Headscale state lives in `/var/lib/headscale/` on condor:

- `db.sqlite` — users, pre-auth keys (hashed), nodes and their node keys. **This is the tailnet.** Losing it means every node must re-register.
- `noise_private.key` — control-plane Noise key.
- generated keys/caches as Headscale creates them.

Firewall: condor opens TCP `8081` so the Traefik container can reach
Headscale via `host.docker.internal`. It is not forwarded on the router, so it
is only reachable from the LAN. `tailscale0` is a trusted interface on every
client host, so tailnet traffic bypasses the NixOS firewall.

Config files in this repo:

| File | Purpose |
| --- | --- |
| `modules/nixos/tailscale.nix` | `drlg.tailscale` module: enables `services.tailscale`, sets `authKeyFile`, adds `--login-server=$serverUrl` via `extraUpFlags` when `serverUrl` is set, trusts `tailscale0` |
| `machines/condor/configuration.nix` | `services.headscale.*`, `drlg.tailscale.*`, `networking.extraHosts`, firewall port `8081` |
| `machines/andromeda/configuration.nix`, `machines/circinus/configuration.nix` | `drlg.tailscale`, `age.secrets.tailscale-authkey`, `networking.extraHosts` |
| `machines/*/secrets/secrets.nix` | agenix recipient keys + `tailscale-authkey.age` entry |
| `flake.nix` | adds `self.nixosModules.tailscale` to andromeda, circinus, condor (also inherited by the colmena hive) |

The Headscale NixOS module ships in nixpkgs and is part of the default NixOS
module list, so no `imports` entry is needed.

## Setup from scratch

Everything outside this repo is listed here so the feature can be rebuilt if
condor or the Traefik stack is ever rebuilt.

### 1. NixOS configuration (this repo)

1. Add `modules/nixos/tailscale.nix` and export it from `modules/nixos/default.nix`
   (already done).
2. On condor, add the `services.headscale` block:

   ```nix
   services.headscale = {
     enable = true;
     address = "0.0.0.0";
     port = 8081; # 8080 is Traefik's own published port
     settings = {
       server_url = "https://headscale.dragonlegion.be";
       dns = {
         magic_dns = true;
         base_domain = "tailnet.dragonlegion.be";
         override_local_dns = false;
       };
     };
   };
   ```

   and open `8081/tcp` in `networking.firewall.allowedTCPPorts`.
3. On every client host (andromeda, condor, circinus), enable:

   ```nix
   age.secrets.tailscale-authkey = {
     file = ./secrets/tailscale-authkey.age;
   };

   drlg.tailscale = {
     enable = true;
     authKeyFile = config.age.secrets.tailscale-authkey.path;
     serverUrl = "https://headscale.dragonlegion.be";
   };
   ```

   (On condor the secret is an attribute in the existing `age.secrets` set.)
4. Add `networking.extraHosts = "192.168.1.20 headscale.dragonlegion.be";` on
   the fixed servers. Do **not** add it on `tadpole`: it roams, and a static
   LAN entry would break tailnet reconnects away from home.
5. Ensure each host's `secrets/secrets.nix` lists `"tailscale-authkey.age"`
   with the host's own SSH host key plus the dev key as recipients (see
   "Auth keys and secrets" below).

Deploy condor first so Headscale exists before clients try to register:

```sh
colmena apply --on condor
```

### 2. DNS and router (outside the repo)

- **Cloudflare DNS**: create an **A** record `headscale.dragonlegion.be` →
  home WAN public IP, with proxy status **DNS only (grey cloud)**. It must not
  be orange-cloud proxied: clients speak the Tailscale control protocol
  directly to Headscale, including long-lived connections; Cloudflare's HTTP
  proxy is unsuitable and adds an unwanted dependency. If the WAN IP is
  dynamic, make sure your DDNS updater maintains this record too.
- **Router**: forward TCP `443` → `192.168.1.20:443`. (This is the same
  forward Traefik uses for any public sites; just verify it exists.)
- **Reachability check** from a phone on mobile data:
  `curl https://headscale.dragonlegion.be/health` should return `200`.
  If nothing from the outside works at all, you are likely behind CGNAT and
  the direct-exposure design needs rethinking.

### 3. Traefik (Docker stack, separate repo on condor)

The Traefik stack lives in `/mnt/data/dragonlegion` on condor (mounted at
`/mnt/dragonlegion` on andromeda). Its dynamic config is in
`apps/traefik/dynamic/`. Add:

`apps/traefik/dynamic/services.yml`:

```yaml
    headscale-svc:
      loadBalancer:
        servers:
          - url: "http://host.docker.internal:8081"
```

`apps/traefik/dynamic/middleware-chains.yml`:

```yaml
    chain-headscale:
      chain:
        middlewares:
          - "middlewares-rate-limit"
```

Do **not** reuse `chain-no-auth`: it includes `middlewares-cloudflare-allowlist`,
which would reject tailnet clients connecting directly. (`middlewares-crowdsec`
was intentionally left out for the same reason; add it later only if it
behaves with the control protocol.)

`apps/traefik/dynamic/routers.yml`:

```yaml
    headscale-rtr:
      entryPoints:
        - https
      middlewares:
        - chain-headscale
      rule: 'Host(`headscale.{{ env "DOMAINNAME" }}`)'
      service: headscale-svc
      tls: {}
```

Traefik watches the dynamic directory, so the router is picked up without a
container restart. The TLS certificate comes from the existing
`dns-cloudflare` ACME resolver (no extra certificate setup).

### 4. LAN DNS resolution (outside the repo + NixOS)

The home router has no NAT hairpinning, so LAN clients cannot reach
`headscale.dragonlegion.be` via the public WAN IP. Two layers cover this:

- **AdGuard Home** (Docker stack on condor, admin UI exposed on port `3099`):
  **Filters → DNS rewrites** → `headscale.dragonlegion.be` →
  `192.168.1.20`. Almost every LAN client uses AdGuard as its resolver, so
  this covers desktops, phones, and the laptop while at home. Away from home
  tadpole resolves the public grey-cloud record instead.
- **`networking.extraHosts`** on andromeda, circinus and condor pins the
  mapping in `/etc/hosts`, so the servers' `tailscaled` does not depend on
  AdGuard or router hairpinning for its control connection.

If condor's LAN IP ever changes, update the AdGuard rewrite,
`networking.extraHosts` on the servers, and the router 443 forward
(`192.168.1.20`).

### 5. Headscale user and pre-auth keys

On condor, after Headscale is running:

```sh
sudo headscale users create mustachio
sudo headscale users list                       # note the numeric ID
sudo headscale preauthkeys create --user <ID> --reusable --expiration 90d
```

Notes:

- The command prints the full key once: `hskey-auth-<12-char prefix>-<64-char
  secret>`. Store it in your password manager. `preauthkeys list` only shows
  the prefix and `***` afterwards.
- Always pass `--user <ID>` unless you deliberately want a tag-owned key
  (`--tags`); a key without a user creates nodes without a user owner.
- **Reusable**: lets every host use the same key. **Do not use
  `--ephemeral`** for servers — ephemeral nodes are deleted when they go
  offline.
- `--expiration` is the time window during which the key can be used to join,
  not how long nodes stay connected. The default expiry is only `1h`; use
  something like `90d`.
- If a key is lost or expires, create a new one; there is no way to recover a
  secret from the hash.

### 6. Auth keys and secrets (agenix)

Each host has `machines/<host>/secrets/tailscale-authkey.age`, encrypted to
the recipients in `machines/<host>/secrets/secrets.nix`. Re-encrypt with the
real pre-auth key (from the repo on andromeda):

```sh
agenix -e machines/andromeda/secrets/tailscale-authkey.age
agenix -e machines/condor/secrets/tailscale-authkey.age
agenix -e machines/circinus/secrets/tailscale-authkey.age
```

Paste just the key (whitespace/newline around it is fine). Pitfalls:

- agenix decrypts on the target host using that host's **SSH host key**, so the
  host's public key (`/etc/ssh/ssh_host_ed25519_key.pub`) must be in that
  host's `secrets.nix` recipients. Andromeda and condor already include
  `system`; **circinus currently only lists the shared dev key** (`mustachio`)
  and its secret is still the placeholder. Add circinus's host key to
  `machines/circinus/secrets/secrets.nix` and re-encrypt before deploying it,
  otherwise activation fails while decrypting the secret.
- A secret file with placeholder content is harmless in git but `tailscaled`
  will be rejected by Headscale (`invalid pre auth key`) if deployed as-is.

### 7. Deploy and restart

```sh
colmena apply --on condor        # Headscale first
colmena apply --on andromeda,circinus
```

If a host's secret changed while its `tailscaled` was already running with a
previous key, `tailscaled` keeps using the old key from memory. Force it to
re-run `tailscale up` with the current secret:

```sh
sudo systemctl restart tailscaled        # also triggers tailscaled-autoconnect
```

### 8. Verify

```sh
# on any joined host
tailscale status
tailscale ip -4

# on condor
sudo headscale nodes list
sudo headscale preauthkeys list
journalctl -u headscale -f
```

Current state: andromeda (`100.64.0.1`) and condor (`100.64.0.2`) are joined
and see each other. MagicDNS gives `andromeda.tailnet.dragonlegion.be` and
`condor.tailnet.dragonlegion.be`.

## Daily operations

### Add a node

1. Create (or reuse) a reusable pre-auth key on condor.
2. Add an age secret `tailscale-authkey.age` for the host, add the host to its
   `secrets.nix` recipients, re-encrypt.
3. Add `age.secrets.tailscale-authkey`, `drlg.tailscale` and (if it is a fixed
   LAN server) `networking.extraHosts` to the host config.
4. Deploy it and restart `tailscaled` if it was already running.
5. `sudo headscale nodes list` on condor should show the new node.

On macOS (`tadpole`) there is no NixOS module: install the Tailscale app and
join with
`tailscale up --login-server=https://headscale.dragonlegion.be --auth-key <key>`
(or paste the login URL into the tailnet). Do not pin headscale in its
`/etc/hosts`; the AdGuard rewrite handles the home-LAN case.

### Manage nodes and keys

```sh
sudo headscale users list
sudo headscale preauthkeys list                  # prefix, expiry, reusable/used
sudo headscale preauthkeys create --user <ID> --reusable --expiration 90d
sudo headscale preauthkeys expire --id <id>
sudo headscale preauthkeys delete --id <id>
sudo headscale nodes list
sudo headscale nodes rename --identifier <id> NEW_NAME
sudo headscale nodes expire --identifier <id>    # log a node out
sudo headscale nodes delete --identifier <id>
```

Node commands take the numeric node ID via `--identifier`/`-i` (see `nodes
list` output).

Changing a host's `serverUrl` only takes effect on its next `tailscale up`
(a reboot or `systemctl restart tailscaled` does it); that migrates the node
between Tailscale's cloud and Headscale.

### Backup and restore

Headscale's SQLite database and Noise key are the entire tailnet. Back up
`/var/lib/headscale/` (at minimum `db.sqlite` and `noise_private.key`). Use
SQLite's online backup so WAL state is consistent:

```sh
sudo sqlite3 /var/lib/headscale/db.sqlite \
  ".backup '/path/to/backups/headscale-$(date +%F).sqlite'"
```

This is not yet wired into condor's backup jobs — add it when touching
condor's backup config. To restore: stop `headscale`, replace `db.sqlite` and
`noise_private.key`, start `headscale`. If the DB is lost without a backup,
recreate the user and pre-auth key, re-encrypt every host's secret, deploy,
and restart `tailscaled` on each host so they can re-register.

### Upgrades

Headscale and Tailscale versions come from the pinned nixpkgs input
(`nixos-26.11`, currently Headscale `0.29.9`). Headscale has had breaking
config/protocol changes between releases — read its changelog before bumping
nixpkgs, then `colmena apply --on condor` and check
`journalctl -u headscale -f`. Headscale logs the minimum accepted Tailscale
client version (`minimum_version=v1.80` as of 0.29.9).

### DERP relays

By default Headscale uses Tailscale's public DERP map
(`https://controlplane.tailscale.com/derpmap/default`) only to relay traffic
when a direct peer-to-peer connection cannot be established. To self-host a
relay later, deploy nixpkgs' `services.tailscale-derper` on a publicly
reachable host and point `services.headscale.settings.derp.urls` at your DERP
map instead. Direct connections are unaffected.

## Future work

- **Tailnet-only service exposure**: `override_local_dns` is currently off so
  clients keep their own resolvers. The planned next step is a
  tailnet-only Traefik entrypoint (bound to condor's Tailscale IP) plus a
  split-DNS zone (Headscale `settings.dns.nameservers.split` and/or AdGuard)
  so selected services are reachable only from the tailnet. When that lands,
  also decide on `dns.nameservers.global`/`override_local_dns` and document
  the chosen DNS layout here.
- **circinus onboarding**: add its SSH host key to `secrets/secrets.nix`,
  replace the placeholder secret, deploy, restart `tailscaled`.
- **tadpole onboarding**: Tailscale app on macOS with the Headscale login
  server; no `extraHosts`.
- **Headscale backup**: include `/var/lib/headscale` in condor's backup jobs.

## Troubleshooting

| Symptom | Cause / fix |
| --- | --- |
| `bind: address already in use` on `0.0.0.0:8080` | Port `8080` is published by the Traefik container. Headscale must use `8081` (set in `services.headscale.port` and the firewall). |
| `WRN listening without TLS but ServerURL does not start with http://` | Expected: TLS is terminated by Traefik. Harmless warning. |
| `fetch control key: 404 Not Found` | The URL reaches something other than the Headscale router: missing `headscale-rtr` in Traefik, or DNS not pointing at the right place. Check `curl -sS https://headscale.dragonlegion.be/health`. |
| `connection timed out` to `headscale.dragonlegion.be` from a LAN host | Public IP not reachable from LAN (no NAT hairpin). Use the AdGuard rewrite and `networking.extraHosts`; test with `curl --resolve headscale.dragonlegion.be:443:192.168.1.20 https://headscale.dragonlegion.be/health`. |
| `tailscale status` says `Logged out.`, `tailscaled-autoconnect` stuck `activating` | `tailscaled` is retrying an old/stale key or hanging on unreachable control server. Fix DNS/traefik first, then `sudo systemctl restart tailscaled`. |
| `Received error: invalid pre auth key` | Plain "invalid" means the key prefix is not in Headscale's DB (wrong key, or DB recreated); expired/used keys produce their own messages. Verify with `sudo headscale preauthkeys list`, re-encrypt the host secret, deploy, then restart `tailscaled`. Note `tailscaled` keeps the old key in memory until restarted. |
| `nodes list` empty after deploy | Check `journalctl -u tailscaled -u tailscaled-autoconnect` on the host and `journalctl -u headscale -f` on condor; remember condor's Headscale must be up before clients can register. |
| `403`/blocked from a tailnet client through Traefik | The headscale router is using a chain with the Cloudflare allowlist (`chain-no-auth`). Use `chain-headscale`. |
