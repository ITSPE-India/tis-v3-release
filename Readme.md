# TIS v3 Release - Deployment Guide

This document provides a comprehensive guide for deploying the TIS v3 application stack. It covers infrastructure provisioning, cluster configuration, and application deployment.

## 1. Architecture Overview

The deployment architecture consists of a MicroK8s Kubernetes cluster running on Ubuntu VMs provisioned on Proxmox VE.

### Infrastructure Diagram
```mermaid
graph TB
    subgraph Proxmox_VE [Proxmox Virtual Environment]
        direction TB
        subgraph Masters [Master Nodes]
            M1[Master 1]
            M2[Master 2]
        end
        subgraph Workers [Worker Nodes]
            W1[Worker 1]
            W2[Worker 2]
            W3[Worker 3]
            W4[Worker 4]
        end
    end

    Terraform -->|Provisions| Masters
    Terraform -->|Provisions| Workers
    Ansible -->|Configures| Masters
    Ansible -->|Configures| Workers
```

### Application Components
```mermaid
graph TB
    subgraph K8s_Cluster [MicroK8s Cluster]
        subgraph TIS_Namespace [TIS Namespace]
            API[TIS API]
            Web[TIS Web]
            Services[Services API]
            Platform[TIS Platform]
            Rule[Rule Engine]
            
            subgraph Receivers
                ATCC[ATCC Receiver]
                VASD[VASD Receiver]
                VIDS[VIDS Receiver]
            end
        end
        
        subgraph Dependencies
            Redis
            MySQL
            EMQX[MQTT Broker]
            RQLite
        end
    end

    Internet -->|HTTP/HTTPS| Web
    Devices -->|MQTT| EMQX
    Devices -->|TCP/UDP| Receivers
    
    API --> MySQL
    API --> Redis
    Services --> RQLite
```

## 2. Prerequisites

*   **Proxmox VE**: Access to a Proxmox cluster with sufficient resources.
*   **Terraform**: v1.0+ installed locally.
*   **Ansible**: v2.9+ installed locally.
*   **Kubectl**: Installed and configured.
*   **Helm**: v3+ installed.
*   **Access**: SSH keys configured for Proxmox and VM access.

## 3. Deployment Steps

### Step 1: Infrastructure Provisioning (Terraform)

1.  Navigate to the Terraform directory:
    ```bash
    cd terraform/server-setup
    ```
2.  Create a `terraform.tfvars` file based on `terraform.tfvars.example`:
    ```bash
    cp terraform.tfvars.example terraform.tfvars
    ```
3.  Edit `terraform.tfvars` with your Proxmox credentials and desired VM configurations (CPU, RAM, Storage).
4.  Initialise and apply Terraform:
    ```bash
    terraform init
    terraform plan
    terraform apply
    ```
    *Note the IP addresses of the created VMs from the output.*

### Step 2: Cluster Configuration (Ansible)

1.  Navigate to the Ansible directory:
    ```bash
    cd ansible-playbook
    ```
2.  Update `inventory.yml` with the IP addresses obtained from Terraform.
3.  Run the playbooks to set up MicroK8s and dependencies:
    ```bash
    ansible-playbook playbooks/install_microk8s.yml
    ansible-playbook playbooks/private-registry-setup.yml
    kubectl get nodes 
    # once all nodes are ready

    ansible-playbook playbooks/nfs.yml
    ansible-playbook playbooks/mk8s-addons.yml
    ansible-playbook playbooks/tis_services/emqx.yml
    ansible-playbook playbooks/tis_services/nginx.yml
    ansible-playbook playbooks/tis_services/redis.yml
    ansible-playbook playbooks/tis_services/rqlite.yml
    ```

### Step 3: Application Deployment (Helm)

1.  Navigate to the root directory.
2.  Edit `tis/values.yaml` to configure the application:
    *   **Database Connections**: Update MySQL and Redis credentials.
    *   **Service Endpoints**: Configure IPs/Domains for APIs and Receivers.
    *   **Resources**: Adjust CPU/Memory limits based on available resources.
3.  Install the Helm chart:
    ```bash
    helm install tis tis -n default
    ```
4.  Verify the deployment:
    ```bash
    kubectl get pods
    ```

### Files and Usages

* **values.yaml** => Contains customizable configuration values used across all Kubernetes manifests.
* **deployments.yaml** => Defines the application deployment, including pod specifications and update strategy.
* **hpa.yaml** => Configures horizontal pod autoscaling based on resource usage.
* **ing.yaml** => Defines ingress rules for external access to the application.
* **pdb.yaml** => Specifies a pod disruption budget to ensure minimum availability during disruptions.
* **pvc.yaml** => Requests persistent storage for the application using a persistent volume claim.
* **services.yaml** => Exposes the application internally or externally through a Kubernetes service.



## 4. Troubleshooting

*   **Terraform Errors**: Check Proxmox API connectivity and user permissions.
*   **Ansible Connection Issues**: Ensure SSH keys are added to the VMs (Terraform cloud-init handles this, but verify).
*   **Pod CrashLoopBackOff**: Check logs (`kubectl logs <pod> -n tis`) and verify database/redis connectivity.

---


### To Do 

1.  **Dynamic Inventory**:
    *   *Issue*: Manually copying IPs from Terraform to Ansible is error-prone.
    *   *Consider*: Use `terraform-inventory` or a script to generate the Ansible inventory dynamically from Terraform state.

2.  **Secrets Management**:
    *   *Issue*: Credentials (passwords, API keys) are visible in `values.yaml` and `terraform.tfvars`.
    *   *Recommendation*: Use **HashiCorp Vault**, **AWS Secrets Manager**, or **Sealed Secrets** in Kubernetes. Do not commit secrets to Git.

3.  **CI/CD Pipeline**:
    *   *Issue*: Deployment seems manual.
    *   *Recommendation*: Implement a CI/CD pipeline (GitHub Actions, GitLab CI) to automate:
        *   Linting (Terraform/Ansible/Helm).
        *   Building and pushing Docker images.
        *   Deploying to the cluster on merge.

4.  **Monitoring & Logging**:
    *   *Issue*: Basic monitoring (Prometheus) is present, but a centralised logging stack (ELK/Loki) and comprehensive dashboarding (Grafana) would improve observability.
    *   *Recommendation*: Ensure Prometheus/Grafana are fully configured with alerts. Add Loki/Promtail for log aggregation.

5.  **High Availability (HA)**:
    *   *Issue*: MicroK8s is great, but ensure the HA control plane is properly configured with at least 3 master nodes for production resilience.
    *   *Recommendation*: Scale up to 3 masters if not already configured.

6.  **Network Security**:
    *   *Issue*: Flat network structure implied.
    *   *Recommendation*: Implement NetworkPolicies in Kubernetes to restrict traffic between namespaces and services. Use an Ingress Controller with TLS (Cert-Manager) for external access.
