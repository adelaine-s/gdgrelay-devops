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
        TF_IN_AUTOMATION = 'true'
        TF_INPUT         = 'false'
        
        GIT_SHORT_COMMIT = "${env.GIT_COMMIT ? env.GIT_COMMIT.take(8) : 'dev'}"
        IMAGE_TAG = "${env.BUILD_NUMBER}-${GIT_SHORT_COMMIT}"
    
        TF_VAR_image_tag = "${IMAGE_TAG}"
        TF_VAR_jwt_key = credentials('gdgrelay-jwt-key')
        TF_VAR_sql_password = credentials('gdgrelay-sql-password')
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

        stage('Deploy') {
            stages {
                stage('Terraform plan') {
                    steps {
                        script {
                            withAzure {
                                sh '''
                                    terraform -chdir=infra init
                                    terraform -chdir=infra plan -var-file=values.tfvars
                                '''
                            }
                        }
                    }
                }

                stage('Approve') {
                    steps {
                        timeout(time: 10, unit: 'MINUTES') {
                            input message: 'Apply the plan above, then migrate the database and deploy?', ok: 'Deploy'
                        }
                    }
                }

                stage('Create registry and database') {
                    steps {
                        script {
                            withAzure {
                                sh '''
                                    terraform -chdir=infra apply -auto-approve -var-file=values.tfvars \
                                        -target=azurerm_container_registry.acr \
                                        -target=azurerm_mssql_database.db
                                '''
                            }
                        }
                    }
                }

                stage('Push images') {
                    steps {
                        script {
                            withAzure {
                                sh '''
                                    az login --service-principal -u "$ARM_CLIENT_ID" -p "$ARM_CLIENT_SECRET" --tenant "$ARM_TENANT_ID" --output none
                                    az account set --subscription "$ARM_SUBSCRIPTION_ID"

                                    REGISTRY="$(terraform -chdir=infra output -raw acr_login_server)"
                                    az acr login --name "$(terraform -chdir=infra output -raw acr_name)"

                                    for app in api web; do
                                        docker tag "gdgrelay-$app:$IMAGE_TAG" "$REGISTRY/gdgrelay-$app:$IMAGE_TAG"
                                        docker push "$REGISTRY/gdgrelay-$app:$IMAGE_TAG"
                                    done
                                '''
                            }
                        }
                    }
                }

                stage('Migrate database') {
                    steps {
                        sh '''
                            MY_IP="$(curl -4 -fsS ifconfig.me)"

                            az sql server firewall-rule create -g rg-gdgrelay -s sql-gdgrelay -n jenkins-temp \
                                --start-ip-address "$MY_IP" --end-ip-address "$MY_IP"
                            sleep 60   
                            
                            #one for user db, another for app db
                            export ConnectionStrings__DefaultConnection="$(terraform -chdir=infra output -raw connection_string)"
                            export ConnectionStrings__IdentityConnection="$ConnectionStrings__DefaultConnection"
                            
                            dotnet ef database update --project GDGRelay.Api
                            dotnet ef database update --project GDGRelay.Web
                        '''
                    }
                    post {
                        always {
                            //close the firewall even if the migration failed
                            sh 'az sql server firewall-rule delete -g rg-gdgrelay -s sql-gdgrelay -n jenkins-temp'
                        }
                    }
                }

                stage('Terraform apply') {
                    steps {
                        script {
                            withAzure {
                                sh 'terraform -chdir=infra apply -auto-approve -var-file=values.tfvars'
                            }
                        }
                    }
                }
            }
        }
    }

    post {
        always {
            sh '''
               az logout 2>/dev/null || true
               docker rmi gdgrelay-api:${IMAGE_TAG} || true
               docker rmi gdgrelay-web:${IMAGE_TAG} || true
            '''
        }
    }
}
