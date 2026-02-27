pipeline {
    agent any

    parameters {
        choice(name: 'Site',
               choices: ['--- SELECT SITE ---', 'dmshpl', 'tis-office', 'bfhl'],
               description: 'Select the Target Site')

        choice(name: 'RELEASE_VERSION',
               choices: ['--- SELECT VERSION ---','v3.83.0.0', 'v3.84.0.0', 'v3.85.0.0', 'v3.86.0.0', 'v3.87.0.0', 'v3.88.0.0', 'v3.89.0.0'],
               description: 'Select Version')

        booleanParam(name: 'RUN_DEPLOYMENT', defaultValue: false, description: 'Run Deployment on Site')
    }

    environment {
        STORAGE_PATH = "/home/ubuntu/tis/releases/v3"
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

                    def rawHost = sh(script: "grep -w '^PROJECT_HOST' ${baseEnv} | cut -d'=' -f2 | cut -d'#' -f1 | tr -d ' '", returnStdout: true).trim()
                    env.P_HOST = rawHost.replace("http://", "").replace("https://", "").trim()

                    def rawTisRoot = sh(script: "grep -w '^TIS_ROOT' ${baseEnv} | cut -d'=' -f2 | tr -d ' '", returnStdout: true).trim()
                    env.TIS_ROOT_CLEAN = rawTisRoot

                    env.SITE_CRED_ID = "ssh-${params.Site}"
                }
            }
        }

        stage('Check & Transfer') {
            steps {
                withCredentials([usernamePassword(credentialsId: "${env.SITE_CRED_ID}", passwordVariable: 'SSH_PASS', usernameVariable: 'SSH_USER')]) {
                    script {
                        def checkCmd = "sshpass -p \"${SSH_PASS}\" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${env.P_HOST} \"[ -f ${env.TIS_ROOT_CLEAN}/tis-atcs-${env.CLEAN_VERSION}.tar.gz ] && echo 'exists' || echo 'missing'\""
                        if (sh(script: checkCmd, returnStdout: true).trim() == "missing") {
                            sh "sshpass -p \"${SSH_PASS}\" rsync -avz --progress -e \"ssh -o StrictHostKeyChecking=no\" ${env.STORAGE_PATH}/${env.CLEAN_VERSION}/tis-atcs-${env.CLEAN_VERSION}.tar.gz ${SSH_USER}@${env.P_HOST}:${env.TIS_ROOT_CLEAN}/"
                        } else {
                            echo "✅ File present. Skipping transfer."
                        }
                    }
                }
            }
        }

        stage('Remote Deploy') {
            when { expression { params.RUN_DEPLOYMENT } }
            steps {
                withCredentials([usernamePassword(credentialsId: "${env.SITE_CRED_ID}",
                                                 passwordVariable: 'SSH_PASS',
                                                 usernameVariable: 'SSH_USER')]) {
                    script {
                        def baseEnv = "env/${params.Site}/base.env"
                        def reg = sh(script: "grep -w '^REGISTRY' ${baseEnv} | cut -d'=' -f2 | tr -d ' '", returnStdout: true).trim()

                        echo "🚀 LCA Deployment: Injecting variables to ${params.Site}..."

                        sh """#!/bin/bash
                            set -e
                            set -o pipefail
                            sshpass -p '${SSH_PASS}' ssh -o StrictHostKeyChecking=no ${SSH_USER}@${env.P_HOST} \
                            "export RELEASE_VERSION='${env.CLEAN_VERSION}'; \
                             export REGISTRY='${reg}'; \
                             export TIS_ROOT='${env.TIS_ROOT_CLEAN}'; \
                             export SITE_NAME='${params.Site}'; \
                             bash -s" < ./scripts/deploy_remote.sh | tee deploy.log
                        """
                    }
                }
            }
        }
    }
}
