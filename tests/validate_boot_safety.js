#!/usr/bin/env node
'use strict';

const fs = require('node:fs');
const assert = require('node:assert/strict');

const util = fs.readFileSync('module/patch/util_functions.sh', 'utf8');
const patch = fs.readFileSync('module/patch/boot_patch.sh', 'utf8');
const unpatch = fs.readFileSync('module/patch/boot_unpatch.sh', 'utf8');

function contains(text, needle, message) {
  assert.ok(text.includes(needle), message);
}

contains(util, 'verify_block_image_prefix()', 'block readback verification helper missing');
contains(util, '[ -s "$_source" ]', 'empty flash sources are not rejected');
contains(util, 'return 6', 'readback mismatch does not have a hard failure code');
contains(util, 'blockdev --setrw "$_target"', 'setrw result is not checked');
contains(util, 'flash_eraseall "$_target" >&2 || return 5', 'MTD erase failure is ignored');

contains(patch, 'date +%y%m%d%H%M%S', 'backup filenames lack second-level uniqueness');
contains(patch, 'backup_sha256', 'backup digest is not persisted');
contains(patch, 'Validating patched boot image', 'patched image is not validated before flash');
contains(patch, 'Successfully Flashed and Verified', 'patch path does not require readback verification');
contains(patch, 'target is not a block or character device', 'patch path can report false flash success');
assert.ok(!patch.includes('(proceeding)'), 'unverified embedded KPMs still proceed');

contains(unpatch, 'rm -f kernel kernel.ori new-boot.img', 'stale work artifacts are reusable');
contains(unpatch, 'no verified backup matches target', 'auto recovery is not target-bound');
contains(unpatch, 'backup_verified', 'auto recovery accepts unverified backup manifests');
contains(unpatch, 'backup_sha256', 'auto recovery does not verify stored backup digest');
contains(unpatch, 'Validating unpatched boot image', 'normal unpatch output is not validated');
contains(unpatch, 'Flash successful and verified', 'unpatch path lacks readback verification');
assert.ok(!unpatch.includes('found backup boot.img ,use it for recovery'), 'stale new-boot.img branch remains');

console.log('Boot safety invariants validated.');
