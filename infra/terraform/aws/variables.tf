# Same inputs as ../azure (PL-REQ-040).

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

variable "standby_count" {
  description = "Servers in the pool without traffic. 0 saves money."
  type        = number
  default     = 0
}

variable "viggen_jar_url" {
  description = "HTTPS URL of viggen.jar."
  type        = string
  default     = "https://example.invalid/viggen.jar"
}
