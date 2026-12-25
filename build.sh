#!/bin/bash
set -euo pipefail

root="$(cd -- "$(dirname -- "$0")" && pwd)"
stage="$(mktemp -d "${TMPDIR:-/tmp}/pupu-keyboard-dog.XXXXXXXX")"
trap 'rm -rf -- "$stage"' EXIT

name='pupu键盘侠.app'
bundle="$stage/$name"
assets="$root/assets"
source_image="$assets/小狗形象预览-扁平手绘-v2.png"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources" "$stage/ModuleCache"
cp "$root/Info.plist" "$bundle/Contents/Info.plist"
cp "$source_image" "$bundle/Contents/Resources/dog.png"
cp "$assets/耳机.png" "$bundle/Contents/Resources/headphones.png"
cp "$assets/提醒.png" "$bundle/Contents/Resources/calendar-reminder.png"

# Crop each symbol to the painted area before downsampling for the desktop overlay.
sips -c 944 616 --cropOffset 338 646 "$assets/音符1.png" --out "$stage/note-1.png" >/dev/null
sips -c 852 832 --cropOffset 524 460 "$assets/音符2.png" --out "$stage/note-2.png" >/dev/null
for note in note-1 note-2; do
    sips -Z 192 "$stage/$note.png" --out "$bundle/Contents/Resources/$note.png" >/dev/null
done

for size in 16 32 64 128 256 512 1024; do
    sips -z "$size" "$size" "$source_image" --out "$stage/icon-$size.png" >/dev/null
done
# ICNS encapsulates the PNG representations with four-byte type and length headers.
/usr/bin/perl - "$stage" "$bundle/Contents/Resources/Dog.icns" <<'PERL'
use strict;
use warnings;
my ($directory, $output) = @ARGV;
my @sizes = (16, 32, 64, 128, 256, 512, 1024);
my @types = qw(icp4 icp5 icp6 ic07 ic08 ic09 ic10);
my $chunks = '';
for my $i (0 .. $#sizes) {
    open my $png, '<:raw', "$directory/icon-$sizes[$i].png" or die $!;
    my $data = do { local $/; <$png> };
    $chunks .= pack('a4N', $types[$i], 8 + length($data)) . $data;
}
open my $icon, '>:raw', $output or die $!;
print {$icon} pack('a4N', 'icns', 8 + length($chunks)), $chunks;
close $icon or die $!;
PERL

swiftc -O -warnings-as-errors -target arm64-apple-macos14.0 -module-cache-path "$stage/ModuleCache" \
    "$root"/Sources/*.swift -o "$bundle/Contents/MacOS/PupuKeyboardDog"
plutil -lint "$bundle/Contents/Info.plist"
codesign --force --sign - "$bundle"
codesign --verify --deep --strict "$bundle"

# Copy the verified bundle onto the target volume before replacing the previous build.
staged_output="$(mktemp -d "$root/.pupu-build.XXXXXXXX")"
trap 'rm -rf -- "$stage" "$staged_output"' EXIT
ditto "$bundle" "$staged_output/$name"
if [[ -e "$root/$name" ]]; then
    mv "$root/$name" "$staged_output/previous.app"
fi
if ! mv "$staged_output/$name" "$root/$name"; then
    if [[ -d "$staged_output/previous.app" ]] && ! mv "$staged_output/previous.app" "$root/$name"; then
        trap 'rm -rf -- "$stage"' EXIT
        printf '上一版保存在 %s\n' "$staged_output/previous.app" >&2
    fi
    exit 1
fi
printf '%s\n' "$root/$name"
