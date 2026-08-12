```markdown
# ATMS Deployment Pipeline 🚀

This repository contains the automated Jenkins pipeline for deploying TIS services to ATMS sites over our OpenVPN network. 

To improve speed and stability, we have completely removed configuration rendering from this pipeline. This pipeline's sole responsibility is **image delivery and stack redeployment**.

## 📖 How It Works

The pipeline supports two distinct deployment methods, selectable via the Jenkins UI:

### 1. `FULL_TARBALL` (The Offline/Bundle Method)
Best for all services, multi-service releases, or initial site setups.
*   Takes an absolute path to a Docker `.tar.gz` file located on the Release Machine.
*   Uses `scp` to transfer the tarball directly to the site over the OpenVPN tunnel.
*   Dynamically reads the contents of the tarball (whether it has 1 image or 10), loads them, tags them, and pushes them to the site's local Docker registry.
*   Restarts the Docker stack.

### 2. `PULL_SPECIFIC_IMAGES` (The Fast/Patch Method)
Best for pushing updates to 1 or 2 specific services (e.g., just updating the API).
*   Takes a space-separated list of image tags (e.g., `tis-api:v4.2.11 tis-hhvm:v4.2.12`).
*   The remote server directly pulls these specific images from our Central Registry (`10.8.0.158:5000`).
*   Tags and pushes them to the site's local registry.
*   Restarts the Docker stack.
*   **Advantage:** Massively faster on slow site networks because Docker natively caches OS layers and only downloads the new code.

---

## 📁 Repository Structure

*   `Jenkinsfile`: The main Jenkins pipeline definition.
*   `scripts/deploy_remote.sh`: The bash script that executes *on the remote server* to handle Docker logic and trigger the Python deploy script.
*   `env/`: Contains site-specific configuration folders (e.g., `env/dmshpl/base.env`) and the configuration template.

---

## ➕ How to Add a New Site

To onboard a new project site into this pipeline, follow these 4 simple steps:

### Step 1: Create the Site Configuration
Create a new folder in the `env/` directory named after your site. Copy the template from `env/template/base.env` into your new folder and fill in the missing values.

*Example: `cp env/template/base.env env/new-site/base.env`*

**Template Structure:**
```bash
# ========= PROJECT =========
# SITE_NAME is used for folder logic
SITE_NAME=
PROJECT_USER=
PROJECT_HOST=   # OpenVPN IP for this site

# ========= PATHS =========
TIS_ROOT=/home/

# This ensures docker load finds the file in the home dir
RELEASE_TAR_PATH=${TIS_ROOT}

# ========= REGISTRY =========
# Site-specific registry (e.g., a local server at the site)
REGISTRY=:5000

```

### Step 2: Update the Jenkinsfile

Open the `Jenkinsfile` and add your new site to the `Site` parameter dropdown choices:

```groovy
choice(name: 'Site',
       choices: ['--- SELECT SITE ---', 'dmshpl', 'tis-office', 'bfhl', 'new-site'],
       description: 'Select the Target Site')

```

### Step 3: Add Jenkins Credentials

Log into Jenkins and go to **Manage Jenkins -> Credentials**.
Add a new "Username with password" credential for the target server.

* **ID:** Must be exactly `ssh-<site-name>` (e.g., `ssh-new-site`)
* **Username:** The server SSH username (e.g., `new-site-user`)
* **Password:** The server SSH password

### Step 4: Configure the Target Node (One-Time Setup)

SSH into the new node and run the following commands to ensure deployments do not fail due to permissions or missing registry trust:

**1. Fix Log Permissions:**
The deployment python script writes to `/var/log/tis/deploy.log`. The project user must own this folder.

```bash
sudo chown -R <PROJECT_USER>:<PROJECT_USER> /var/log/tis

```

**2. Configure Docker Daemon:**
Edit `/etc/docker/daemon.json` to trust our registries.

```json
{
  "insecure-registries": ["10.8.0.158:5000", "<LOCAL_SITE_REGISTRY_IP>:5000"]
}

```

Restart Docker to apply the changes:

```bash
sudo systemctl restart docker

```

---

**Done!** Your new site is now fully integrated into the CI/CD pipeline. 🎉

```

```
