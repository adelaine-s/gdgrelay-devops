## GDG Relay

![app](docs/deployed_app.png)

A platform for running a student club: events, meetings, tasks and members in one place, for execs, team leads and members.

- **Live site**: https://relay-g5-web.azurewebsites.net (initial loading may take a little longer due to server cold starts)
- **Repository w/ devops**: https://github.com/adelaine-s/GDGRelay

For an overview of the project documentation, please refer to:

- `docs/GDGRelay_report` - Detailed project features and functionality.
- `docs/contributions` - Commit history and individual contributions.

The source code repository is kept private because the application was developed for our campus's Google Developer Groups (GDG) club and includes internal club-related information and functionality. If you are interested in learning more about the project, please feel free to contact me!

### Overview

- **GDGRelay.Api**: ASP.NET Core Web API with EF Core and SQL Server. Owns the club database GDGRelayData.
- **GDGRelay.Web**: ASP.NET Core MVC client. Calls the API with HttpClient. Has GDGRelayIdentity database which holds user accounts and roles (ASP.NET Core Identity).

Request flow: MVC controller -> HttpClient -> API controller -> service -> AppDbContext -> SQL Server

### CI/CD Pipeline

![jenkins_pipeline](docs/jenkins_pipeline.png)

Jenkins builds, tests and scans the code, then deploys both apps as containers to Azure Container Apps with Terraform.

1. **Lint and scan** (in parallel): Hadolint on the Dockerfiles, Gitleaks for secrets in the Git history, and `terraform fmt` and `validate`.
2. **Quality checks**: restore, build with warnings as errors, and run the unit tests.
3. **Build images**: one per app, tagged `<build number>-<commit>`.
4. **Scan images**: Trivy stops the build on critical vulnerabilities that have a fix.
5. **Terraform plan**, then someone approves it in Jenkins within 10 minutes.
6. **Create registry and database** first, because the images need somewhere to go before the apps can start.
7. **Push images** to Azure Container Registry.
8. **Migrate database**: opens the SQL firewall for the agent's address, runs `dotnet ef database update` for both projects, then closes it again even if the migration fails.
9. **Terraform apply**: creates or updates the apps with the new images.

### Azure Deployment

![deployment1](docs/azure1.png)
![deployment2](docs/azure2.png)

- **Container Apps:** the web app is public. The API is only reachable from inside the Container Apps environment.
- **Azure SQL (Basic):** one database holds both the club data and the accounts.
- **Container Registry (Basic):** each app pulls its image with its own managed identity, which only has the `AcrPull` role, so no registry password is stored.
- **Secrets:** the connection string, JWT key and seeded admin account are Container Apps secrets that Terraform fills in from Jenkins credentials.

### Running Jenkins

![status](docs/credentials.png)

1. Create a `.env` file in the repo root. Git ignores it. Leave the secret empty for now:

   ```
   JENKINS_SECRET=
   ```

2. Run `docker compose up -d jenkins`, open http://localhost:8080 and install the suggested plugins plus **Azure Credentials**.
3. Add a permanent node with the name and label `docker-agent`, remote root directory `/home/jenkins/agent`, launched by connecting it to the controller. Copy the secret from the node's page into `JENKINS_SECRET`.
4. Run `docker compose up -d --build agent`.
5. Add these under Manage Jenkins > Credentials:

   | ID                      | Kind                    | Value                                                   |
   | ----------------------- | ----------------------- | ------------------------------------------------------- |
   | `azure-sp`              | Azure Service Principal | Subscription ID, client ID, client secret and tenant ID |
   | `gdgrelay-seed-admin`   | Username with password  | Email and password of the first admin account           |
   | `gdgrelay-jwt-key`      | Secret text             | Output of `openssl rand -base64 32`                     |
   | `gdgrelay-sql-password` | Secret text             | Password for the SQL admin, without `;` or quotes       |

6. Create a Pipeline job that uses **Pipeline script from SCM** with this repository and the script path `Jenkinsfile`.

The service principal needs two roles on the subscription: **Contributor**, and **Role Based Access Control Administrator** limited to `AcrPull`. Terraform turns on the Azure services it needs by itself.
