# Installing the EFI boot: USB stick and internal storage

First make a boot stick, then, if you want, move everything onto the tablet's own eMMC so no stick is needed.

**How well this is tested:** booting from a stick and from the eMMC both work on one tablet. These written steps,
and `make-boot-stick.sh`, have not yet been followed from start to finish on a device. Keep your stick.

## What you need

* A Surface RT that is unlocked (Secure Boot off through [Yahallo](https://github.com/NekomimiRouter/yahallo)).
  Without that nothing here starts.
* A USB stick with a FAT32 partition.
* An ARM32 UEFI Shell (EDK2). It is not included here.
* A kernel built with the patches (`linux.efi`) and the EFI devicetree (`surface-rt-efi.dtb`), see
  [README.md](README.md).
* A Linux root filesystem for the tablet, on a microSD card or a second partition of the stick. It has to be
  ext4, which Windows cannot create, so make it on a Linux PC. Note its PARTUUID (`lsblk -o NAME,PARTUUID`).

## 1. Make the boot stick

### On a Linux PC

Mount the stick's FAT32 partition and run:

```sh
sh efi/make-boot-stick.sh -s shell.efi -k linux.efi -d surface-rt-efi.dtb -r <ROOT-PARTUUID> /path/to/stick
```

Add `-i initramfs` if your root filesystem needs one. The script only copies files and writes `startup.nsh`;
it does not format anything and stops if one of its files is already there.

### By hand, for example in Windows RT on the tablet

Copy the files to the stick so that it looks like this:

```
startup.nsh
EFI\BOOT\BOOTARM.EFI              (the ARM32 UEFI Shell)
EFI\SurfaceRT\linux.efi
EFI\SurfaceRT\surface-rt-efi.dtb
```

`startup.nsh` is a text file (Notepad will do). Keep the last command on one line:

```
@echo -off
fs0:
\EFI\SurfaceRT\linux.efi dtb=\EFI\SurfaceRT\surface-rt-efi.dtb root=PARTUUID=<ROOT-PARTUUID> rootwait ro console=tty0 cpuidle.off=1 panic=0
```

Then boot the tablet from the stick. Do not continue until that works.

## 2. Install on the internal eMMC (on the tablet)

> **This erases Windows.** The steps below delete the Windows partition to make room. Back up anything you want
> from it, and have Microsoft's Surface RT recovery image if you may want Windows back.

Run these as root in Linux on the tablet, booted from the stick. The layout used here:

| Partition | Size | Contents |
|---|---|---|
| Linux root | most of the disk | ext4 |
| EFI System | 256 MiB | FAT32, the same files as the stick |

```sh
apk add util-linux dosfstools e2fsprogs rsync
lsblk -o NAME,SIZE,FSTYPE,LABEL,PARTUUID,MOUNTPOINTS
```

Check which disk is the eMMC; here it is `/dev/mmcblk0`. A microSD card is also an `mmcblk` device.
**Never write to `mmcblk0boot0` or `mmcblk0boot1`:** they hold the firmware.

Save the partition table somewhere off the tablet:

```sh
sfdisk -d /dev/mmcblk0 > mmcblk0-partitions.txt
```

Change the partitions with `fdisk /dev/mmcblk0`: delete (`d`) the Windows partition, create (`n`) the Linux
partition leaving 256 MiB free, create (`n`) the EFI partition in that space, set its type (`t`) to
`EFI System`, then write (`w`). The partition numbers below (`p2` Linux, `p3` EFI) are examples; use yours.

Format the two new partitions:

```sh
mkfs.ext4 -L SRT_EMMC_ROOT /dev/mmcblk0p2
mkfs.vfat -F 32 -n SRT_EMMCEFI /dev/mmcblk0p3
```

Copy the running system, then point its `fstab` at the new root:

```sh
mkdir -p /mnt/root /mnt/esp /mnt/stick
mount /dev/mmcblk0p2 /mnt/root
rsync -aHAXx / /mnt/root/
blkid /dev/mmcblk0p2                 # note the PARTUUID
vi /mnt/root/etc/fstab               # change the line for /
```

`rsync -x` skips other mounted filesystems. If `/boot` is a separate one, copy it too.

Copy the stick to the EFI partition (use your stick's device name):

```sh
mount /dev/sda1 /mnt/stick
mount /dev/mmcblk0p3 /mnt/esp
cp -r /mnt/stick/. /mnt/esp/
vi /mnt/esp/startup.nsh              # root=PARTUUID= of the eMMC root
umount /mnt/esp /mnt/stick /mnt/root
```

Power off, remove the stick and the microSD card, and power on. The Surface logo stays for a few seconds, then
Linux starts. If it does not, boot from the stick again.

While both the stick and the eMMC are present, `fs0:` may be either of them, so change the kernel or command
line on both.
