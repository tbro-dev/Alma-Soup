#!/usr/bin/env bash

set -Eeuo pipefail

die() {
    printf '\nERROR: %s\n' "$*" >&2
    exit 1
}

handle_interrupt() {
    printf '\nInterrupted. No server changes were made by this script.\n' >&2
    exit 130
}

trap handle_interrupt INT
trap 'printf "\nTerminated. No server changes were made by this script.\n" >&2; exit 143' TERM

if [[ "${EUID}" -eq 0 ]]; then
    die "Run this script from your local, non-root account, not as root on the VPS."
fi

for command_name in ssh-keygen ssh head; do
    command -v "$command_name" >/dev/null 2>&1 \
        || die "Required command not found: ${command_name}. Install an SSH client and try again."
done

KEY_FILE="${1:-${HOME}/.ssh/id_ed25519}"
if [[ "${KEY_FILE}" != /* ]]; then
    KEY_FILE="${PWD}/${KEY_FILE}"
fi
PUBLIC_KEY_FILE="${KEY_FILE}.pub"
KEY_DIRECTORY="$(dirname "$KEY_FILE")"

if [[ -f "${KEY_FILE}" && -f "${PUBLIC_KEY_FILE}" ]]; then
    printf 'Using existing SSH key: %s\n' "${KEY_FILE}"
elif [[ -e "${KEY_FILE}" || -e "${PUBLIC_KEY_FILE}" ]]; then
    die "Only one file of the SSH key pair exists. Resolve the incomplete key pair before continuing; no files were changed."
else
    if [[ ! -d "${KEY_DIRECTORY}" ]]; then
        mkdir -p "${KEY_DIRECTORY}"
        chmod 700 "${KEY_DIRECTORY}"
    fi
    umask 077
    printf 'Creating an Ed25519 SSH key at %s\n' "${KEY_FILE}"
    ssh-keygen -t ed25519 -C "Alma-Soup setup" -f "${KEY_FILE}"
fi

[[ -s "${KEY_FILE}" ]] || die "Private key is missing or empty: ${KEY_FILE}"
[[ -s "${PUBLIC_KEY_FILE}" ]] || die "Public key is missing or empty: ${PUBLIC_KEY_FILE}"
ssh-keygen -lf "${PUBLIC_KEY_FILE}" >/dev/null \
    || die "The public key is invalid: ${PUBLIC_KEY_FILE}"

if KEY_MODE="$(stat -c '%a' "${KEY_FILE}" 2>/dev/null)"; then
    :
elif KEY_MODE="$(stat -f '%Lp' "${KEY_FILE}" 2>/dev/null)"; then
    :
else
    die "Cannot check private-key permissions. Check that ${KEY_FILE} is readable only by you."
fi

[[ "${KEY_MODE}" =~ ^[0-7]{3,4}$ ]] \
    || die "Could not understand the private-key permissions: ${KEY_MODE}"

if (( (8#${KEY_MODE} & 077) != 0 )); then
    printf 'Tightening private-key permissions to owner-only access.\n'
    chmod 600 "${KEY_FILE}" \
        || die "Could not secure private-key permissions for ${KEY_FILE}."
fi

if ! DERIVED_PUBLIC_KEY="$(ssh-keygen -y -f "${KEY_FILE}")"; then
    die "Could not read the private key. Check that it is valid and enter its passphrase if prompted."
fi

read -r DERIVED_KEY_TYPE DERIVED_KEY_DATA _ <<< "${DERIVED_PUBLIC_KEY}"
read -r STORED_KEY_TYPE STORED_KEY_DATA _ <<< "$(head -n 1 "${PUBLIC_KEY_FILE}")"

if [[ "${DERIVED_KEY_TYPE}" != "${STORED_KEY_TYPE}" \
    || "${DERIVED_KEY_DATA}" != "${STORED_KEY_DATA}" ]]; then
    die "The private and public key files do not match. No files were overwritten."
fi

printf '\nYour public key (safe to add to your VPS account):\n\n'
cat "${PUBLIC_KEY_FILE}"
printf '\n'
printf 'Do not share the private key: %s\n' "${KEY_FILE}"
printf '\n'
printf 'Add the public key above to your non-root administrator account using your VPS provider console.\n'
printf 'Press Enter after it has been added, or Ctrl+C to stop.\n'
read -r

read -r -p "VPS administrator username: " VPS_USER
[[ "${VPS_USER}" =~ ^[A-Za-z0-9._-]+$ ]] \
    || die "Enter a username containing only letters, numbers, periods, underscores, or hyphens."

read -r -p "VPS IP address or hostname: " VPS_HOST
[[ -n "${VPS_HOST}" \
    && "${VPS_HOST}" != -* \
    && "${VPS_HOST}" != *[[:space:]@/]* ]] \
    || die "Enter an IP address or hostname without spaces, @, /, or a leading hyphen."

SSH_TARGET="${VPS_USER}@${VPS_HOST}"
SSH_OPTIONS=(
    -i "${KEY_FILE}"
    -o IdentitiesOnly=yes
    -o PreferredAuthentications=publickey
    -o PasswordAuthentication=no
    -o KbdInteractiveAuthentication=no
    -o ConnectTimeout=10
)

printf '\nTesting key-only SSH authentication to %s...\n' "${SSH_TARGET}"
printf 'This test will not open an interactive shell or fall back to your VPS account password.\n'
if ! ssh "${SSH_OPTIONS[@]}" -T "${SSH_TARGET}" true; then
    die "SSH key authentication failed. Check the username, address, host fingerprint, and authorized_keys entry."
fi

printf '\nKey-based SSH authentication succeeded. Opening an interactive session.\n'
printf 'If login succeeds, this terminal becomes your SSH session. Keep it open while you install Alma-Soup.\n\n'
if ! ssh "${SSH_OPTIONS[@]}" "${SSH_TARGET}"; then
    die "The interactive SSH connection failed after the key test. Check the connection before running InstallSoup.sh."
fi

printf '\nSSH session closed. Re-run this script if you need to connect again.\n'
