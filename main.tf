###############################################################################
# Local derivations
#
# - engine_family normalizes the (sometimes edition-suffixed) engine string to a
# coarse family used to pick the secure log-export defaults.
# - The three associated groups (subnet / parameter / option) are either created
# here or referenced by name; the locals resolve which name the instance uses.
# - The enhanced-monitoring role is created only when monitoring is enabled, no
# role was supplied, and creation is not opted out.
###############################################################################

locals {
 engine_family = (startswith(var.engine, "oracle") ? "oracle":
 startswith(var.engine, "sqlserver") ? "sqlserver":
 var.engine)

 # Secure-by-default log exports, applied only when the caller leaves the
 # variable null. An explicit [] disables exports.
 default_log_exports = {
 mysql = ["audit", "error", "general", "slowquery"]
 mariadb = ["audit", "error", "general", "slowquery"]
 postgres = ["postgresql", "upgrade"]
 oracle = ["alert", "audit", "listener", "trace"]
 sqlserver = ["agent", "error"]
 }
 enabled_cloudwatch_logs_exports = (var.enabled_cloudwatch_logs_exports != null
 ? var.enabled_cloudwatch_logs_exports
: lookup(local.default_log_exports, local.engine_family, []))

 # Resolved group names the instance points at (created group, or caller-supplied).
 db_subnet_group_name = var.create_db_subnet_group ? aws_db_subnet_group.this["this"].name: var.db_subnet_group_name
 parameter_group_name = var.create_db_parameter_group ? aws_db_parameter_group.this["this"].name: var.parameter_group_name
 option_group_name = var.create_db_option_group ? aws_db_option_group.this["this"].name: var.option_group_name

 # Enhanced-monitoring role wiring.
 monitoring_enabled = var.monitoring_interval > 0
 create_monitoring_role = local.monitoring_enabled && var.monitoring_role_arn == null && var.create_monitoring_role
 monitoring_role_arn = (local.monitoring_enabled
 ? (var.monitoring_role_arn != null ? var.monitoring_role_arn: aws_iam_role.enhanced_monitoring["this"].arn)
: null)

 # Performance Insights KMS key falls back to the storage CMK when set.
 performance_insights_kms_key_id = (var.performance_insights_enabled
 ? coalesce(var.performance_insights_kms_key_id, var.kms_key_arn, "")
: null)
}

###############################################################################
# DB subnet group
#
# Created from caller-supplied subnets (>=2 AZs). Guarded via for_each so it
# materializes only when create_db_subnet_group is true; otherwise the instance
# uses an externally-supplied subnet group name. db_subnet_group_name is
# FORCE-NEW on the instance.
###############################################################################

resource "aws_db_subnet_group" "this" {
 for_each = var.create_db_subnet_group ? { this = true }: {}

 name = var.db_subnet_group_name
 name_prefix = var.db_subnet_group_name == null ? "${coalesce(var.identifier, "rds")}-": null
 description = coalesce(var.db_subnet_group_description, "Managed by Terraform (tf_mod_aws_rds)")
 subnet_ids = var.subnet_ids

 tags = var.tags
}

###############################################################################
# DB parameter group
#
# Engine parameters. STATIC parameters require apply_method = "pending-reboot"
# and an instance reboot to take effect. Created group uses create_before_destroy
# so an in-place family/parameter change can swap cleanly.
###############################################################################

resource "aws_db_parameter_group" "this" {
 for_each = var.create_db_parameter_group ? { this = true }: {}

 name = var.parameter_group_name
 name_prefix = var.parameter_group_name == null ? "${coalesce(var.identifier, "rds")}-": null
 family = var.parameter_group_family
 description = coalesce(var.parameter_group_description, "Managed by Terraform (tf_mod_aws_rds)")
 skip_destroy = var.parameter_group_skip_destroy

 dynamic "parameter" {
 for_each = var.parameters
 content {
 name = parameter.key
 value = parameter.value.value
 apply_method = parameter.value.apply_method
 }
 }

 tags = var.tags

 lifecycle {
 create_before_destroy = true
 }
}

###############################################################################
# DB option group
#
# Engine-dependent (MySQL/MariaDB/Oracle/SQL Server). PostgreSQL has no option
# groups, so this defaults off. Created group uses create_before_destroy.
###############################################################################

resource "aws_db_option_group" "this" {
 for_each = var.create_db_option_group ? { this = true }: {}

 name = var.option_group_name
 name_prefix = var.option_group_name == null ? "${coalesce(var.identifier, "rds")}-": null
 engine_name = coalesce(var.option_group_engine_name, var.engine)
 major_engine_version = var.major_engine_version
 option_group_description = coalesce(var.option_group_description, "Managed by Terraform (tf_mod_aws_rds)")
 skip_destroy = var.option_group_skip_destroy

 dynamic "option" {
 for_each = var.options
 content {
 option_name = option.value.option_name
 port = try(option.value.port, null)
 version = try(option.value.version, null)
 db_security_group_memberships = try(option.value.db_security_group_memberships, null)
 vpc_security_group_memberships = try(option.value.vpc_security_group_memberships, null)

 dynamic "option_settings" {
 for_each = try(option.value.settings, {})
 content {
 name = option_settings.key
 value = option_settings.value
 }
 }
 }
 }

 tags = var.tags

 lifecycle {
 create_before_destroy = true
 }
}

###############################################################################
# Enhanced-monitoring IAM role (optional)
#
# Created only when Enhanced Monitoring is enabled, no monitoring_role_arn was
# supplied, and create_monitoring_role is true. Trusts monitoring.rds.amazonaws.com
# and attaches the AWS-managed AmazonRDSEnhancedMonitoringRole policy. The
# managed-policy ARN is partition-aware (aws / aws-us-gov / aws-cn).
###############################################################################

