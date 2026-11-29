# Cloud-neutral inputs. Every cloud folder (azure/, gcp/, aws/) passes the same
# three main inputs: viggen_count, active_color, lb_strategy (PL-REQ-040).

variable "viggen_count" {
  description = "Number of Viggen servers in the active pool: 2, 4 or 8 (PL-REQ-011)."
  type        = number

  validation {
    condition     = contains([2, 4, 8], var.viggen_count)
    error_message = "viggen_count must be 2, 4 or 8."
  }
}

variable "active_color" {
  description = "Pool that gets all traffic: blue or green (PL-REQ-020)."
  type        = string

  validation {
    condition     = contains(["blue", "green"], var.active_color)
    error_message = "active_color must be blue or green."
  }
}

variable "lb_strategy" {
  description = "HAProxy balance mode: roundrobin, leastconn or source (PL-REQ-030)."
  type        = string

  validation {
    condition     = contains(["roundrobin", "leastconn", "source"], var.lb_strategy)
    error_message = "lb_strategy must be roundrobin, leastconn or source."
  }
}

variable "standby_count" {
  description = "Servers in the pool that gets no traffic. 0 saves money; set it to viggen_count before a blue-green switch."
  type        = number
  default     = 0

  validation {
    condition     = var.standby_count >= 0 && var.standby_count <= 8
    error_message = "standby_count must be between 0 and 8."
  }
}

variable "viggen_jar_url" {
  description = "HTTPS URL the Viggen servers download viggen.jar from."
  type        = string
}

variable "viggen_port" {
  description = "Port Viggen listens on."
  type        = number
  default     = 8080
}

variable "viggen_env" {
  description = "Extra environment variables for Viggen (no secrets: they end up in VM user data)."
  type        = map(string)
  default     = {}
}

variable "viggen_java_opts" {
  description = "JVM options for Viggen."
  type        = string
  default     = "-XX:MaxRAMPercentage=60"
}
