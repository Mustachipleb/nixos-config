# OpenCode sandbox (`opencode-sandbox`)

A headless NixOS VM for running OpenCode unattended. The VM is the security
boundary; the host-side glue in `host.nix` keeps QEMU on a dedicated uid and
filters that uid's egress.

## Pieces

- `configuration.nix` — guest NixOS config (`nixosConfigurations.opencode-sandbox`).
- `opencode.json` — guest OpenCode system config (`/etc/opencode/opencode.json`),
  pointed at the host's llama.cpp through the QEMU user-network gateway.
  Runtime state lives under `/home/agent/.config/opencode` (owned by `agent`).
- `host.nix` — imported by `andromeda`: `sandbox` user + group, `/var/lib/sandbox`
  directories, UID-scoped nftables egress table, and the
  `sandbox-opencode-vm` systemd service with systemd confinement of the QEMU
  process (no capabilities, read-only system, hidden home/proc, write access
  limited to VM disk and temp dir).

## Isolation model

- QEMU runs as the dedicated host user `sandbox`, not as `mustachio`.
- nftables (`inet sandbox_egress`, output hook, matched on `meta skuid sandbox`):
  - public internet is allowed;
  - loopback, RFC1918/LAN, link-local, CGNAT and multicast are dropped;
  - the only host service reachable is `127.0.0.1:8080` (llama.cpp);
  - IPv6 from the sandbox uid is dropped.
- There is **no host filesystem share** into the VM and no 9p device. Code
  exchange is done with git over SSH to the guest (`ssh://agent@127.0.0.1:2222/...`),
  using a bare repo inside the guest at `/home/agent/inbox/bowerbird.git`.
  The host initiates every SSH/git connection; the guest cannot reach the host
  except the allowed llama.cpp port.
- Host port forwards (SSH 2222, preview 3000/4173/5173) bind to host
  `127.0.0.1` only.
- Inside the guest the `agent` user has no sudo and no extra groups.
- On the host, the `sandbox-opencode-vm` systemd unit confines the QEMU
  process: unprivileged `sandbox` uid, empty capability bounding set,
  `ProtectSystem=strict` with writes only to VM disk/temp,
  `ProtectHome`, `PrivateTmp`, `ProtectProc=invisible`, and related kernel
  protections. This is a second line of defence if a QEMU/KVM escape ever
  turns guest code into a host process.
- Docker runs **rootless** as the `agent` user inside the VM (user lingering
  enabled so the daemon starts at boot). There is no rootful daemon and no
  `docker` group; containers therefore stay unprivileged and their network
  traffic still passes through the QEMU process on the host, where the
  `sandbox` uid egress rules apply.

## One-time setup on andromeda (after deploying the config)

1. Start the VM:

   ```sh
   sudo systemctl start sandbox-opencode-vm
   journalctl -fu sandbox-opencode-vm
   ```

2. SSH in and create the guest-side git inbox + workspace:

   ```sh
   ssh -p 2222 agent@127.0.0.1
   git init --bare ~/inbox/bowerbird.git
   git clone ~/inbox/bowerbird.git ~/bowerbird
   ```

3. On the host, add the guest as a git remote and seed `main`:

   ```sh
   git -C ~/repos/bowerbird remote add sandbox ssh://agent@127.0.0.1:2222/home/agent/inbox/bowerbird.git
   git -C ~/repos/bowerbird push sandbox main
   ```

4. Inside the VM, pull the seed and start OpenCode:

   ```sh
   cd ~/bowerbird && git pull origin main && opencode
   ```

### Migrating from the old `/mnt/inbox` mount

Inside the VM:

```sh
mkdir -p ~/inbox && git init --bare ~/inbox/bowerbird.git
git -C ~/bowerbird remote set-url origin ~/inbox/bowerbird.git
git -C ~/bowerbird push -u origin main
# push any other local branches you want the host to see
```

Then on the host switch the remote to the `sandbox` URL above and fetch.
The old `/var/lib/sandbox/inbox` directory is no longer configured or mounted
and can be removed manually once you've verified the new flow.

## Docker (rootless, inside the guest)

The `agent` user gets a rootless Docker daemon and `docker` / `docker-compose`
on PATH. Login shells get `DOCKER_HOST=unix://$XDG_RUNTIME_DIR/docker.sock`.

```sh
docker info
docker run --rm hello-world
docker compose up -d
```

If `DOCKER_HOST` is missing in a non-login context:

```sh
export DOCKER_HOST="unix://${XDG_RUNTIME_DIR:-/run/user/$UID}/docker.sock"
```

## Review workflow

The agent commits on `agent/*` branches and pushes them to its local bare repo
`~/inbox/bowerbird.git`:

```sh
git -C ~/repos/bowerbird fetch sandbox
git -C ~/repos/bowerbird log --oneline main..sandbox/agent/<task>
git -C ~/repos/bowerbird diff main...sandbox/agent/<task>
```

Merge/review on the host. To hand updates back to the VM, push `main` to the
guest bare repo (`git push sandbox main`); inside the VM, `git pull origin main`.

## State and ports

- Persistent VM disk: `/var/lib/sandbox/state/opencode-sandbox.qcow2`
  (delete it to reset the VM; rebuilds reuse it).
- Preview ports forwarded from host loopback: `3000`, `4173`, `5173`.
  Add more in both `forwardPorts` (guest `configuration.nix`) and
  `networking.firewall.allowedTCPPorts`.
- llama.cpp port is currently hardcoded to `8080` in `host.nix`
  (`egressRules`) and `opencode.json` (`baseURL`, host gateway `10.0.2.2`).
