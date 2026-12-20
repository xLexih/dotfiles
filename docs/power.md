# Power

Click the battery or profile icon in the bar to cycle through the three
power profiles. The laptop uses TLP. Other hosts use `power-profiles-daemon`
(`global/power.nix`).

On the laptop, plugging in selects **balanced** and unplugging selects
**power-saver**. Select **performance** manually. The settings come from
`hosts/laptop/power.nix`.

| Profile | CPU | Screen and effects |
| --- | --- | --- |
| performance | turbo, performance EPP | 240 Hz, blur, shadows, animations |
| balanced | turbo, balance_performance EPP | 240 Hz, blur, shadows, animations |
| power-saver | no turbo, power EPP, iGPU capped at 900 MHz | 60 Hz, no blur, shadows or animations |

With turbo on, a fixed CPU workload used 2.7 times as much energy on this
laptop. Idle and light loads showed little difference between profiles.

`power-profile-hook.service` runs after TLP at boot. Its path unit watches
`/run/tlp/last_pwr` for later changes. The hook checks the physical AC input,
not the selected profile: it binds Ethernet and starts NVIDIA Dynamic Boost
on AC, then unbinds Ethernet and stops Dynamic Boost on battery. Selecting
performance on battery does not turn either back on. Unbinding lets the NIC
reach D3cold. On AC, Dynamic Boost raised measured GPU power from 115 to 120 W.

TLP alone sets the laptop's writeback and expiry timers: 15 seconds in
performance, 60 seconds in balanced and power-saver. On hosts without TLP,
`modules/performance.nix` sets the writeback interval to 15 seconds.

`power-profile-session.service` follows the active profile over D-Bus. At
login, on profile changes and after a Hyprland config reload, it applies the
effects and picks the lowest or highest refresh rate at the internal panel's
current resolution. External displays keep their configured modes.

## Check the laptop power policy

After a cold boot on AC or battery, run:

```bash
journalctl -b -u power-profile-hook.service
systemctl is-active nvidia-powerd.service
ls -l /sys/bus/pci/devices/0000:3a:00.0/driver
sysctl vm.dirty_writeback_centisecs vm.dirty_expire_centisecs
```

Only on AC should `nvidia-powerd` be active and the Ethernet `driver` link
exist. Both `sysctl` values should be `1500` in performance and `6000` in
the other profiles.

In power-saver, run `hyprctl reload`. Check `hyprctl monitors` for 60 Hz
on the internal panel and `hyprctl getoption animations.enabled` for
disabled animations.

## Laptop graphics and sleep

The laptop's NVIDIA GPU stays powered off unless something asks for it
(`modules.hardware.graphics.nvidia.hybrid.offloadOnly`): desktop programs
only see the Intel GPU. Steam, Heroic, Lutris and Prism Launcher run on the
NVIDIA GPU; anything else can with `nvidia-offload <command>`. Check whether
it is powered off with
`cat /sys/bus/pci/devices/0000:01:00.0/power/runtime_status` (`suspended`).

An external display attached to the NVIDIA GPU at login keeps it awake: the
`start-hyprland` wrapper then gives the compositor the NVIDIA EGL driver so it
can render to that display. Displays plugged in later need a Hyprland restart.

Closing the laptop lid only turns the panel off, so work keeps running.
`Fn + F1` suspends, then hibernates after 30 minutes. Swap is zswap in front
of a 40 GB partition (`modules.performance.swap = "zswap"`), large enough to
hibernate; the desktop keeps zram only.

The laptop's disks are not encrypted yet. LUKS for `ROOT`, `DATA` and the
swap partition is planned; the unallocated space at the end of the disk leaves
room to migrate.

Nix builds use at most `modules.performance.buildThreads` CPU threads (28 of
32 on the laptop, 12 of 16 on the desktop) at batch priority.

## Laptop charging

The laptop charges to 100% and has no working charge limit. The EC ends every
charge at about 16.75 V (4.19 V per cell), well below the 17.8 V the pack is
rated for.

`hosts/laptop/uniwill.nix` builds `uniwill_gm6ix`, a copy of the mainline
`uniwill-laptop` driver restricted to this barebone's features. It isn't
loaded automatically: it needs `force=1`, which taints the kernel, and its
charge modes don't change anything here. On 2026-11-03 the EC was in
Standard. A charge from 77% in Trickle (TUXEDO's Stationary) also ended at
16.75 V and reached 100%. TUXEDO units with the same EC charge to a lower
voltage in Stationary
([TCC issue #268](https://github.com/tuxedocomputers/tuxedo-control-center/issues/268)).

At 5% charge, UPower hibernates the laptop to keep the battery above its
cutoff voltage.

<div align="right">

Updated by GPT-6.3 Astra

</div>
