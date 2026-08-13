pipeline {
    agent any

    parameters {
        choice(name: 'Site',
               choices: ['--- SELECT SITE ---', 'bfhl', 'dbwhpl', 'dhme', 'dmshpl', 'frhl', 'gaepl', 'jltl', 'jvtl', 'ketl', 'khepl', 'kmtl', 'ktipl', 'lrtl', 'mhpl', 'mktl', 'nktl', 'sipl', 'smtl', 'tis-office', 'wuptl'],
               description: 'Select the Target Site')

        choice(name: 'DEPLOY_METHOD',
               choices: ['--- SELECT METHOD ---','PULL_SPECIFIC_IMAGES', 'FULL_TARBALL'],
               description: 'Select the release strategy')

        string(name: 'TAG_tis_api', defaultValue: '', description: 'tis-api tag (e.g., v4.2.10) — Leave blank to skip')
        string(name: 'TAG_tis_hhvm', defaultValue: '', description: 'tis-hhvm tag (e.g., v4.2.14) — Leave blank to skip')
        string(name: 'TAG_services_api', defaultValue: '', description: 'services-api tag — Leave blank to skip')
        string(name: 'TAG_tis_apache', defaultValue: '', description: 'tis-apache tag — Leave blank to skip')
        string(name: 'TAG_platform_algo_container', defaultValue: '', description: 'platform-algo-container tag — Leave blank to skip')
        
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

                    if (params.DEPLOY_METHOD == 'PULL_SPECIFIC_IMAGES') {
                        def selectedImages = []
                        
                        // FIX: Added getOrDefault to prevent NullPointerExceptions on first run
                        if (params.getOrDefault('TAG_tis_api', '')?.trim())                  selectedImages.add("tis-api:${params.TAG_tis_api.trim()}")
                        if (params.getOrDefault('TAG_tis_hhvm', '')?.trim())                 selectedImages.add("tis-hhvm:${params.TAG_tis_hhvm.trim()}")
                        if (params.getOrDefault('TAG_services_api', '')?.trim())             selectedImages.add("services-api:${params.TAG_services_api.trim()}")
                        if (params.getOrDefault('TAG_tis_apache', '')?.trim())               selectedImages.add("tis-apache:${params.TAG_tis_apache.trim()}")
                        if (params.getOrDefault('TAG_platform_algo_container', '')?.trim())  selectedImages.add("platform-algo-container:${params.TAG_platform_algo_container.trim()}")

                        env.IMAGE_TAGS = selectedImages.join(' ')

                        if (env.IMAGE_TAGS == "") {
                            error("❌ STOP: At least one service tag must be specified!")
                        }
                    }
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
                             export IMAGE_TAGS='${env.IMAGE_TAGS}'; \\
                             export CENTRAL_REGISTRY='${CENTRAL_REGISTRY}'; \\
                             export REGISTRY='${reg}'; \\
                             export TIS_ROOT='${TIS_ROOT}'; \\
                             export SITE_NAME='${params.Site}'; \\
                             bash -s" < ./scripts/deploy_remote.sh | tee deploy.log
                        """
                        // FIX: Changed export IMAGE_TAGS to use ${env.IMAGE_TAGS} without trim() 
                    }
                }
            }
        }
    }
}
