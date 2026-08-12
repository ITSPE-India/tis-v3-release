pipeline {
    agent any

    parameters {
        choice(name: 'Site',
               choices: ['--- SELECT SITE ---', 'dmshpl', 'tis-office', 'bfhl'],
               description: 'Select the Target Site')

        choice(name: 'DEPLOY_METHOD',
               choices: ['--- SELECT METHOD ---','PULL_SPECIFIC_IMAGES', 'FULL_TARBALL'],
               description: 'Select the release strategy')

        string(name: 'IMAGE_TAGS', 
               defaultValue: '', 
               description: '(For PULL_SPECIFIC_IMAGES) Space-separated images with tags (e.g., tis-api:v4.2.10 tis-hhvm:v4.2.12)')

        string(name: 'TAR_FILE_PATH', 
               defaultValue: '/home/ubuntu/tis/releases/v3/v3.91.0.0/tis-v3.91.0.0.tar.gz', 
               description: '(For FULL_TARBALL) Absolute path to the Docker tarball on the Release Machine')

        booleanParam(name: 'RUN_DEPLOYMENT', defaultValue: true, description: 'Run Deployment on Site')
    }

    environment {
        // Central Registry IP (OpenVPN)
        CENTRAL_REGISTRY = "10.8.0.158:5000"
        RELEASE_SERVER = "10.8.0.158" 
    }

    stages {
        stage('Initialize') {
            steps {
                script {
                    if (params.Site.contains("SELECT")) {
                        error("❌ STOP: Site Selection Required!")
                    }

                    if (params.DEPLOY_METHOD == 'FULL_TARBALL' && params.TAR_FILE_PATH.trim() == "") {
                        error("❌ STOP: Tar File Path is required for FULL_TARBALL!")
                    }

                    if (params.DEPLOY_METHOD == 'PULL_SPECIFIC_IMAGES' && params.IMAGE_TAGS.trim() == "") {
                        error("❌ STOP: Image tags are required for PULL_SPECIFIC_IMAGES!")
                    }

                    def baseEnv = "env/${params.Site}/base.env"
                    env.P_HOST = sh(script: "grep -w '^PROJECT_HOST' ${baseEnv} | cut -d'=' -f2 | cut -d'#' -f1 | tr -d ' '", returnStdout: true).trim()
                    env.PROJECT_USER = sh(script: "grep -w '^PROJECT_USER' ${baseEnv} | cut -d'=' -f2 | cut -d'#' -f1 | tr -d ' '", returnStdout: true).trim()
                    env.TIS_ROOT = sh(script: "grep -w '^TIS_ROOT' ${baseEnv} | cut -d'=' -f2 | cut -d'#' -f1 | tr -d ' '", returnStdout: true).trim()
                    env.SITE_CRED_ID = "ssh-${params.Site}"
                }
            }
        }

        stage('Transfer Tarball') {
            when { expression { params.DEPLOY_METHOD == 'FULL_TARBALL' } }
            steps {
                withCredentials([
                    usernamePassword(credentialsId: "${env.SITE_CRED_ID}", passwordVariable: 'SSH_PASS', usernameVariable: 'SSH_USER'),
                    usernamePassword(credentialsId: "release-machine", passwordVariable: 'REL_PASS', usernameVariable: 'REL_USER')
                ]) {
                    script {
                        env.CLEAN_TAR_PATH = params.TAR_FILE_PATH.trim()
                        env.TAR_FILENAME = sh(script: "basename '${env.CLEAN_TAR_PATH}'", returnStdout: true).trim()

                        sh """
                            sshpass -p "\$SSH_PASS" ssh -t -o StrictHostKeyChecking=no ${SSH_USER}@${P_HOST} '
                                FILE="${TIS_ROOT}/${TAR_FILENAME}"
                                
                                if [ -f "\$FILE" ]; then
                                    echo "✅ File already exists on site server: \$FILE"
                                else
                                    echo "⬇️ Downloading release over VPN..."
                                    
                                    # FIX: Removed the \\\" around the CLEAN_TAR_PATH variable
                                    sshpass -p "${REL_PASS}" scp -o StrictHostKeyChecking=no \\
                                    "${REL_USER}@${RELEASE_SERVER}:${CLEAN_TAR_PATH}" "${TIS_ROOT}/"
                                fi
                            '
                        """
                    }
                }
            }
        } 

        stage('Remote Deploy') {
            when { expression { params.RUN_DEPLOYMENT } }
            steps {
                withCredentials([
                    usernamePassword(credentialsId: "${env.SITE_CRED_ID}", passwordVariable: 'SSH_PASS', usernameVariable: 'SSH_USER')
                ]) {
                    script {
                        def baseEnv = "env/${params.Site}/base.env"
                        def reg = sh(script: "grep -w '^REGISTRY' ${baseEnv} | cut -d'=' -f2 | cut -d'#' -f1 | tr -d ' '", returnStdout: true).trim()

                        echo "🚀 Triggering Remote Deployment script..."

                        sh """#!/bin/bash
                            set -e
                            sshpass -p "\$SSH_PASS" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${P_HOST} \\
                            "export DEPLOY_METHOD='${params.DEPLOY_METHOD}'; \\
                             export TAR_FILENAME='${env.TAR_FILENAME}'; \\
                             export IMAGE_TAGS='${params.IMAGE_TAGS.trim()}'; \\
                             export CENTRAL_REGISTRY='${CENTRAL_REGISTRY}'; \\
                             export REGISTRY='${reg}'; \\
                             export TIS_ROOT='${TIS_ROOT}'; \\
                             export SITE_NAME='${params.Site}'; \\
                             bash -s" < ./scripts/deploy_remote.sh | tee deploy.log
                        """
                    }
                }
            }
        }
    }
}