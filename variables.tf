###############################################################################
# Identity
###############################################################################

variable "identifier" {
 description = <<EOT
Name (identifier) of the DB instance. FORCE-NEW — changing it destroys and
recreates the instance (and its endpoint DNS changes). Mutually exclusive with
identifier_prefix. Leave null to let identifier_prefix or the provider generate
one. Must be 1-63 characters, lowercase alphanumeric or hyphens, begin with a
letter, not end with a hyphen, and not contain two consecutive hyphens.
EOT
 type = string
 default = null

 validation {
 condition = !(var.identifier != null && var.identifier_prefix != null)
 error_message = "Set at most one of identifier or identifier_prefix; they are mutually exclusive."
 }

 validation {
 condition = var.identifier == null || (can(regex("^[a-z]([a-z0-9-]{0,61}[a-z0-9])?$", coalesce(var.identifier, "x"))) &&
 !strcontains(coalesce(var.identifier, "x"), "--"))
 error_message = "identifier must be 1-63 chars, lowercase, start with a letter, contain only letters/digits/hyphens, have no consecutive hyphens, and not end with a hyphen."
 }
}

variable "identifier_prefix" {
 description = <<EOT
Creates a unique DB instance identifier beginning with this prefix. FORCE-NEW.
Conflicts with identifier. Prefer identifier_prefix for generated/ephemeral
instances so plans never collide on a hard-coded identifier.
EOT
 type = string
 default = null
}

###############################################################################
# Engine (mostly FORCE-NEW)
###############################################################################

variable "engine" {
 description = <<EOT
Database engine for this DB instance. FORCE-NEW — changing the engine replaces
the instance. This module targets NON-Aurora engines only (Aurora is
aws_rds_cluster, handled by tf_mod_aws_rds_aurora). Common values:
 - "mysql", "mariadb", "postgres"
 - "oracle-ee", "oracle-ee-cdb", "oracle-se2", "oracle-se2-cdb"
 - "sqlserver-ee", "sqlserver-se", "sqlserver-ex", "sqlserver-web"
 - "db2-ae", "db2-se"
Drives the engine-appropriate CloudWatch log-export defaults below.
EOT
 type = string

 validation {
 condition = !startswith(var.engine, "aurora")
 error_message = "engine must be a non-Aurora engine. Use tf_mod_aws_rds_aurora for aurora-mysql / aurora-postgresql clusters."
 }
}

variable "engine_version" {
 description = <<EOT
Engine version to run (e.g. "16.4" for postgres, "8.0.39" for mysql). A prefix
(e.g. "16") is accepted when allow_major_version_upgrade is true; the resolved
version is exposed via the engine_version_actual output. Leave null to let RDS
choose the current default version for the engine.
EOT
 type = string
 default = null
}

variable "engine_lifecycle_support" {
 description = <<EOT
Life-cycle/Extended Support setting (RDS for MySQL and PostgreSQL only). One of
"open-source-rds-extended-support" or "open-source-rds-extended-support-disabled".
Null (default) inherits the AWS default.
EOT
 type = string
 default = null

 validation {
 condition = var.engine_lifecycle_support == null || contains(["open-source-rds-extended-support", "open-source-rds-extended-support-disabled"], coalesce(var.engine_lifecycle_support, "x"))
 error_message = "engine_lifecycle_support must be open-source-rds-extended-support or open-source-rds-extended-support-disabled (or null)."
 }
}

variable "instance_class" {
 description = <<EOT
Compute and memory capacity class of the DB instance (e.g. "db.t3.medium",
"db.m6i.large", "db.r6g.xlarge"). The class must be offered for the chosen
engine/version in the target Region, and must support the security features
enabled here (e.g. Performance Insights).
EOT
 type = string
}

###############################################################################
# Storage (secure default: encrypted at rest)
###############################################################################

