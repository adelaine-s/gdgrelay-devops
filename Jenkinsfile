def withAzure(Closure body) {
    withCredentials([
        azureServicePrincipal(
            credentialsId: 'azure-sp',
            subscriptionIdVariable: 'ARM_SUBSCRIPTION_ID',
            clientIdVariable: 'ARM_CLIENT_ID',
            clientSecretVariable: 'ARM_CLIENT_SECRET',
            tenantIdVariable: 'ARM_TENANT_ID'
        ),
        usernamePassword(
            credentialsId: 'gdgrelay-seed-admin',
            usernameVariable: 'TF_VAR_seed_admin_email',
            passwordVariable: 'TF_VAR_seed_admin_password'
        )
    ]) {
        body()
    }
}

pipeline {
    agent { 
        label 'docker-agent' 
    }
    
    options {
        timestamps()
        timeout(time: 30, unit: 'MINUTES')
        buildDiscarder(logRotator(numToKeepStr: '20', artifactNumToKeepStr: '5'))
        disableConcurrentBuilds()
    }

    environment {
        GIT_SHORT_COMMIT = "${env.GIT_COMMIT ? env.GIT_COMMIT.take(8) : 'dev'}"
        IMAGE_TAG = "${env.BUILD_NUMBER}-${GIT_SHORT_COMMIT}"
    }

    stages {
        stage('Lint and scan') {
            parallel {
                stage('Lint Dockerfile') {
                    steps {
                        sh 'docker run --rm -i hadolint/hadolint hadolint --failure-threshold error --ignore DL3003 - < GDGRelay.Web/Dockerfile'
                        sh 'docker run --rm -i hadolint/hadolint hadolint --failure-threshold error --ignore DL3003 - < GDGRelay.Api/Dockerfile'
                    }
                }
                stage('Secret scanning') {
                    steps {
                        sh 'docker run --rm -u "$(id -u):$(id -g)" --volumes-from "$(hostname)" ghcr.io/gitleaks/gitleaks:latest git "$PWD" --redact --verbose'
                    }
                }
                stage('Terraform') {
                    steps {
                        dir("infra") {
                            sh '''
                                terraform fmt -check -recursive
                                terraform init -backend=false
                                terraform validate
                            '''
                        }
                    }
                }
            }
        }
        
        stage('Quality Checks') {
            stages {
                stage('Install dependencies') {
                    steps {
                        sh 'dotnet restore GDGRelay.sln'
                    }
                }
                stage('Build') {
                    steps {
                        sh 'dotnet build GDGRelay.sln --no-restore -warnaserror'
                    }
                }
                stage('Unit tests') {
                    steps {
                        sh 'dotnet test GDGRelay.sln --no-build'
                    }
                }
            }
        }

        stage('Build images') {
            steps {
                //azure container apps only runs amd64 images (mac builds arm64 by default)
                sh '''
                    docker build --platform linux/amd64 -f GDGRelay.Api/Dockerfile -t "gdgrelay-api:$IMAGE_TAG" .
                    docker build --platform linux/amd64 -f GDGRelay.Web/Dockerfile -t "gdgrelay-web:$IMAGE_TAG" .
                '''
            }
        }

        stage('Scan images') {
            steps {
                sh '''
                    for app in api web; do
                        docker run --rm \
                            -v /var/run/docker.sock:/var/run/docker.sock \
                            -v trivy-cache:/root/.cache/ \
                            aquasec/trivy image \
                                --scanners vuln \
                                --severity CRITICAL \
                                --ignore-unfixed \
                                --exit-code 1 \
                                "gdgrelay-$app:$IMAGE_TAG"
                    done
                '''
            }
        }
    }
        
    post {
        always {
            sh '''
               docker rmi gdgrelay-api:${IMAGE_TAG} || true
               docker rmi gdgrelay-web:${IMAGE_TAG} || true
            '''
        }
    }
}
