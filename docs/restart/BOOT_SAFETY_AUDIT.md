# PatchNest boot safety audit

Audit date: 2026-08-06

## Confirmed defects

1. Backup names had minute-only resolution and could overwrite during repeated operations.
2. Backup copy failures and empty backups were not checked before patching.
3. Backup manifests had no digest for later recovery validation.
4. Embedded KPM validation could fail and still continue.
5. Repacked images were not unpack-tested before flashing.
6. A requested flash to a regular file could be reported as successful without flashing a device.
7. Block-device writes were not read back and compared with the source image.
8. Auto recovery selected the newest image by mtime without binding it to the target partition.
9. Auto recovery accepted manifest-less legacy images.
10. Normal unpatch could reuse a stale `new-boot.img` from an interrupted operation.

## Remediation

- Backup filenames now include seconds and the shell PID.
- Backup copy, size, unpack validation and SHA-256 are mandatory.
- Auto recovery requires a verified manifest whose `boot_image` matches the target partition; stored digests are enforced when present.
- Generated patched and unpatched images must pass `magiskboot unpack` before flash.
- Direct flash requires a block or character device.
- Block-device writes are read back for the exact source length and SHA-256 compared.
- Stale work artifacts are removed before normal unpatch.
- Embedded KPM validation is fail-closed.

## Remaining device gates

Static and mocked CI cannot prove boot success. Before release, test patch, reboot, unpatch, forced recovery and rollback on supported A/B and non-A/B devices. Character-device NAND flashing still cannot use the block-prefix readback helper and requires separate physical validation.
