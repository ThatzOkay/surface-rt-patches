#!/bin/sh
# Put the files for a native EFI boot on a FAT32 volume (USB stick).
# Only copies files into an already mounted directory: it does not partition,
# format or need root, and it never overwrites an existing file.
set -eu

usage() {
	cat >&2 <<'EOF'
usage: make-boot-stick.sh -s SHELL.efi -k linux.efi -d FILE.dtb -r PARTUUID
                          [-i initramfs] DIRECTORY

  -s  ARM32 UEFI Shell, copied to EFI/BOOT/BOOTARM.EFI
  -k  kernel built with the EFI stub
  -d  EFI devicetree
  -r  PARTUUID of the Linux root partition (lsblk -o NAME,PARTUUID)
  -i  initramfs (optional)
  DIRECTORY  mount point of the FAT32 stick
EOF
	exit 2
}

die() {
	echo "make-boot-stick: $*" >&2
	exit 1
}

shell= kernel= dtb= root= initrd=
while getopts s:k:d:r:i: opt; do
	case $opt in
	s) shell=$OPTARG ;;
	k) kernel=$OPTARG ;;
	d) dtb=$OPTARG ;;
	r) root=$OPTARG ;;
	i) initrd=$OPTARG ;;
	*) usage ;;
	esac
done
shift $((OPTIND - 1))
[ $# -eq 1 ] && [ -n "$shell" ] && [ -n "$kernel" ] && [ -n "$dtb" ] &&
	[ -n "$root" ] || usage
dest=$1

[ -d "$dest" ] || die "$dest is not a directory"
case $root in
*[!0-9a-fA-F-]*) die "'$root' is not a PARTUUID" ;;
esac
for f in "$shell" "$kernel" "$dtb" ${initrd:+"$initrd"}; do
	[ -f "$f" ] || die "no such file: $f"
done
# FAT ignores case, so look for existing files the same way.
for f in startup.nsh EFI/BOOT/BOOTARM.EFI EFI/SurfaceRT/linux.efi \
	EFI/SurfaceRT/surface-rt-efi.dtb EFI/SurfaceRT/initramfs; do
	found=$(find "$dest" | grep -ixF -- "$dest/$f" || true)
	[ -z "$found" ] || die "$found already exists, not overwriting"
done

mkdir -p "$dest/EFI/BOOT" "$dest/EFI/SurfaceRT"
cp "$shell" "$dest/EFI/BOOT/BOOTARM.EFI"
cp "$kernel" "$dest/EFI/SurfaceRT/linux.efi"
cp "$dtb" "$dest/EFI/SurfaceRT/surface-rt-efi.dtb"
initrd_arg=
if [ -n "$initrd" ]; then
	cp "$initrd" "$dest/EFI/SurfaceRT/initramfs"
	initrd_arg=' initrd=\EFI\SurfaceRT\initramfs'
fi

# The EDK2 shell expects CRLF line endings.
printf '%s\r\n' \
	'@echo -off' \
	'# fs0: is the volume the shell started from; check with "map -r".' \
	'fs0:' \
	"\\EFI\\SurfaceRT\\linux.efi dtb=\\EFI\\SurfaceRT\\surface-rt-efi.dtb$initrd_arg root=PARTUUID=$root rootwait ro console=tty0 cpuidle.off=1 panic=0" \
	>"$dest/startup.nsh"
sync

echo "Done. Unmount $dest before pulling the stick."
