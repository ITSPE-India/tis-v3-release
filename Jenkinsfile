// 1. properties block must be OUTSIDE the pipeline block
properties([
    parameters([
        choice(name: 'Site',
               choices: ['--- SELECT SITE ---', 'bfhl', 'dbwhpl', 'dhme', 'dmshpl', 'frhl', 'gaepl', 'jltl', 'jvtl', 'ketl', 'khepl', 'kmtl', 'ktipl', 'lrtl', 'mhpl', 'mktl', 'nktl', 'sipl', 'smtl', 'tis-office', 'wuptl'],
               description: 'Select the Target Site'),

        choice(name: 'DEPLOY_METHOD',
               choices: ['--- SELECT METHOD ---','PULL_SPECIFIC_IMAGES', 'FULL_TARBALL'],
               description: 'Select the release strategy'),

        // The Active Choices Dynamic Box
        [$class: 'DynamicReferenceParameter', 
         choiceType: 'ET_FORMATTED_HTML', 
         description: 'Dynamic Input based on Deployment Method', 
         name: 'DYNAMIC_INPUT', 
         omitValueField: true, 
         referencedParameters: 'DEPLOY_METHOD', 
         script: [
             $class: 'GroovyScript', 
             fallbackScript: [classpath: [], sandbox: true, script: 'return "Error loading UI"'], 
             script: [classpath: [], sandbox: true, script: '''
                 if (DEPLOY_METHOD == 'FULL_TARBALL') {
                     return """
                     <b>Enter Tarball Path:</b><br>
                     <input type="text" name="value" value="/home/ubuntu/tis/releases/v3/v3.91.0.0/tis-v3.91.0.0.tar.gz" style="width:500px;">
                     """
                 } else if (DEPLOY_METHOD == 'PULL_SPECIFIC_IMAGES') {
                     return """
                     <b>Enter Image Tags (Space Separated):</b><br>
                     <i>Example: tis-api:v4.2.10 tis-hhvm:v4.2.14</i><br>
                     <input type="text" name="value" value="" style="width:500px;">
                     """
                 } else {
                     return "<i>Please select a Deployment Method above to continue.</i>"
                 }
             ''']
         ]
        ],
        
        booleanParam(name: 'RUN_DEPLOYMENT', defaultValue: true, description: 'Run Deployment on Site')
    ])
]) 

pipeline {
    agent any
    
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

                    // Safely grab the value from the dynamic text box
                    def dynamicValue = params.getOrDefault('DYNAMIC_INPUT', '')?.trim()

                    if (params.DEPLOY_METHOD == 'FULL_TARBALL') {
                        if (!dynamicValue) {
                            error("❌ STOP: Tar File Path is required for FULL_TARBALL!")
                        }
                        // Assign the dynamic value to the tar path variable
                        env.CLEAN_TAR_PATH = dynamicValue
                    }

                    if (params.DEPLOY_METHOD == 'PULL_SPECIFIC_IMAGES') {
                        if (!dynamicValue) {
                            error("❌ STOP: At least one service tag must be specified!")
                        }
                        // Assign the space-separated string directly
                        env.IMAGE_TAGS = dynamicValue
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
                        // CLEAN_TAR_PATH is already set in the Initialize stage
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
                    }
                }
            }
        }
    }
}