#resource group
resource "azurerm_resource_group" "rg" {
  name     = "rg-${var.prefix}"
  location = var.location
}

#container registry
resource "azurerm_container_registry" "acr" {
  name                = "acr${var.prefix}" #letters and numbers only
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  sku                 = "Basic"
  admin_enabled       = false
}

#sql database
resource "azurerm_mssql_server" "sql" {
  name                          = "sql-${var.prefix}"
  location                      = azurerm_resource_group.rg.location
  resource_group_name           = azurerm_resource_group.rg.name
  version                       = "12.0"
  minimum_tls_version           = "1.2"
  public_network_access_enabled = true
  #the reason db has public_network_access=true is because it has to be reachable from different networks (container apps live in a different network)

  administrator_login          = "gdgadmin"
  administrator_login_password = var.sql_password
}

resource "azurerm_mssql_database" "db" {
  name      = "sqldb-${var.prefix}"
  server_id = azurerm_mssql_server.sql.id
  sku_name  = "Basic"
}

#limit access to db
resource "azurerm_mssql_firewall_rule" "azure_services" {
  name             = "allow-azure-services"
  server_id        = azurerm_mssql_server.sql.id
  start_ip_address = "0.0.0.0"
  end_ip_address   = "0.0.0.0"
}

#container apps
resource "azurerm_container_app_environment" "env" {
  name                = "cae-${var.prefix}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
}

#only reachable from the env
resource "azurerm_container_app" "backend" {
  name                         = "ca-${var.prefix}-backend"
  resource_group_name          = azurerm_resource_group.rg.name
  container_app_environment_id = azurerm_container_app_environment.env.id
  revision_mode                = "Single"

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.backend.id]
  }

  registry {
    server   = azurerm_container_registry.acr.login_server
    identity = azurerm_user_assigned_identity.backend.id
  }

  secret {
    name  = "db-connection"
    value = "Server=tcp:${azurerm_mssql_server.sql.fully_qualified_domain_name},1433;Initial Catalog=${azurerm_mssql_database.db.name};User Id=${azurerm_mssql_server.sql.administrator_login};Password=${var.sql_password};Encrypt=True;"
  }

  secret {
    name  = "jwt-key"
    value = var.jwt_key
  }

  ingress {
    external_enabled = false
    target_port      = 8080
    transport        = "auto"

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  template {
    min_replicas = 1
    max_replicas = 2

    container {
      name   = "backend"
      image  = "${azurerm_container_registry.acr.login_server}/gdgrelay-api:${var.image_tag}"
      cpu    = 0.25
      memory = "0.5Gi"

      env {
        name        = "ConnectionStrings__DefaultConnection"
        secret_name = "db-connection"
      }

      env {
        name        = "Jwt__Key"
        secret_name = "jwt-key"
      }

      env {
        name  = "TZ"
        value = "America/Toronto"
      }
    }
  }

  depends_on = [azurerm_role_assignment.backend_arc_pull]
}

#accessible to the public
resource "azurerm_container_app" "frontend" {
  name                         = "ca-${var.prefix}-frontend"
  resource_group_name          = azurerm_resource_group.rg.name
  container_app_environment_id = azurerm_container_app_environment.env.id
  revision_mode                = "Single"

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.frontend.id]
  }

  registry {
    server   = azurerm_container_registry.acr.login_server
    identity = azurerm_user_assigned_identity.frontend.id
  }

  secret {
    name  = "db-connection"
    value = "Server=tcp:${azurerm_mssql_server.sql.fully_qualified_domain_name},1433;Initial Catalog=${azurerm_mssql_database.db.name};User Id=${azurerm_mssql_server.sql.administrator_login};Password=${var.sql_password};Encrypt=True;"
  }

  secret {
    name  = "jwt-key"
    value = var.jwt_key
  }

  secret {
    name  = "seed-admin-email"
    value = var.seed_admin_email
  }

  secret {
    name  = "seed-admin-password"
    value = var.seed_admin_password
  }

  ingress {
    external_enabled = true
    target_port      = 8080
    transport        = "auto"

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  template {
    min_replicas = 1
    max_replicas = 2

    container {
      name   = "frontend"
      image  = "${azurerm_container_registry.acr.login_server}/gdgrelay-web:${var.image_tag}"
      cpu    = 0.25
      memory = "0.5Gi"

      env {
        name  = "ApiSettings__BaseUrl"
        value = "https://${azurerm_container_app.backend.ingress[0].fqdn}/"
      }

      env {
        name        = "ConnectionStrings__IdentityConnection"
        secret_name = "db-connection"
      }

      env {
        name        = "Jwt__Key"
        secret_name = "jwt-key"
      }

      env {
        name        = "SeedAdmin__Email"
        secret_name = "seed-admin-email"
      }

      env {
        name        = "SeedAdmin__Password"
        secret_name = "seed-admin-password"
      }

      env {
        name  = "TZ"
        value = "America/Toronto"
      }
    }
  }

  depends_on = [azurerm_role_assignment.frontend_acr_pull]
}
