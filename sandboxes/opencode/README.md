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
  `sandbox-opencode-vm` systemd service.

## Isolation model

- QEMU runs as the dedicated host user `sandbox`, not as `mustachio`.
- nftables (`inet sandbox_egress`, output hook, matched on `meta skuid sandbox`):
  - public internet is allowed;
  - loopback, RFC1918/LAN, link-local, CGNAT and multicast are dropped;
  - the only host service reachable is `127.0.0.1:8080` (llama.cpp);
  - IPv6 from the sandbox uid is dropped.
- The only host filesystem exposed to the VM is `/var/lib/sandbox/inbox`,
  mounted at `/mnt/inbox` inside the guest as a 9p share. The real repo is
  never mounted.
- Host port forwards (SSH 2222, preview 3000/4173/5173) bind to host
  `127.0.0.1` only.
- Inside the guest the `agent` user has no sudo and no extra groups.

## One-time setup on andromeda (after deploying the config)

1. Re-login so `mustachio` picks up the new `sandbox` supplementary group.
2. Seed the git inbox (the inbox is a bare repo, host repo is `~/repos/bowerbird`):

   ```sh
   git init --bare --shared=group /var/lib/sandbox/inbox/bowerbird.git
   git -C ~/repos/bowerbird remote add inbox /var/lib/sandbox/inbox/bowerbird.git
   git -C ~/repos/bowerbird push inbox main
   ```

3. Start the VM:

   ```sh
   sudo systemctl start sandbox-opencode-vm
   journalctl -fu sandbox-opencode-vm
   ```

4. SSH in and bootstrap the workspace:

   ```sh
   ssh -p 2222 agent@127.0.0.1
   git clone /mnt/inbox/bowerbird.git ~/bowerbird
   cd ~/bowerbird
   opencode
   ```

## Review workflow

The agent commits on `agent/*` branches and pushes them to `/mnt/inbox/bowerbird.git`:

```sh
git -C ~/repos/bowerbird fetch inbox
git -C ~/repos/bowerbird log --oneline main..inbox/agent/<task>
git -C ~/repos/bowerbird diff main...inbox/agent/<task>
```

Merge/review on the host. To hand updates back to the VM, push `main` to the
inbox (`git push inbox main`) and pull inside the VM.

## State and ports

- Persistent VM disk: `/var/lib/sandbox/state/opencode-sandbox.qcow2`
  (delete it to reset the VM; rebuilds reuse it).
- Preview ports forwarded from host loopback: `3000`, `4173`, `5173`.
  Add more in both `forwardPorts` (guest `configuration.nix`) and
  `networking.firewall.allowedTCPPorts`.
- llama.cpp port is currently hardcoded to `8080` in `host.nix`
  (`egressRules`) and `opencode.json` (`baseURL`, host gateway `10.0.2.2`).
