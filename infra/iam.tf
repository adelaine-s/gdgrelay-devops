#equivalent to IAM role
resource "azurerm_user_assigned_identity" "backend" {
  name                = "id-${var.prefix}-backend"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
}

resource "azurerm_user_assigned_identity" "frontend" {
  name                = "id-${var.prefix}-frontend"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
}

#policy attachment to identities
#only allow pull from specified registry
resource "azurerm_role_assignment" "backend_arc_pull" {
  principal_id         = azurerm_user_assigned_identity.backend.principal_id
  scope                = azurerm_container_registry.acr.id
  role_definition_name = "AcrPull" #equivalent to IAM policy
}

resource "azurerm_role_assignment" "frontend_acr_pull" {
  principal_id         = azurerm_user_assigned_identity.frontend.principal_id
  scope                = azurerm_container_registry.acr.id
  role_definition_name = "AcrPull"
}
