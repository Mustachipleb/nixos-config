let
  # Shared dev key; authorized for SSH on circinus. circinus had no agenix
  # secrets before the tailnet work — if you want circinus-local recipients
  # (e.g. its host key from /etc/ssh/ssh_host_ed25519_key.pub), add them here
  # and re-encrypt the .age files with `agenix -e`.
  mustachio = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOw3bIQ+Ss8sjcYU5QyADiVs+ymCcRw0/4mi/Yk3LGxI mustachio@andromeda.dragonlegion.be";
in
{
  # Tailscale auth key — PLACEHOLDER content. Re-encrypt with the real key
  # from the Tailscale admin console:
  #   agenix -e machines/circinus/secrets/tailscale-authkey.age
  "tailscale-authkey.age".publicKeys = [ mustachio ];
}
