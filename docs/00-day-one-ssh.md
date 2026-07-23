# День 1 — от коробки до `ssh homelab` (NixOS-издание)

Цель: NixOS на Samsung SSD, весь конфиг — в этом репозитории, доступ снаружи
через Tailscale. Есть два пути; выбери один.

## Путь A — «максимальный IaC» (nixos-anywhere, рекомендую)
Сервер ставится **с ноутбука одной командой**. Даже разметка диска — код
(`hosts/homelab/disko.nix`). Руками на сервере не делается ничего, кроме загрузки
с флешки.

1. **Флешка**: обычный NixOS minimal ISO (nixos.org → Download → Minimal).
   `dd` как обычно, ОСТОРОЖНО с `of=`.
2. **BIOS**: UEFI boot с флешки; Restore on AC Power Loss → Power On; XMP включить.
3. Загрузился live-образ → на экране будет предложено задать пароль:
   `passwd` → узнать IP: `ip -4 a`. Это ВСЯ ручная работа на сервере.
4. **На ноутбуке** — узнать точный by-id путь Samsung-диска:
   `ssh nixos@192.168.1.50 -- lsblk -o NAME,SIZE,MODEL && ssh nixos@192.168.1.50 -- ls -l /dev/disk/by-id/`
   → вписать его в `hosts/homelab/disko.nix` (строка REPLACE_ME).
   Туда же — свой публичный ключ в `modules/base.nix`.
5. **Установка одной командой с ноутбука** (сотрёт Samsung SSD — перепроверь by-id!):
   ```
   nix run github:nix-community/nixos-anywhere -- \
     --flake .#homelab \
     --generate-hardware-config nixos-generate-config hosts/homelab/hardware-configuration.nix \
     --target-host nixos@192.168.1.50
   ```
   Она разметит диск по disko.nix, соберёт систему из флейка, поставит и перезагрузит.
6. Закоммить сгенерированный `hardware-configuration.nix` — теперь репозиторий
   описывает сервер полностью.

Требование пути A: на ноутбуке нужен Nix (на любом Linux/macOS:
`sh <(curl -L https://nixos.org/nix/install)`; на Windows — внутри WSL2).

## Путь B — классический (если A застрянет)
Обычный установщик NixOS с флешки → минимальная установка на Samsung →
после первой загрузки: склонировать репу, скопировать сгенерированный
`/etc/nixos/hardware-configuration.nix` в `hosts/homelab/`,
`sudo nixos-rebuild switch --flake .#homelab`. Дальше всё то же самое.

## После установки (оба пути)
1. Проверка входа: `ssh ops@192.168.1.50` — должен пустить по ключу.
   Пароли выключены декларативно (`PasswordAuthentication = false`), root закрыт.
2. **DHCP reservation** на роутере → всегда 192.168.1.50.
3. **Tailscale** (сервис уже включён конфигом, осталось залогинить устройство):
   `ssh ops@192.168.1.50 -- sudo tailscale up`
   → открыть выданную ссылку, подтвердить. Поставить Tailscale на ноутбук.
4. `~/.ssh/config` на ноутбуке:
   ```
   Host homelab
       HostName homelab
       User ops
   ```
5. Финальная проверка:
   `ssh homelab 'hostnamectl && free -m && systemctl --failed'`
   `systemctl --failed` пустой → день первый закрыт.

## Как теперь выглядит ЛЮБОЕ изменение сервера
```
vim modules/что-нибудь.nix
nix flake check
git commit -am "base: ..."
nixos-rebuild switch --flake .#homelab --target-host ops@homelab --use-remote-sudo
```
Откат: `git revert` + тот же switch, либо в меню загрузчика выбрать предыдущее
поколение. Руками на сервере не меняется ничего — `users.mutableUsers = false`
это физически закрепляет.
