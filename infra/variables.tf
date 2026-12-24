variable "prefix" {
  description = "prefix name used for all resources"
  type        = string
}

variable "location" {
  type    = string
  default = "canadacentral"
}

#database password, Jenkins passes it from the gdgrelay-sql-password credential
variable "sql_password" {
  type      = string
  sensitive = true
}

variable "image_tag" {
  description = "tag of the images to deploy, Jenkins sets this for each build"
  type        = string
}

#first admin account of the site, Jenkins passes these from the gdgrelay-seed-admin credential
variable "seed_admin_email" {
  type      = string
  sensitive = true
}

variable "seed_admin_password" {
  description = "at least 6 characters with an uppercase letter, a lowercase letter, a digit and a symbol"
  type        = string
  sensitive   = true
}

#jenkins passes it from the gdgrelay-jwt-key credential
variable "jwt_key" {
  type      = string
  sensitive = true
}
