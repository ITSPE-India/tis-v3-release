pipeline {
    agent any

    parameters {
        choice(name: 'Site',
               choices: ['--- SELECT SITE ---', 'dmshpl', 'tis-office', 'bfhl'],
               description: 'Select the Target Site')

        choice(name: 'RELEASE_VERSION',
               choices: ['--- SELECT VERSION ---', 'v3.83.0.0', 'v3.84.0.0', 'v3.85.0.0', 'v3.86.0.0', 'v3.87.0.0', 'v3.88.0.0', 'v3.89.0.0'],
               description: 'Select Version')

        booleanParam(name: 'RUN_DEPLOYMENT', defaultValue: true, description: 'Run Deployment on Site')
    }

    environment {
        RELEASE_SERVER = "103.110.127.42"
        RELEASE_PATH = "/home/ubuntu/tis/releases/v3"
    }

    stages {
        stage('Initialize') {
            steps {
                script {
                    if (params.Site.contains("SELECT") || params.RELEASE_VERSION.contains("SELECT")) {
                        error("❌ STOP: Selection Required!")
                    }

                    env.CLEAN_VERSION = params.RELEASE_VERSION.trim()
                    def baseEnv = "env/${params.Site}/base.env"

                    // Fixed: Added '#' filtering to match your file structure
                    env.P_HOST = sh(script: "grep -w '^PROJECT_HOST' ${baseEnv} | cut -d'=' -f2 | cut -d'#' -f1 | tr -d ' '", returnStdout: true).trim()
                    env.PROJECT_USER = sh(script: "grep -w '^PROJECT_USER' ${baseEnv} | cut -d'=' -f2 | cut -d'#' -f1 | tr -d ' '", returnStdout: true).trim()
                    env.TIS_ROOT = sh(script: "grep -w '^TIS_ROOT' ${baseEnv} | cut -d'=' -f2 | cut -d'#' -f1 | tr -d ' '", returnStdout: true).trim()

                    env.SITE_CRED_ID = "ssh-${params.Site}"
                }
            }
        }

        stage('Check & Transfer') {
            steps {
                withCredentials([
                    usernamePassword(credentialsId: "${env.SITE_CRED_ID}",
                                     passwordVariable: 'SSH_PASS',
                                     usernameVariable: 'SSH_USER'),
                    usernamePassword(credentialsId: "release-machine",
                                     passwordVariable: 'REL_PASS',
                                     usernameVariable: 'REL_USER')
                ]) {
                    script {
                        sh '''
                            sshpass -p "$SSH_PASS" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${P_HOST} "
                                # We use full variable names passed from Jenkins here
                                FILE=${TIS_ROOT}/tis-atcs-${CLEAN_VERSION}.tar.gz
                                
                                # Fix: Ensure the variable is not empty in the IF check
                                if [ -f \\"\$FILE\\" ]; then
                                    echo '✅ File already exists on site server'
                                else
                                    echo '⬇️ Downloading release from release machine'
                                    
                                    # Added -o StrictHostKeyChecking=no to the SCP command to fix Exit Code 6
                                    sshpass -p '$REL_PASS' scp -v -o StrictHostKeyChecking=no \
                                    ${REL_USER}@${RELEASE_SERVER}:${RELEASE_PATH}/${CLEAN_VERSION}/tis-atcs-${CLEAN_VERSION}.tar.gz \
                                    ${TIS_ROOT}/
                                fi
                            "
                        '''
                    }
                }
            }
        }

        stage('Remote Deploy') {
            when { expression { params.RUN_DEPLOYMENT } }
            steps {
                withCredentials([
                    usernamePassword(credentialsId: "${env.SITE_CRED_ID}",
                                     passwordVariable: 'SSH_PASS',
                                     usernameVariable: 'SSH_USER')
                ]) {
                    script {
                        def baseEnv = "env/${params.Site}/base.env"
                        def reg = sh(script: "grep -w '^REGISTRY' ${baseEnv} | cut -d'=' -f2 | cut -d'#' -f1 | tr -d ' '", returnStdout: true).trim()

                        echo "🚀 LCA Deployment: Injecting variables to ${params.Site}..."

                        sh '''#!/bin/bash
                            set -e
                            sshpass -p "$SSH_PASS" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${P_HOST} \
                            "export RELEASE_VERSION='${CLEAN_VERSION}'; \
                             export REGISTRY=''' + reg + '''; \
                             export TIS_ROOT='${TIS_ROOT}'; \
                             export SITE_NAME=''' + params.Site + '''; \
                             bash -s" < ./scripts/deploy_remote.sh | tee deploy.log
                        '''
                    }
                }
            }
        }
    }
}