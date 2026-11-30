# Frosty.exe

**Frosty.exe** is an interactive, Bash-based server management and deployment installer for Pterodactyl, PufferPanel, Docker, VPS environments, JTG Panel, and related infrastructure tools.

It provides a terminal menu for installing, configuring, updating, repairing, and managing supported services on Linux servers.

> **⚠️ Warning:** This installer modifies system packages, network configurations, and background services, and requires `root` privileges. Always create a system snapshot or back up important data before use.

---

## 📋 Table of Contents

- [Features](#-features)
- [Requirements](#-requirements)
- [Installation](#-installation)
- [Usage](#-usage)
- [Main Components](#-main-components)
- [Service Details](#-service-details)
- [Logging](#-logging)
- [Project Structure](#-project-structure)
- [Security Notes](#-security-notes)
- [License](#-license)
- [Author](#-author)

---

## ✨ Features

- Interactive terminal interface with responsive layouts
- Pterodactyl panel and Wings installation
- PufferPanel installation and management
- JTG Panel support
- VPS bot setup
- Docker and Docker health diagnostics
- KVM and Docker VPS provisioning
- Cloudflare Tunnel setup
- PHP, MariaDB, Redis, Composer, and Nginx setup
- Blueprint framework, themes, and extension management
- Hypervisor support for Proxmox VE
- Service repair and restart tools
- Automatic system detection and safety checks
- `systemd` and `PM2` service support

---

## 💻 Requirements

| Requirement | Details |
| :--- | :--- |
| **Privileges** | Root access (`sudo su` or `root` user) |
| **Operating System** | Linux server (Ubuntu or Debian) |
| **Architectures** | `x86_64`, `aarch64` |
| **Network** | Active internet access |
| **Disk Space** | At least **5 GB** of available disk space recommended |

### Supported Operating Systems

- Ubuntu 20.04
- Ubuntu 22.04
- Ubuntu 24.04
- Ubuntu 26.04
- Debian 11
- Debian 12
- Debian 13

---

## 🚀 Installation

Run the installer with `root` privileges:

```bash
bash <(curl -s https://frostyy.bond/)
```

---

## 🧭 Usage

After launching the installer, select an option from the main menu:

1. **Panels & VPS Bot** — Install and manage Pterodactyl, PufferPanel, JTG Panel, and VPS bots.
2. **Toolbox** — Install core stack dependencies (Docker, PHP, MariaDB, Redis, Nginx, Cloudflare Tunnel) and run diagnostics.
3. **VPS Installer** — Provision KVM or Docker-based virtual private servers.
4. **Repair / Start All Services** — Recover broken installations and restart background services.
5. **Hypervisor** — Access Proxmox VE hypervisor utilities and management tools.
6. **Exit** — Close the installer.

### Menu Controls

- **Navigate:** Arrow keys (`Up` / `Down`) or `j` / `k`
- **Quick Select:** Number keys (`1`–`6`)
- **Confirm:** `Enter`
- **Exit:** `q`

---

## 🧩 Main Components

Frosty.exe is modularized under the `lib/` directory for maintainability and clean execution:

| Module | Purpose |
| :--- | :--- |
| `lib/panel.sh` | Pterodactyl panel installation and management |
| `lib/wings.sh` | Pterodactyl Wings installation |
| `lib/panel_themes.sh` | Blueprint, themes, extensions, and purchased addons |
| `lib/pufferpanel.sh` | PufferPanel installation and management |
| `lib/jtg_panel.sh` | JTG Panel management |
| `lib/vps_bot.sh` | VPS bot setup |
| `lib/docker.sh` | Docker installation |
| `lib/docker_health.sh` | Docker health and diagnostics |
| `lib/cloudflare.sh` | Cloudflare Tunnel configuration |
| `lib/php.sh` | PHP installation |
| `lib/database.sh` | MariaDB and Redis setup |
| `lib/vps.sh` | KVM VPS installation |
| `lib/vps_docker.sh` | Docker VPS installation |
| `lib/hypervisor.sh` | Hypervisor tools (Proxmox VE) |
| `lib/repair.sh` | Service repair utilities |

---

## ⚙️ Service Details

### PufferPanel

The PufferPanel module can:
- Install PufferPanel
- Create administrator users
- Restart the service
- View status and logs
- Update or uninstall PufferPanel
- Diagnose Docker issues
- Configure Docker access
- Manage `systemd` or `PM2` execution

**Default Ports:**
- **Web panel:** `8080`
- **SFTP:** `5657`

### Pterodactyl

The Pterodactyl workflow supports:
- Panel installation
- MariaDB, Redis, PHP, Nginx, Composer, and Docker setup
- Administrator creation
- Wings installation
- Cloudflare Tunnel integration
- Blueprint Framework installation
- Themes and extensions
- Panel repair and management

### Cloudflare Tunnel Configuration

Wings requires a Cloudflare Tunnel connection. Add a public hostname in the Cloudflare dashboard pointing to:

```text
http://localhost:8443
```

PufferPanel can similarly be exposed by pointing a tunnel service to:

```text
http://localhost:8080
```

| Service | Local Tunnel Endpoint |
| :--- | :--- |
| **Pterodactyl Wings** | `http://localhost:8443` |
| **PufferPanel Web UI** | `http://localhost:8080` |

---

## 📄 Logging

Installation and diagnostic logs are generally stored under `/tmp`, including module-specific files such as:

```text
/tmp/frosty_puffer_install.log       # PufferPanel installation logs
/tmp/frosty_blueprint_setup.log      # Blueprint framework setup logs
/tmp/frosty_blueprint_download.log   # Blueprint asset download logs
/tmp/frosty_bp_*.log                 # Extension and addon installation logs
```

---

## 📁 Project Structure

```text
.
├── install.sh              # Main entry point and bootstrapper
└── lib/
    ├── menu.sh             # Interactive terminal menu renderer
    ├── checks.sh           # OS, architecture, and root pre-flight checks
    ├── panel.sh            # Pterodactyl Panel installation and management
    ├── wings.sh            # Pterodactyl Wings installation
    ├── pufferpanel.sh      # PufferPanel installation and management
    ├── panel_themes.sh     # Blueprint, themes, and extensions management
    └── ...                 # Additional infrastructure modules
```

---

## 🔒 Security Notes

- Always review scripts before running them as `root`.
- Create snapshots or backups before system-wide changes.
- Keep firewall rules, SSH access, and administrator credentials protected.
- Restrict direct external access to Pterodactyl and PufferPanel ports (`8080`, `8443`) where appropriate, especially when routing via Cloudflare Tunnels.
- Verify Cloudflare DNS and tunnel configurations.
- Treat `.blueprint` and purchased addon files as private assets.

---

## 📜 License

This project is licensed under the **GNU General Public License v3.0 (GPLv3)** (`Copyright (C) 2026 Ronak Gaming`).

You are free to use, copy, fork, and modify **Frosty.exe**, provided that any distributed copies or modified versions remain open-source under the **GNU GPL v3.0** and preserve copyright and license notices. This software is provided **"AS IS"**, without warranty of any kind.

See the [`LICENSE`](./LICENSE) file for the complete license text.

---

## 👤 Author

Created and maintained by **Ronak Gaming**.