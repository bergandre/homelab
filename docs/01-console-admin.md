# 01 — Console admin (break-glass) and sops bootstrap

`admin` is a password-only account for the physical console (keyboard +
monitor on the box). It cannot log in over SSH (`AllowUsers ops`). Use it when
the ops SSH key is lost or the network is down.

## How it works
- `secrets/homelab.yaml` holds `admin-password-hash` (yescrypt), encrypted with
  sops to two age recipients listed in `.sops.yaml`:
  - workstation key: `~/.config/sops/age/keys.txt` — back this up off-machine
  - host key: derived from `/etc/ssh/ssh_host_ed25519_key`
- At activation sops-nix decrypts it to `/run/secrets-for-users/` before users
  are created; `users.users.admin.hashedPasswordFile` points there.

## Change the password
```sh
nix shell nixpkgs#mkpasswd nixpkgs#sops -c sh -c \
  'printf "admin-password-hash: %s\n" "$(mkpasswd -m yescrypt)" \
   | sops encrypt --filename-override secrets/homelab.yaml /dev/stdin > secrets/homelab.yaml'
```
Then commit and deploy as usual.

## Verify
```sh
ssh homelab 'id admin; sudo ls -l /run/secrets-for-users/'
ssh -o IdentitiesOnly=yes -i ~/.ssh/id_ed25519 admin@homelab true   # must be denied
```
Then log in as `admin` on the physical console once.

## Host reinstalled → host key changed
The server can no longer decrypt. Re-derive and re-encrypt:
```sh
ssh-keyscan -t ed25519 homelab | grep -v '^#' | awk '{print $2" "$3}' | nix run nixpkgs#ssh-to-age
# put the result into .sops.yaml (&homelab), then:
nix shell nixpkgs#sops -c sops updatekeys secrets/homelab.yaml
```

## Unsigned paths on deploy
Locally built paths are unsigned; the host accepts them because `ops` is in
`nix.settings.trusted-users`. If that is ever lost, bootstrap one deploy by
copying as root:
```sh
nix copy --to 'ssh://ops@homelab?remote-program=sudo%20nix-store' <system path>
```

## Roll back
`git revert` the commit and redeploy, or boot the previous generation. SSH
access for `ops` does not depend on any of this.
