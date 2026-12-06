variable "project" {
  description = "Short name of the product or company, used in names and the Project tag (lowercase, digits, hyphens)."
  type        = string
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,30}$", var.project))
    error_message = "Use 2-31 characters: lowercase letters, digits and hyphens, starting with a letter."
  }
}

variable "environment" {
  description = "Which environment this is: production, staging or development."
  type        = string
  validation {
    condition     = contains(["production", "staging", "development"], var.environment)
    error_message = "Use production, staging or development."
  }
}

variable "owner" {
  description = "Who answers for spend on what this kit manages: a team or a person's email. Goes in the Owner tag."
  type        = string
}

variable "cost_centre" {
  description = "Cost centre or budget line for the CostCentre tag, e.g. engineering."
  type        = string
  default     = "engineering"
}

variable "report_emails" {
  description = "Who gets the weekly report. Each address must confirm the AWS subscription email once."
  type        = list(string)
  validation {
    condition     = length(var.report_emails) > 0
    error_message = "Give at least one email address."
  }
}

variable "regions" {
  description = "Regions to check, e.g. [\"ap-south-1\", \"ap-south-2\"]. [] means the region the kit is applied in."
  type        = list(string)
  default     = []
}

variable "modify_volumes" {
  description = "Convert the reported gp2 volumes to gp3 (online, no downtime, cannot be undone for 6 hours). false only reports."
  type        = bool
  default     = false
}

variable "skip_tag_key" {
  description = "Volumes carrying this tag key are never reported or converted."
  type        = string
  default     = "gp3-migration-skip"
}

variable "prices_usd" {
  description = "EBS list prices in US$ a month used for the saving: per GB of gp2 and gp3, per gp3 IOPS above 3,000 and per MB/s above 125. Defaults are us-east-1; ap-south-1 is about 14% higher."
  type        = object({ gp2_gb = number, gp3_gb = number, gp3_iops = number, gp3_mbps = number })
  default     = { gp2_gb = 0.10, gp3_gb = 0.08, gp3_iops = 0.005, gp3_mbps = 0.04 }
}

variable "usd_to_inr" {
  description = "Rupees per US dollar, for the rupee figure in the report."
  type        = number
  default     = 85
}

variable "schedule" {
  description = "When the report runs (EventBridge Scheduler expression, Asia/Kolkata time)."
  type        = string
  default     = "cron(0 9 ? * MON *)"
}

variable "extra_tags" {
  description = "More tags to add to everything this kit creates."
  type        = map(string)
  default     = {}
}
