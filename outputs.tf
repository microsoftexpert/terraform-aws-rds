###############################################################################
# Primary outputs (id + arn)
#
# arn is the cross-resource reference type throughout AWS — consumed by IAM
# policies, AWS Backup selections and Secrets Manager rotation wiring.
###############################################################################

output "id" {
 description = "The RDS DB instance id (the instance identifier)."
 value = aws_db_instance.this.id
}

output "arn" {
 description = <<EOT
The ARN of the DB instance (cross-resource reference type:
arn:aws:rds:<region>:<account>:db:<identifier>). Consumed by IAM policies, AWS
Backup (tf_mod_aws_backup) selections and Secrets Manager rotation.
EOT
 value = aws_db_instance.this.arn
}

output "identifier" {
 description = "The DB instance identifier (generated when identifier/identifier_prefix were omitted)."
 value = aws_db_instance.this.identifier
}

###############################################################################
# Connection attributes
###############################################################################

output "endpoint" {
 description = "Connection endpoint in host:port format. Wire into application config or tf_mod_aws_rds_proxy."
 value = aws_db_instance.this.endpoint
}

output "address" {
 description = "DNS hostname of the instance (without the port). Use as the alias/CNAME target for a Route 53 record."
 value = aws_db_instance.this.address
}

output "port" {
 description = "Port the database accepts connections on."
 value = aws_db_instance.this.port
}

output "hosted_zone_id" {
 description = "Canonical Route 53 hosted zone id of the instance endpoint, for an alias record (tf_mod_aws_route53_zone)."
 value = aws_db_instance.this.hosted_zone_id
}

output "resource_id" {
 description = "Region-unique, immutable RDS resource id (dbi-...). Use in IAM database-auth policies (rds-db:connect)."
 value = aws_db_instance.this.resource_id
}

###############################################################################
# Master-password secret (RDS-managed)
#
# Only populated when manage_master_user_password is true. The module never
# emits the password itself — only the Secrets Manager secret ARN.
###############################################################################

output "master_user_secret_arn" {
 description = "ARN of the RDS-managed master user secret in Secrets Manager (null unless manage_master_user_password is true). Consumed by tf_mod_aws_secrets_manager-aware consumers."
 value = try(aws_db_instance.this.master_user_secret[0].secret_arn, null)
}

output "master_user_secret" {
 description = "Full RDS-managed master user secret object ({ kms_key_id, secret_arn, secret_status }), or null when manage_master_user_password is false."
 value = try(aws_db_instance.this.master_user_secret[0], null)
}

###############################################################################
# Associated groups
###############################################################################

output "db_subnet_group_name" {
 description = "Name of the DB subnet group the instance uses (created here, or the supplied existing group)."
 value = local.db_subnet_group_name
}

output "db_subnet_group_arn" {
 description = "ARN of the DB subnet group created by this module (null when an existing group is reused)."
 value = try(aws_db_subnet_group.this["this"].arn, null)
}

output "parameter_group_name" {
 description = "Name of the DB parameter group the instance uses (created here, or the supplied existing group)."
 value = local.parameter_group_name
}

output "parameter_group_arn" {
 description = "ARN of the DB parameter group created by this module (null when an existing group is reused)."
 value = try(aws_db_parameter_group.this["this"].arn, null)
}

output "option_group_name" {
 description = "Name of the DB option group the instance uses (created here, the supplied existing group, or null for the engine default)."
 value = local.option_group_name
}

output "option_group_arn" {
 description = "ARN of the DB option group created by this module (null when not created)."
 value = try(aws_db_option_group.this["this"].arn, null)
}

###############################################################################
# Enhanced-monitoring role
###############################################################################

output "monitoring_role_arn" {
 description = "ARN of the Enhanced Monitoring IAM role in use (created here or supplied), or null when monitoring is disabled."
 value = local.monitoring_role_arn
}

###############################################################################
# Engine metadata
###############################################################################

output "engine" {
 description = "The database engine of the instance."
 value = aws_db_instance.this.engine
}

output "engine_version_actual" {
 description = "The running engine version (resolved from a prefix when allow_major_version_upgrade is used)."
 value = aws_db_instance.this.engine_version_actual
}

output "status" {
 description = "Current status of the DB instance (e.g. available)."
 value = aws_db_instance.this.status
}

###############################################################################
# Tags
###############################################################################

output "tags_all" {
 description = "All tags on the DB instance, including those inherited from provider default_tags (resource tags win on key conflict)."
 value = aws_db_instance.this.tags_all
}