variable "allocated_storage" {
 description = <<EOT
Allocated storage in gibibytes. Required unless restoring from a snapshot or
creating a read replica (both inherit the source's storage). When
max_allocated_storage is set, this is the initial allocation and storage
autoscaling manages growth above it.
EOT
 type = number
 default = null
}

variable "max_allocated_storage" {
 description = <<EOT
Upper limit in gibibytes to which RDS can automatically scale storage. Set
higher than allocated_storage to enable storage autoscaling; 0 (default)
disables it. Terraform ignores storage drift between allocated_storage and the
autoscaled value once scaling has occurred.
EOT
 type = number
 default = 0
}

variable "storage_type" {
 description = <<EOT
Storage type for the instance. Null (default) lets RDS choose (gp3 for most new
instances). One of: "standard" (magnetic), "gp2", "gp3", "io1", "io2". Use gp3
or io1/io2 for provisioned-IOPS / high-throughput workloads.
EOT
 type = string
 default = null

 validation {
 condition = var.storage_type == null || contains(["standard", "gp2", "gp3", "io1", "io2"], coalesce(var.storage_type, "x"))
 error_message = "storage_type must be one of: standard, gp2, gp3, io1, io2 (or null)."
 }
}

variable "iops" {
 description = <<EOT
Provisioned IOPS. Required for io1/io2 and optional for gp3 above its baseline
throughput threshold. Null (default) uses the storage type's baseline.
EOT
 type = number
 default = null
}

variable "storage_throughput" {
 description = <<EOT
Storage throughput value in MiB/s (gp3 only). Null (default) uses the gp3
baseline. Cannot be set unless storage_type is gp3.
EOT
 type = number
 default = null
}

variable "storage_encrypted" {
 description = <<EOT
Whether the DB instance storage is encrypted at rest. SECURE DEFAULT: true (PII/privacy-regulation baseline). When kms_key_arn is null, encryption uses the AWS-managed RDS
key (aws/rds); supply a CMK via kms_key_arn for customer-managed encryption.
Switching this field (or the KMS key) FORCES a new instance. Set false only with
a documented exception.
EOT
 type = bool
 default = true
}

variable "kms_key_arn" {
 description = <<EOT
ARN of the KMS customer-managed key (CMK) used to encrypt storage at rest. Wire
from tf_mod_aws_kms. Null (default) uses the AWS-managed aws/rds key. The key
policy must allow RDS to use it (kms:DescribeKey, kms:CreateGrant). Changing the
key on an existing instance FORCES replacement. Only honored when
storage_encrypted is true.
EOT
 type = string
 default = null
}

###############################################################################
# Master credentials (secure default: RDS-managed password in Secrets Manager)
###############################################################################

variable "username" {
 description = <<EOT
Master (admin) username for the DB instance. Required for a new instance (not
for a read replica or snapshot restore, which inherit the source's credentials).
EOT
 type = string
 default = null
}

variable "manage_master_user_password" {
 description = <<EOT
Whether RDS manages the master user password in AWS Secrets Manager. SECURE
DEFAULT: true — the password is generated and rotated by RDS, lives only in
Secrets Manager, and is NEVER an output of this module (the secret ARN is
surfaced via master_user_secret instead). Set false only to supply your own
password via var.password (which is then stored in Terraform state in
plaintext — strongly discouraged). Mutually exclusive with password.
EOT
 type = bool
 default = true
}

variable "password" {
 description = <<EOT
Master user password. Only used (and required) when
manage_master_user_password is false. WARNING: stored in Terraform state in
plaintext. Prefer manage_master_user_password = true. Marked sensitive.
EOT
 type = string
 default = null
 sensitive = true

 validation {
 condition = !(var.manage_master_user_password == true && var.password != null)
 error_message = "Do not set password when manage_master_user_password is true; RDS generates and manages the password."
 }
}

variable "master_user_secret_kms_key_id" {
 description = <<EOT
KMS key ID/ARN used to encrypt the RDS-managed master user secret in Secrets
Manager. Only honored when manage_master_user_password is true. Null (default)
uses the AWS-managed aws/secretsmanager key. Wire a CMK from tf_mod_aws_kms for
customer-managed secret encryption.
EOT
 type = string
 default = null
}

variable "iam_database_authentication_enabled" {
 description = <<EOT
Whether IAM database authentication is enabled (MySQL/PostgreSQL). Opt-in;
default false. When true, database users can authenticate with short-lived IAM
auth tokens instead of a password — pair with the resource_id output in an IAM
policy (rds-db:connect).
EOT
 type = bool
 default = false
}

###############################################################################
# Database / catalog
###############################################################################

variable "db_name" {
 description = <<EOT
Name of the initial database created with the instance. Not applicable to Oracle
or SQL Server (omit for those). For Oracle this maps to the SID and must be
uppercase. Null (default) creates no initial database (MySQL/PostgreSQL/MariaDB).
EOT
 type = string
 default = null
}

variable "port" {
 description = <<EOT
Port on which the database accepts connections. Null (default) uses the engine
default (3306 MySQL/MariaDB, 5432 PostgreSQL, 1521 Oracle, 1433 SQL Server).
EOT
 type = number
 default = null
}

variable "character_set_name" {
 description = <<EOT
Character set for DB encoding (Oracle and Microsoft SQL Server only). FORCE-NEW
and cannot be changed after creation. Null (default) uses the engine default.
EOT
 type = string
 default = null
}

variable "nchar_character_set_name" {
 description = <<EOT
National character set for the NCHAR/NVARCHAR2/NCLOB data types (Oracle only).
FORCE-NEW. Null (default) uses the engine default.
EOT
 type = string
 default = null
}

variable "timezone" {
 description = <<EOT
Time zone of the DB instance (Microsoft SQL Server only). FORCE-NEW. Null
(default) uses UTC.
EOT
 type = string
 default = null
}

variable "license_model" {
 description = <<EOT
License model for the instance (engine-dependent), e.g. "license-included",
"bring-your-own-license", "general-public-license". Null (default) uses the
engine default.
EOT
 type = string
 default = null
}

###############################################################################
# Networking & placement (secure default: private, not publicly accessible)
###############################################################################

variable "subnet_ids" {
 description = <<EOT
List of subnet IDs for the DB subnet group this module creates. Wire PRIVATE
subnets from tf_mod_aws_vpc — must span at least two Availability Zones. Required
when create_db_subnet_group is true (the default). Ignored when
create_db_subnet_group is false (the module then uses var.db_subnet_group_name).
EOT
 type = list(string)
 default = []

 validation {
 condition = !var.create_db_subnet_group || length(var.subnet_ids) >= 2
 error_message = "Provide at least two subnet_ids spanning two AZs when create_db_subnet_group is true."
 }
}

variable "create_db_subnet_group" {
 description = <<EOT
Whether this module creates the DB subnet group from subnet_ids. Default true.
Set false to reuse an existing subnet group supplied via db_subnet_group_name
(e.g. a shared, org-managed group).
EOT
 type = bool
 default = true
}

variable "db_subnet_group_name" {
 description = <<EOT
Name of the DB subnet group. When create_db_subnet_group is true this is the
NAME of the group the module creates (null lets the provider generate one from
the identifier). When create_db_subnet_group is false this must reference an
EXISTING subnet group. FORCE-NEW on the instance when changed.
EOT
 type = string
 default = null

 validation {
 condition = var.create_db_subnet_group || var.db_subnet_group_name != null
 error_message = "Set db_subnet_group_name (an existing group) when create_db_subnet_group is false."
 }
}

variable "vpc_security_group_ids" {
 description = <<EOT
List of VPC security group IDs to attach to the DB instance. Wire from
tf_mod_aws_security_group — the group(s) must allow ingress on the DB port only
from authorized application tiers (never 0.0.0.0/0). At least one is strongly
recommended; an empty list falls back to the VPC default security group.
EOT
 type = list(string)
 default = []
}

variable "availability_zone" {
 description = <<EOT
Specific Availability Zone to place a single-AZ instance in (e.g. "us-east-1a").
Null (default) lets RDS choose. Cannot be combined with multi_az = true.
EOT
 type = string
 default = null
}

variable "multi_az" {
 description = <<EOT
Whether the instance is a Multi-AZ deployment (synchronous standby in a second
AZ for automatic failover). Default false. Enable for production PII workloads
that require high availability; incompatible with availability_zone.
EOT
 type = bool
 default = false
}

variable "publicly_accessible" {
 description = <<EOT
Whether the instance gets a public IP and is reachable from outside the VPC.
SECURE DEFAULT: false (baseline — PII/privacy-regulation databases stay private). Set true
only for a deliberately internet-facing database, which also requires public
subnets in the subnet group and a permissive security group — a documented
exception.
EOT
 type = bool
 default = false
}

variable "network_type" {
 description = <<EOT
Network type of the instance. One of "IPV4" or "DUAL" (dual-stack). Null
(default) uses the AWS default ("IPV4").
EOT
 type = string
 default = null

 validation {
 condition = var.network_type == null || contains(["IPV4", "DUAL"], coalesce(var.network_type, "IPV4"))
 error_message = "network_type must be IPV4 or DUAL (or null)."
 }
}

variable "ca_cert_identifier" {
 description = <<EOT
Identifier of the CA certificate for the instance's server certificate (e.g.
"rds-ca-rsa2048-g1"). Null (default) uses the current RDS default CA. Rotate
ahead of CA expiry to avoid TLS connection failures.
EOT
 type = string
 default = null
}

###############################################################################
# Backups, snapshots & deletion protection (secure defaults)
###############################################################################

variable "backup_retention_period" {
 description = <<EOT
Number of days automated backups are retained (0-35). SECURE DEFAULT: 7 (>0, so
automated backups are ON). A value of 0 DISABLES automated backups (discouraged;
also blocks read replicas and low-downtime updates). Minimum 1 to keep backups
enabled.
EOT
 type = number
 default = 7

 validation {
 condition = var.backup_retention_period >= 0 && var.backup_retention_period <= 35
 error_message = "backup_retention_period must be between 0 and 35 days."
 }
}

variable "backup_window" {
 description = <<EOT
Daily UTC time range during which automated backups are taken, e.g.
"03:00-04:00". Must not overlap maintenance_window. Null (default) lets RDS pick
a window.
EOT
 type = string
 default = null
}

variable "copy_tags_to_snapshot" {
 description = <<EOT
Whether to copy all instance tags to automated and manual snapshots. Default
true so snapshots carry the same governance/cost tags as the instance.
EOT
 type = bool
 default = true
}

variable "delete_automated_backups" {
 description = <<EOT
Whether automated backups are removed immediately when the instance is deleted.
Default false (baseline — retain automated backups after deletion for
recovery). Set true only when you are certain backups are not needed.
EOT
 type = bool
 default = false
}

variable "deletion_protection" {
 description = <<EOT
Whether deletion protection is enabled on the instance. SECURE DEFAULT: true
(baseline). Terraform CANNOT destroy the instance until this is set to false
and applied first. Set false only when you intend to tear the database down.
EOT
 type = bool
 default = true
}

variable "skip_final_snapshot" {
 description = <<EOT
Whether to skip taking a final snapshot before the instance is destroyed. SECURE
DEFAULT: false — a final snapshot is taken and final_snapshot_identifier is
required at destroy. Set true (discouraged) only for throwaway databases where
losing the data at destroy is acceptable.
EOT
 type = bool
 default = false
}

variable "final_snapshot_identifier" {
 description = <<EOT
Name of the final snapshot taken when the instance is destroyed. Required when
skip_final_snapshot is false. Must begin with a letter and contain only
alphanumerics and hyphens. Null is valid only when skip_final_snapshot is true.
EOT
 type = string
 default = null

 validation {
 condition = var.skip_final_snapshot || var.final_snapshot_identifier != null
 error_message = "final_snapshot_identifier is required when skip_final_snapshot is false."
 }
}

variable "snapshot_identifier" {
 description = <<EOT
Identifier (or ARN) of a DB snapshot to restore the instance FROM at creation.
FORCE-NEW. Null (default) creates a fresh empty instance. When set, engine and
storage are inherited from the snapshot.
EOT
 type = string
 default = null
}

variable "replicate_source_db" {
 description = <<EOT
Identifier (or ARN) of a source DB instance to create a read replica of.
FORCE-NEW. Null (default) creates a primary instance. When set, several
attributes (username, password, allocated_storage, backups) are inherited from
the source and must be omitted here.
EOT
 type = string
 default = null
}

###############################################################################
# Maintenance & version upgrades (secure defaults)
###############################################################################

variable "auto_minor_version_upgrade" {
 description = <<EOT
Whether minor engine version upgrades are applied automatically during the
maintenance window. SECURE DEFAULT: true (keeps the engine patched). Set false
only when a workload pins an exact minor version.
EOT
 type = bool
 default = true
}

variable "allow_major_version_upgrade" {
 description = <<EOT
Whether major version upgrades are permitted (applied when engine_version
crosses a major boundary). Default false. Major upgrades can break compatibility
and require a matching parameter-group family — enable deliberately.
EOT
 type = bool
 default = false
}

variable "apply_immediately" {
 description = <<EOT
Whether modifications are applied immediately rather than during the next
maintenance window. Default false (changes wait for the window, minimizing
unplanned downtime). true can cause an immediate reboot/brief outage.
EOT
 type = bool
 default = false
}

variable "maintenance_window" {
 description = <<EOT
Weekly UTC time range for system maintenance, e.g. "Mon:04:00-Mon:04:30". Must
not overlap backup_window. Null (default) lets RDS pick a window.
EOT
 type = string
 default = null
}

variable "blue_green_update" {
 description = <<EOT
Low-downtime update configuration using RDS Blue/Green deployments (MySQL,
MariaDB, PostgreSQL only; requires backups enabled and no replicas).

 - enabled: whether to use a Blue/Green deployment for qualifying updates.

Null (default) applies updates in-place.
EOT
 type = object({
 enabled = bool
 })
 default = null
}

###############################################################################
# Monitoring & insights (secure default: Performance Insights ON, encrypted)
###############################################################################

variable "performance_insights_enabled" {
 description = <<EOT
Whether Performance Insights is enabled. SECURE DEFAULT: true (observability
baseline). Performance Insights data is encrypted; supply
performance_insights_kms_key_id (or kms_key_arn) for a CMK. Not supported on
every instance class/engine — set false where unsupported.
EOT
 type = bool
 default = true
}

variable "performance_insights_kms_key_id" {
 description = <<EOT
KMS key ID/ARN to encrypt Performance Insights data. Null (default) falls back to
kms_key_arn when set, otherwise the AWS-managed key. Only honored when
performance_insights_enabled is true.
EOT
 type = string
 default = null
}

variable "performance_insights_retention_period" {
 description = <<EOT
Days to retain Performance Insights data. 7 (default, free tier), 731 (2 years),
or a multiple of 31 (e.g. 93, 341, 589) for paid retention. Only honored when
performance_insights_enabled is true.
EOT
 type = number
 default = 7

 validation {
 condition = var.performance_insights_retention_period == 7 || var.performance_insights_retention_period == 731 || var.performance_insights_retention_period % 31 == 0
 error_message = "performance_insights_retention_period must be 7, 731, or a multiple of 31."
 }
}

variable "database_insights_mode" {
 description = <<EOT
Mode of Database Insights for the instance. One of "standard" or "advanced".
Null (default) inherits the AWS default. "advanced" requires Performance Insights
enabled with a 465-day (or longer) retention period.
EOT
 type = string
 default = null

 validation {
 condition = var.database_insights_mode == null || contains(["standard", "advanced"], coalesce(var.database_insights_mode, "standard"))
 error_message = "database_insights_mode must be standard or advanced (or null)."
 }
}

variable "monitoring_interval" {
 description = <<EOT
Interval in seconds between Enhanced Monitoring metric collection points. 0
(default) DISABLES Enhanced Monitoring. Enable with one of 1, 5, 10, 15, 30, 60.
When > 0, an IAM role trusting monitoring.rds.amazonaws.com is required — supply
monitoring_role_arn or let the module create one (create_monitoring_role).
EOT
 type = number
 default = 0

 validation {
 condition = contains([0, 1, 5, 10, 15, 30, 60], var.monitoring_interval)
 error_message = "monitoring_interval must be one of: 0, 1, 5, 10, 15, 30, 60."
 }
}

variable "monitoring_role_arn" {
 description = <<EOT
ARN of an existing IAM role that permits RDS to send Enhanced Monitoring metrics
to CloudWatch Logs (trusts monitoring.rds.amazonaws.com, with
AmazonRDSEnhancedMonitoringRole). Wire from tf_mod_aws_iam_role. Only used when
monitoring_interval > 0. When null and create_monitoring_role is true, the module
creates the role itself.
EOT
 type = string
 default = null
}

variable "create_monitoring_role" {
 description = <<EOT
Whether the module creates the Enhanced Monitoring IAM role when
monitoring_interval > 0 and no monitoring_role_arn is supplied. Default true. Set
false to require an externally-supplied monitoring_role_arn (e.g. a shared org
role) and keep this module's IAM blast radius minimal.
EOT
 type = bool
 default = true

 validation {
 condition = !(var.monitoring_interval > 0 && var.monitoring_role_arn == null && var.create_monitoring_role == false)
 error_message = "When monitoring_interval > 0 you must either supply monitoring_role_arn or keep create_monitoring_role = true (the module then creates the role)."
 }
}

variable "monitoring_role_name" {
 description = <<EOT
Name of the Enhanced Monitoring IAM role created by this module (when applicable).
Null (default) lets the provider generate a name from a "<identifier>-monitoring"
prefix. Mutually exclusive with a meaningful identifier-derived default only by
intent.
EOT
 type = string
 default = null
}

variable "enabled_cloudwatch_logs_exports" {
 description = <<EOT
Set of log types exported to CloudWatch Logs. SECURE DEFAULT: when left null, the
module exports an engine-appropriate default set:
 - mysql / mariadb: ["audit", "error", "general", "slowquery"]
 - postgres: ["postgresql", "upgrade"]
 - oracle-*: ["alert", "audit", "listener", "trace"]
 - sqlserver-*: ["agent", "error"]
 - other engines: [] (no exports)
Set an explicit list to override, or [] to disable exports entirely. Exporting a
log type the engine does not support causes the apply to fail.
EOT
 type = list(string)
 default = null
}

###############################################################################
# DB subnet group tags (the group itself is created from subnet_ids above)
###############################################################################

variable "db_subnet_group_description" {
 description = <<EOT
Description applied to the DB subnet group when this module creates it. Null
(default) uses "Managed by Terraform (tf_mod_aws_rds)".
EOT
 type = string
 default = null
}

###############################################################################
# Parameter group (child resource)
###############################################################################

variable "create_db_parameter_group" {
 description = <<EOT
Whether this module creates a DB parameter group. Default true. Set false to
reuse an existing group supplied via parameter_group_name.
EOT
 type = bool
 default = true
}

variable "parameter_group_name" {
 description = <<EOT
Name of the DB parameter group. When create_db_parameter_group is true this is
the NAME of the group the module creates (null lets the provider generate one).
When create_db_parameter_group is false this must reference an EXISTING group.
EOT
 type = string
 default = null

 validation {
 condition = var.create_db_parameter_group || var.parameter_group_name != null
 error_message = "Set parameter_group_name (an existing group) when create_db_parameter_group is false."
 }
}

variable "parameter_group_family" {
 description = <<EOT
Parameter-group family the created group belongs to, e.g. "postgres16",
"mysql8.0", "mariadb10.11", "sqlserver-se-15.0", "oracle-ee-19". Required when
create_db_parameter_group is true and must match the engine/major version.
EOT
 type = string
 default = null

 validation {
 condition = !var.create_db_parameter_group || var.parameter_group_family != null
 error_message = "parameter_group_family is required when create_db_parameter_group is true (e.g. postgres16, mysql8.0)."
 }
}

variable "parameter_group_description" {
 description = <<EOT
Description applied to the DB parameter group when this module creates it. Null
(default) uses "Managed by Terraform (tf_mod_aws_rds)".
EOT
 type = string
 default = null
}

variable "parameters" {
 description = <<EOT
Map of DB parameters to set on the created parameter group, keyed by parameter
name, each rendered as one parameter block.

 - value: the parameter value (string; numbers/booleans as strings).
 - apply_method: "immediate" or "pending-reboot" (default). STATIC parameters
 must use "pending-reboot" and require an instance reboot to
 take effect; dynamic parameters can use "immediate".

 parameters = {
 "rds.force_ssl" = { value = "1", apply_method = "immediate" }
 "log_min_duration_statement" = { value = "500" }
 }
EOT
 type = map(object({
 value = string
 apply_method = optional(string, "pending-reboot")
 }))
 default = {}

 validation {
 condition = alltrue([for k, v in var.parameters: contains(["immediate", "pending-reboot"], v.apply_method)])
 error_message = "Each parameters[*].apply_method must be immediate or pending-reboot."
 }
}

variable "parameter_group_skip_destroy" {
 description = <<EOT
Whether to retain the parameter group on destroy (skip_destroy). Default false.
Set true to preserve a shared group beyond this module's lifecycle.
EOT
 type = bool
 default = false
}

###############################################################################
# Option group (child resource — engine-dependent; PostgreSQL has none)
###############################################################################

variable "create_db_option_group" {
 description = <<EOT
Whether this module creates a DB option group. Default false — option groups
apply to MySQL, MariaDB, Oracle and SQL Server (PostgreSQL has none). Set false
and supply option_group_name to reuse an existing group, or leave both unset to
use the engine default option group.
EOT
 type = bool
 default = false
}

variable "option_group_name" {
 description = <<EOT
Name of the DB option group. When create_db_option_group is true this is the NAME
of the group the module creates (null lets the provider generate one). When
create_db_option_group is false and this is set, it references an EXISTING group;
null uses the engine default option group.
EOT
 type = string
 default = null
}

variable "option_group_engine_name" {
 description = <<EOT
Engine name for the created option group (e.g. "mysql", "sqlserver-se",
"oracle-ee"). Null (default) falls back to var.engine. Required (resolved) when
create_db_option_group is true.
EOT
 type = string
 default = null
}

variable "major_engine_version" {
 description = <<EOT
Major engine version for the created option group, e.g. "8.0" (mysql), "15.00"
(sqlserver), "19" (oracle). Required when create_db_option_group is true.
EOT
 type = string
 default = null

 validation {
 condition = !var.create_db_option_group || var.major_engine_version != null
 error_message = "major_engine_version is required when create_db_option_group is true."
 }
}

variable "option_group_description" {
 description = <<EOT
Description applied to the created option group. Null (default) uses
"Managed by Terraform (tf_mod_aws_rds)".
EOT
 type = string
 default = null
}

variable "options" {
 description = <<EOT
Map of options for the created option group, keyed by option name, each rendered
as one option block.

 - option_name: the option to enable (e.g. "SQLSERVER_AUDIT",
 "S3_INTEGRATION", "MARIADB_AUDIT_PLUGIN").
 - port: port the option uses (option-dependent).
 - version: version of the option.
 - db_security_group_memberships: EC2-Classic DB security groups (legacy).
 - vpc_security_group_memberships: VPC security group IDs the option uses.
 - settings: map of option-setting name => value.

 options = {
 s3 = { option_name = "S3_INTEGRATION", version = "1.0" }
 }
EOT
 type = map(object({
 option_name = string
 port = optional(number)
 version = optional(string)
 db_security_group_memberships = optional(list(string))
 vpc_security_group_memberships = optional(list(string))
 settings = optional(map(string), {})
 }))
 default = {}
}

variable "option_group_skip_destroy" {
 description = <<EOT
Whether to retain the option group on destroy (skip_destroy). Default false.
EOT
 type = bool
 default = false
}

###############################################################################
# Feature-role associations (child collection — for_each over map(object))
###############################################################################

variable "instance_role_associations" {
 description = <<EOT
Map of IAM feature-role associations keyed by a stable name, each rendered as one
aws_db_instance_role_association. Use to grant the instance access to other AWS
services for a named feature (e.g. S3 import/export for SQL Server / Oracle).

 - feature_name: the RDS feature the role grants (e.g. "S3_INTEGRATION",
 "SQLSERVER_BACKUP_RESTORE", "Lambda").
 - role_arn: ARN of the IAM role to associate. Wire from tf_mod_aws_iam_role.

 instance_role_associations = {
 s3 = { feature_name = "S3_INTEGRATION", role_arn = module.rds_s3_role.arn }
 }

This resource is not taggable.
EOT
 type = map(object({
 feature_name = string
 role_arn = string
 }))
 default = {}
}

###############################################################################
# Universal tail
###############################################################################

variable "tags" {
 description = <<EOT
A map of tags to assign to all taggable resources created by this module (the DB
instance, subnet group, parameter group, option group and the optional
enhanced-monitoring IAM role). These merge with provider-level default_tags;
resource tags win on key conflict. The computed tags_all output reflects the
merged set. aws_db_instance_role_association is not taggable.
EOT
 type = map(string)
 default = {}
}

variable "timeouts" {
 description = <<EOT
Optional Terraform operation timeouts for the DB instance (aws_db_instance).
Provisioning, modification and deletion of an RDS instance can take tens of
minutes.

 - create: how long to wait for the instance to become available (e.g. "40m").
 - update: how long to wait for modifications (e.g. storage scaling, upgrades).
 - delete: how long to wait for deletion (final snapshot adds time).
EOT
 type = object({
 create = optional(string)
 update = optional(string)
 delete = optional(string)
 })
 default = {}
}
