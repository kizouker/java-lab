# --- The three shared inputs (same in gcp/ and aws/) ---

variable "viggen_count" {
  description = "Viggen servers in the active pool: 2, 4 or 8."
  type        = number
  default     = 2
}

variable "active_color" {
  description = "Pool that gets all traffic: blue or green."
  type        = string
  default     = "blue"
}

variable "lb_strategy" {
  description = "HAProxy balance mode: roundrobin, leastconn or source."
  type        = string
  default     = "roundrobin"
}

# --- Azure-specific inputs ---

variable "resource_group_name" {
  description = "One resource group for the whole lab."
  type        = string
  default     = "rg-perflab"
}

variable "location" {
  description = "Azure region."
  type        = string
  default     = "swedencentral"
}

variable "standby_count" {
  description = "Servers in the pool without traffic. 0 saves money."
  type        = number
  default     = 0
}

variable "viggen_vm_size" {
  description = "VM size for Viggen. B1s has 1 GB RAM; use Standard_B2s if the JVM needs more."
  type        = string
  default     = "Standard_B1s"
}

variable "haproxy_vm_size" {
  description = "VM size for the HAProxy load balancer."
  type        = string
  default     = "Standard_B1s"
}

variable "viggen_jar_url" {
  description = "HTTPS URL of viggen.jar (for example a GitHub release asset). No default on purpose."
  type        = string
}

variable "admin_username" {
  description = "Linux admin user on the VMs."
  type        = string
  default     = "azureuser"
}

variable "ssh_public_key" {
  description = "SSH public key text for the admin user (pass with -var or TF_VAR_ssh_public_key)."
  type        = string
}

variable "ssh_allowed_source" {
  description = "Source (CIDR or service tag) allowed to SSH to the HAProxy VM. null = no SSH rule."
  type        = string
  default     = null
}

variable "http_allowed_source" {
  description = "Source allowed to reach the load balancer on port 80."
  type        = string
  default     = "Internet"
}

variable "sql_admin_login" {
  description = "SQL admin login name (not a secret)."
  type        = string
  default     = "perflabadmin"
}

variable "sql_admin_password" {
  description = "SQL admin password. Give it with TF_VAR_sql_admin_password or at the prompt. Never in a file."
  type        = string
  sensitive   = true
}

variable "sql_entra_admin_login" {
  description = "Optional Entra ID admin display name for SQL. The signed-in identity becomes admin. null = skip."
  type        = string
  default     = null
}

variable "sql_auto_pause_minutes" {
  description = "Serverless SQL pauses after this many idle minutes (saves credit)."
  type        = number
  default     = 60
}

# --- Autoscale (PL-REQ-012). Numbers are open question Q3. ---

variable "autoscale_enabled" {
  description = "Turn on the CPU autoscale rule for the active pool."
  type        = bool
  default     = false
}

variable "autoscale_max" {
  description = "PLACEHOLDER (Q3): most Viggen servers autoscale may create."
  type        = number
  default     = 8
}

variable "autoscale_cpu_out" {
  description = "PLACEHOLDER (Q3): add a server when average CPU % is above this."
  type        = number
  default     = 70
}

variable "autoscale_cpu_in" {
  description = "PLACEHOLDER (Q3): remove a server when average CPU % is below this."
  type        = number
  default     = 30
}

variable "autoscale_window" {
  description = "PLACEHOLDER (Q3): time window for the CPU average (ISO 8601)."
  type        = string
  default     = "PT5M"
}

variable "autoscale_cooldown" {
  description = "PLACEHOLDER (Q3): wait time after a scale action (ISO 8601)."
  type        = string
  default     = "PT5M"
}

variable "tags" {
  description = "Tags on every resource."
  type        = map(string)
  default = {
    project = "perflab"
  }
}
