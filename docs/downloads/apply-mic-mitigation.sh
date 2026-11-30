#!/usr/bin/env bash
set -euo pipefail

if (( EUID != 0 )); then
    printf 'Run this script as root.\n' >&2
    exit 1
fi

rule_name='72-local-block-audio-capture.rules'
rule_url="https://echobreak.space/downloads/${rule_name}"
rule_path="/etc/udev/rules.d/${rule_name}"

for cmd in curl cmp mktemp install udevadm dnf; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        printf 'Required command not found: %s\n' "$cmd" >&2
        exit 1
    fi
done

workdir="$(mktemp -d)"
trap 'rm -rf -- "$workdir"' EXIT

printf '%s\n' \
    'SUBSYSTEM=="sound", KERNEL=="pcmC*D*c", TAG-="uaccess", MODE="0000"' \
    > "$workdir/expected.rules"

curl --fail --silent --show-error \
    --proto '=https' --connect-timeout 10 --max-time 30 \
    --output "$workdir/downloaded.rules" "$rule_url"

if ! cmp -s "$workdir/expected.rules" "$workdir/downloaded.rules"; then
    printf 'Downloaded rule does not match the expected rule. No changes made.\n' >&2
    exit 1
fi

if [[ -L "$rule_path" ]]; then
    printf 'Refusing to replace a symbolic link: %s\n' "$rule_path" >&2
    exit 1
elif [[ -e "$rule_path" ]]; then
    if [[ ! -f "$rule_path" ]] || ! cmp -s "$workdir/expected.rules" "$rule_path"; then
        printf 'A different rule already exists at %s. Review it before continuing.\n' \
            "$rule_path" >&2
        exit 1
    fi
else
    install -o root -g root -m 0644 "$workdir/downloaded.rules" "$rule_path"
fi

udevadm control --reload-rules
udevadm trigger --action=change --subsystem-match=sound --sysname-match='pcmC*D*c'
udevadm settle --timeout=30

dnf -y remove mesh-agent-lesson-log uds-system-agent
dnf -y remove mos-identify dit-support

printf '\nRule installed and both DNF commands completed.\n'
printf 'Reboot when safe, then verify capture permissions and speaker playback.\n'
printf 'Running `stat -c \'%a %n\' /dev/snd/pcmC*D*c` should show mode 0 for every capture node.\n'
