# 06 — MiniDLNA (media server on the LAN)

DLNA server for TVs and players on the home network. systemd unit `minidlna`
(no `MemoryMax`, see `ram-budget.md`), serves video from `/srv/videos` (owner `ops`, mode 0755).
Database and thumbnails in `/var/cache/minidlna`. Shows up on clients under the
host name, `homelab`.

LAN only: TCP 8200 and UDP 1900 are open on `enp34s0`, nothing else. Not
reachable over Tailscale in practice, because discovery is LAN multicast.

## Add videos
```sh
rsync -P movie.mkv ops@homelab:/srv/videos/
```
inotify picks new files up within a minute; no restart needed.

## Verify
```sh
ssh homelab 'systemctl status minidlna'
curl http://homelab:8200/
```
The TV should list `homelab` as a media source.

## Roll back / remove
Drop `./modules/minidlna.nix` from `flake.nix` and deploy; the firewall ports
close with it. Files in `/srv/videos` stay.