data "aws_partition" "this" {}

resource "aws_iam_role" "enhanced_monitoring" {
 for_each = local.create_monitoring_role ? { this = true }: {}

 name = var.monitoring_role_name
 name_prefix = var.monitoring_role_name == null ? "${coalesce(var.identifier, "rds")}-monitoring-": null
 description = "RDS Enhanced Monitoring role for ${coalesce(var.identifier, "rds")} (managed by tf_mod_aws_rds)."

 assume_role_policy = jsonencode({
 Version = "2012-10-17"
 Statement = [{
 Effect = "Allow"
 Action = "sts:AssumeRole"
 Principal = { Service = "monitoring.rds.amazonaws.com" }
 }]
 })

 tags = var.tags
}

resource "aws_iam_role_policy_attachment" "enhanced_monitoring" {
 for_each = local.create_monitoring_role ? { this = true }: {}

 role = aws_iam_role.enhanced_monitoring["this"].name
 policy_arn = "arn:${data.aws_partition.this.partition}:iam::aws:policy/service-role/AmazonRDSEnhancedMonitoringRole"
}

###############################################################################
# DB instance (keystone)
#
# Secure baseline: encrypted at rest, private, deletion-protected, automated
# backups on, final snapshot required, RDS-managed master password in Secrets
# Manager, Performance Insights on. FORCE-NEW: engine, identifier,
# db_subnet_group_name, character_set_name, timezone, and switching kms_key_id.
###############################################################################

resource "aws_db_instance" "this" {
 identifier = var.identifier
 identifier_prefix = var.identifier_prefix

 engine = var.engine
 engine_version = var.engine_version
 engine_lifecycle_support = var.engine_lifecycle_support
 instance_class = var.instance_class
 license_model = var.license_model

 # Storage
 allocated_storage = var.allocated_storage
 max_allocated_storage = var.max_allocated_storage
 storage_type = var.storage_type
 iops = var.iops
 storage_throughput = var.storage_throughput
 storage_encrypted = var.storage_encrypted
 kms_key_id = var.storage_encrypted ? var.kms_key_arn: null

 # Master credentials
 username = var.username
 password = var.manage_master_user_password ? null: var.password
 manage_master_user_password = var.manage_master_user_password ? true: null
 master_user_secret_kms_key_id = var.manage_master_user_password ? var.master_user_secret_kms_key_id: null

 # Database / catalog
 db_name = var.db_name
 port = var.port
 character_set_name = var.character_set_name
 nchar_character_set_name = var.nchar_character_set_name
 timezone = var.timezone

 # Networking & placement
 db_subnet_group_name = local.db_subnet_group_name
 vpc_security_group_ids = var.vpc_security_group_ids
 availability_zone = var.multi_az ? null: var.availability_zone
 multi_az = var.multi_az
 publicly_accessible = var.publicly_accessible
 network_type = var.network_type
 ca_cert_identifier = var.ca_cert_identifier
 iam_database_authentication_enabled = var.iam_database_authentication_enabled

 # Parameter / option groups
 parameter_group_name = local.parameter_group_name
 option_group_name = local.option_group_name

 # Backups, snapshots & deletion protection
 backup_retention_period = var.backup_retention_period
 backup_window = var.backup_window
 copy_tags_to_snapshot = var.copy_tags_to_snapshot
 delete_automated_backups = var.delete_automated_backups
 deletion_protection = var.deletion_protection
 skip_final_snapshot = var.skip_final_snapshot
 final_snapshot_identifier = var.skip_final_snapshot ? null: var.final_snapshot_identifier
 snapshot_identifier = var.snapshot_identifier
 replicate_source_db = var.replicate_source_db

 # Maintenance & upgrades
 auto_minor_version_upgrade = var.auto_minor_version_upgrade
 allow_major_version_upgrade = var.allow_major_version_upgrade
 apply_immediately = var.apply_immediately
 maintenance_window = var.maintenance_window

 # Monitoring & insights
 monitoring_interval = var.monitoring_interval
 monitoring_role_arn = local.monitoring_role_arn
 performance_insights_enabled = var.performance_insights_enabled
 performance_insights_kms_key_id = local.performance_insights_kms_key_id == "" ? null: local.performance_insights_kms_key_id
 performance_insights_retention_period = var.performance_insights_enabled ? var.performance_insights_retention_period: null
 database_insights_mode = var.database_insights_mode
 enabled_cloudwatch_logs_exports = local.enabled_cloudwatch_logs_exports

 dynamic "blue_green_update" {
 for_each = var.blue_green_update != null ? [var.blue_green_update]: []
 content {
 enabled = blue_green_update.value.enabled
 }
 }

 tags = var.tags

 dynamic "timeouts" {
 for_each = (var.timeouts.create != null || var.timeouts.update != null || var.timeouts.delete != null) ? [var.timeouts]: []
 content {
 create = try(timeouts.value.create, null)
 update = try(timeouts.value.update, null)
 delete = try(timeouts.value.delete, null)
 }
 }
}

###############################################################################
# Feature-role associations
#
# Grant the instance access to other AWS services for a named feature (e.g. S3
# import/export). Keyed by a stable name; referenced by role ARN. Created after
# the instance exists.
###############################################################################

resource "aws_db_instance_role_association" "this" {
 for_each = var.instance_role_associations

 db_instance_identifier = aws_db_instance.this.identifier
 feature_name = each.value.feature_name
 role_arn = each.value.role_arn
}
