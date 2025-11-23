# TIS Server Deployment Script

This script, **`deploy.sh`**, is a unified Bash script designed to perform a complete, end-to-end setup of a TIS application server. It includes prerequisite installation, Docker setup, source code fetching, database configuration, and final Docker Swarm stack deployment.

---

## Usage

The script supports running all phases or resuming/running a specific phase.

| Command | Description |
| :--- | :--- |
| `./deploy.sh` | **Run the full setup (Phase 1, 2, and 3).** |
| `./deploy.sh 1` | Run Phase 1 only (Install Docker, Registry, Swarm). |
| `./deploy.sh 2` | Run Phase 2 only (Clone Git, Copy setup files, Load Docker Image). |
| `./deploy.sh 3` | Run Phase 3 only (MySQL Setup, SQL Imports, Deploy Docker Stack). |

All output is logged to: `/var/log/server_setup.log`

---

## ⚠️ Configuration Checklist (Required Before First Run)

**You MUST check and update the following variables within the `deploy.sh` file** to match your server environment before execution.

### Server & Network Configuration

| Variable | Description | Example |
| :--- | :--- | :--- |
| **`LOCAL_SETUP_PARENT`** | Base path on the target server. | `/home/itspe` |
| **`REMOTE_IP`** | IP of the **source server** to copy remote files/image from. | `103.110.127.42` |
| **`REMOTE_USER`** | SSH user for the source server. | `root` |
| **`NEW_IP`** | The **target server's** new IP (for Docker registry and YAML files). | `192.168.3.218` |
| **`OLD_IP`** | The IP to be replaced inside application YAML files. | `10.10.60.2` |
| **`REPO_URL`** | URL of the private TIS Git repository. | `https://github.com/ITSPE-India/tis-v3.git` |

### Database Configuration

| Variable | Description |
| :--- | :--- |
| **`MYSQL_PASS`** | The password for the MySQL `root` user. |
| **`MODULE_NAME`** | The TIS module name to be set in the `htms.tis_config` table. |

---

**Remember to:** Copy this file to the server, run `chmod +x deploy.sh`, and then execute `./deploy.sh`.

EOF
