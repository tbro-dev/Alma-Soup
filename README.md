# Alma-Soup

Alma-Soup prepares a fresh AlmaLinux 10 VPS for later application hosting. It updates the operating system, configures the host firewall and Fail2ban, hardens SSH, installs Caddy, and enables automatic DNF updates.

Alma-Soup does **not** install or secure PocketBase, configure your domain, create backups, or configure Hetzner's separate cloud firewall. Follow this guide in order, and do not run the installer until you have verified that you can log in with an SSH key.

## What you need

- A fresh VPS running **AlmaLinux 10**. These scripts are intended for AlmaLinux 10.
- A non-root administrator account on the VPS that can use `sudo`. The installer must be started with `sudo` from this account.
- Access to the VPS provider's web console in case you need to recover access.
- Git and an SSH client with `ssh` and `ssh-keygen`. On Windows, use Windows PowerShell with OpenSSH Client or Git Bash. Do not run either `PrepareSoup` helper on the VPS.

When configuring your provider's firewall, allow SSH (TCP port 22) so you can connect. HTTP (port 80) and HTTPS (port 443) are needed when you set up a public website. Do not open PocketBase's default port, 8090, to the public internet.

## 1. Before you begin: set up and test SSH access

SSH is the secure connection you use to control the VPS from your computer. The installer turns off SSH password logins, so first make sure SSH key login works.

### Run the preparation script on your computer

Download the repository to your computer and enter its folder:

```text
git clone https://github.com/tbro-dev/Alma-Soup.git Alma-Soup
cd Alma-Soup
```

On Windows, open PowerShell in the downloaded `Alma-Soup` folder and run:

```powershell
.\PrepareSoup.ps1
```

Or, on Linux/macOS, open a Bash terminal in the folder and run:

```bash
bash ./PrepareSoup.sh
```

Git Bash on Windows can also run `PrepareSoup.sh`. If Windows blocks the PowerShell script due to your execution policy, do not change the system-wide policy; use Git Bash or ask your administrator.

This first copy is on your computer so you can run the helper; you will make another copy on the VPS later.

The helper uses `~/.ssh/id_ed25519` if that key pair already exists. Otherwise, it creates one and asks you to choose a passphrase. It checks that the public and private keys match and restricts access to the private key. It displays the **public** key and pauses so you can add it to your VPS account. It never displays your private key. If your provider can add this key specifically to your non-root administrator account during setup, you can do that; otherwise, use the console steps below.

### Add the public key to your VPS account

Copy the public key printed by `PrepareSoup.sh`, open the VPS provider's web console, and sign in as root (or use `sudo` for the commands below). The key must be added to the non-root administrator account that you will use to run the installer.

In the commands below, replace `YOUR_USER` with the name of your non-root administrator account. These commands assume that account's home directory is `/home/YOUR_USER`.

```bash
YOUR_USER=your-admin-name
mkdir -p "/home/$YOUR_USER/.ssh"
chmod 700 "/home/$YOUR_USER/.ssh"
cat >> "/home/$YOUR_USER/.ssh/authorized_keys"
```

This adds the key without removing any keys already in the file. Paste the public key as one complete line, then press **Enter** and **Ctrl+D** to finish. Then run:

```bash
chown -R "$YOUR_USER:$YOUR_USER" "/home/$YOUR_USER/.ssh"
chmod 600 "/home/$YOUR_USER/.ssh/authorized_keys"
```

If the account's home directory is not `/home/YOUR_USER`, use its actual home directory in these commands. If you do not have a non-root account with `sudo` access, stop and ask your server administrator or provider for help setting one up.

### Finish the connection test

Return to the terminal running the preparation script and press **Enter**. Enter the administrator username and VPS IP address when asked. If SSH asks whether to trust the server, verify that it is your VPS before accepting. The helper first tests key-only SSH authentication, then opens an interactive session; it will not fall back to your account password. A passphrase-protected key may prompt for its passphrase more than once.

Keep this SSH session open throughout installation. If the script reports that key login failed, stop and check the username, server address, and `authorized_keys` entry. Do not run the installer until the test succeeds. Keep the provider's recovery console available as well.

## 2. Download Alma-Soup to the VPS

Run these commands in the SSH session opened by the preparation helper. First install Git if it is not already present:

```bash
sudo dnf install -y git
git clone https://github.com/tbro-dev/Alma-Soup.git
cd Alma-Soup
```

## 3. Check and run the installer

Make the scripts executable and check their syntax:

```bash
chmod +x InstallSoup.sh ValidateSoup.sh
bash -n InstallSoup.sh
bash -n ValidateSoup.sh
```

If both syntax checks finish without errors, run the installer:

```bash
sudo ./InstallSoup.sh
```

The installer changes SSH and firewall settings, updates the operating system, and installs services. It does not roll back earlier changes if it stops with an error. Read any error and get help before trying to run it again.

When it finishes, **do not close your original SSH session**. Open a second terminal on your computer and repeat the SSH connection test:

```bash
ssh YOUR_USER@SERVER_IP
```

Only continue once this new login works.

## 4. Validate the VPS

In an SSH session on the VPS, run:

```bash
cd Alma-Soup
sudo ./ValidateSoup.sh
```

Look for `[PASS]` messages and the final `VALIDATION SUCCESSFUL` summary. If you see `[FAIL]`, save the error message and investigate before deploying an application.

The validation script checks the local operating system, installed packages, service status, and selected configuration. It does not test access from outside the server, check Hetzner's cloud firewall, prove that a new SSH login works, enforce SELinux, or check backups. Do those checks separately.

## 5. Next steps

Alma-Soup is only the host setup. Before putting PocketBase online, separately configure and test its loopback-only binding, Caddy reverse proxy and HTTPS, restricted admin access, and backups with a tested restore process. Confirm from outside the VPS that port 8090 is not reachable.

## Troubleshooting

### `Permission denied` when running a script

Make the scripts executable again:

```bash
chmod +x InstallSoup.sh ValidateSoup.sh
```

### `/usr/bin/env: 'bash\r': No such file or directory`

This usually means the scripts have Windows-style line endings. On the VPS, install the line-ending converter and use it on the scripts:

```bash
sudo dnf install -y dos2unix
dos2unix InstallSoup.sh ValidateSoup.sh
```

### The installer says it must be run as root or cannot determine the invoking user

Run it from your non-root administrator account using `sudo`:

```bash
sudo ./InstallSoup.sh
```

Do not log in as root and run the script directly. The installer needs to identify the account that invoked `sudo`.

### The preparation helper cannot log in

Do not continue to the installer. Check that you entered the right username and VPS address, and that the displayed public key was added to that user's `authorized_keys` file with the permissions shown above. A prompt for your key's passphrase is normal; a request for the VPS account password means key login is not working.
