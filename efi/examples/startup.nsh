@echo -off
# Example only: copy to the root of the USB stick (next to EFI\BOOT\BOOTARM.EFI,
# the ARM EFI Shell). The shell runs it on start. Lines starting with # are comments.
#
# Replace <ROOT-PARTUUID> with the PARTUUID of the root partition. fs0: is the
# stick the shell started from; check with `map -r` and change it if needed.
# Do not use `for %v run (0 1 2 ...)`: in the EDK2 shell `run` takes a
# (start end) range and the list form ends the script.
fs0:
echo Surface RT EFI
echo   Q             : EFI shell
echo   any other key : boot Linux
pause
# keep the EFI memory map for later comparison
memmap > efi-memmap.txt
# cpuidle.off=1 keeps CC6/C7 (experimental) off. Drop initrd= if there is none.
\EFI\SurfaceRT\linux.efi dtb=\EFI\SurfaceRT\surface-rt-efi.dtb initrd=\EFI\SurfaceRT\initramfs root=PARTUUID=<ROOT-PARTUUID> rootwait ro console=tty0 console=ttyS0,115200n8 earlyprintk loglevel=8 ignore_loglevel efi=debug memblock=debug cpuidle.off=1 panic=0
