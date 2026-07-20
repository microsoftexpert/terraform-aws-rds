# terraform-aws-rds — SCOPE

Composite module for a secure-by-default non-Aurora Amazon RDS database instance
(MySQL, PostgreSQL, MariaDB, SQL Server, Oracle). It owns the DB instance plus
its DB subnet group, parameter group, option group, and the optional
enhanced-monitoring IAM role association, so a single module call produces an
encrypted, private, backed-up instance aligned with the Casey's (NPI / GLBA / FCA)
baseline.

- **Module type:** Composite
- **Primary resource (keystone):** `aws_db_instance.this`

## In-scope resources

The module manages **all** of the following (allow-list):

- `aws_db_instance` — keystone
- `aws_db_subnet_group` — placement across caller-supplied subnets
- `aws_db_parameter_group` — engine parameters
- `aws_db_option_group` — engine option groups (e.g. SQL Server / Oracle options)
- `aws_iam_role` — optional enhanced-monitoring role (only when monitoring enabled and no role supplied)
- `aws_db_instance_role_association` — optional feature roles (e.g. S3 import/export for SQL Server/Oracle)

## Out-of-scope resources (consumed by reference)

Referenced by `arn`/`id`, never created here:

- VPC subnets for the subnet group — `subnet_ids` (from `terraform-aws-vpc`)
- Security groups — `vpc_security_group_ids` (from `terraform-aws-security-group`)
- KMS CMK for storage / Performance Insights encryption — `kms_key_arn` (from `terraform-aws-kms`)
- Enhanced-monitoring IAM role (if caller-supplied) — `monitoring_role_arn` (from `terraform-aws-iam-role`)
- Feature role ARNs for `aws_db_instance_role_association` — by `arn` (from `terraform-aws-iam-role`)
- Master-password secret (if managed externally) — Secrets Manager (from `terraform-aws-secrets-manager`)
- CloudWatch log groups for exported logs — created implicitly by RDS

## Consumes

| Input | Type | Source module |
|---|---|---|
| `subnet_ids` | `list(string)` | `terraform-aws-vpc` |
| `vpc_security_group_ids` | `list(string)` | `terraform-aws-security-group` |
| `kms_key_arn` | `string` (KMS key ARN) | `terraform-aws-kms` |
| `monitoring_role_arn` | `string` (IAM role ARN, optional) | `terraform-aws-iam-role` |
| `instance_role_associations[*].role_arn` | `string` (IAM role ARN) | `terraform-aws-iam-role` |

## Required IAM permissions

Least-privilege actions the Terraform identity needs:

| Action | Required for |
|---|---|
| `rds:CreateDBInstance`, `rds:DeleteDBInstance`, `rds:ModifyDBInstance`, `rds:DescribeDBInstances` | Instance lifecycle |
| `rds:CreateDBSubnetGroup`, `rds:DeleteDBSubnetGroup`, `rds:ModifyDBSubnetGroup`, `rds:DescribeDBSubnetGroups` | Subnet group |
| `rds:CreateDBParameterGroup`, `rds:DeleteDBParameterGroup`, `rds:ModifyDBParameterGroup`, `rds:DescribeDBParameterGroups` | Parameter group |
| `rds:CreateOptionGroup`, `rds:DeleteOptionGroup`, `rds:ModifyOptionGroup`, `rds:DescribeOptionGroups` | Option group |
| `rds:AddTagsToResource`, `rds:RemoveTagsFromResource`, `rds:ListTagsForResource` | Tagging |
| `rds:AddRoleToDBInstance`, `rds:RemoveRoleFromDBInstance` | Feature role associations |
| `iam:CreateRole`, `iam:AttachRolePolicy`, `iam:PassRole` | Enhanced-monitoring role create/pass (`monitoring.rds.amazonaws.com`) |
| `iam:CreateServiceLinkedRole` | First-time `AWSServiceRoleForRDS` creation |
| `kms:DescribeKey`, `kms:CreateGrant` | When `kms_key_arn` (CMK) supplied for storage / PI encryption |

`iam:PassRole` is required to attach the enhanced-monitoring role and any feature roles.

## AWS Prerequisites

- **Service-linked role:** `AWSServiceRoleForRDS` is auto-created on first RDS use (`iam:CreateServiceLinkedRole`).
- **Enhanced Monitoring role:** if enabled, an IAM role trusting `monitoring.rds.amazonaws.com` with `AmazonRDSEnhancedMonitoringRole` is required; the module can create it or accept `monitoring_role_arn`.
- **Subnet group:** subnets must span at least two AZs in the target VPC.
- **CMK (optional):** for storage and Performance Insights encryption, a KMS key must exist (wire `kms_key_arn` from `terraform-aws-kms`); its key policy must allow RDS to use it.
- **Engine/version availability:** the chosen `engine`/`engine_version`/`instance_class` combination must be offered in the Region; SQL Server / Oracle may require a matching option group and license model.
- **Quotas:** default soft limit of 40 DB instances per Region (raisable).

## Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` | DB instance identifier | references, monitoring |
| `arn` | DB instance ARN — cross-resource reference type | IAM policies, Backup, Secrets Manager rotation |
| `identifier` | DB instance identifier | CLI / console references |
| `endpoint` | Connection endpoint (`host:port`) | application config, `terraform-aws-rds-proxy` |
| `address` | DNS hostname of the instance | application config |
| `port` | DB port | application config |
| `hosted_zone_id` | Route 53 hosted zone id of the endpoint | alias records |
| `resource_id` | Region-unique immutable resource id | IAM DB-auth policies |
| `master_user_secret` | Managed master-password secret ARN (when `manage_master_user_password = true`) | `terraform-aws-secrets-manager` consumers |
| `db_subnet_group_name` | Subnet group name | sibling DB modules |
| `parameter_group_name` | Parameter group name | references |
| `option_group_name` | Option group name | references |
| `tags_all` | All tags incl. provider `default_tags` | governance/audit |

> If the master password is emitted directly (not managed by RDS-managed secret), the
> output is marked **`sensitive = true`**. Prefer `manage_master_user_password = true`
> so the password lives only in Secrets Manager and is never an output.

## Provider gotchas

- **FORCE-NEW fields:** `engine`, `identifier`, `db_subnet_group_name`, `character_set_name`, `timezone` (SQL Server), and switching `kms_key_id` recreate the instance.
- **`tags` vs `tags_all`.** `var.tags` flows to each resource's `tags`; `tags_all` is the computed merge of resource tags over provider `default_tags` (resource tags win). `default_tags` is the **caller's** provider-block concern.
- **`arn` is the cross-resource reference type.**
- **`skip_final_snapshot` defaults to `false`** — a `final_snapshot_identifier` is required at destroy unless explicitly skipped.
- **`deletion_protection` defaults to `true`** — destroy fails until it is set to `false` and applied.
- **Parameter-group changes** with `apply_method = "pending-reboot"` need a reboot to take effect; some are static-only.
- **Password drift:** if `manage_master_user_password` is later toggled, RDS rotates ownership of the secret; avoid mixing the two approaches.
- **Destroy ordering:** Terraform tears the instance down before its subnet/parameter/option groups. The parameter and option groups use `create_before_destroy`, so an in-place family/parameter swap replaces cleanly.
- **Storage-autoscaling drift:** once RDS autoscales storage above `allocated_storage`, the provider ignores the divergence; only raise `allocated_storage` above the current high-water mark.
- **No `us-east-1` constraint:** RDS is fully regional — there is no global-service gotcha. The Region is set by whichever provider the caller passes into the `aws` slot.
- **CMK is FORCE-NEW:** `kms_key_id` cannot be changed in place; migrate via snapshot-restore.

## Secure-by-default decisions

| Posture | Default | Opt-out |
|---|---|---|
| Storage encryption at rest | `storage_encrypted = true` (AWS-managed key; CMK via `kms_key_arn`) | `storage_encrypted = false` (discouraged) |
| Public accessibility | `publicly_accessible = false` | `publicly_accessible = true` (documented exception) |
| Deletion protection | `deletion_protection = true` | `deletion_protection = false` |
| Final snapshot | `skip_final_snapshot = false` | `skip_final_snapshot = true` (discouraged) |
| Backups | `backup_retention_period = 7` (>0, automated backups on) | lower retention (min 1) |
| Master password | `manage_master_user_password = true` (Secrets Manager) | caller-supplied `password` (sensitive) |
| IAM database auth | `iam_database_authentication_enabled` opt-in | n/a |
| Log exports | `enabled_cloudwatch_logs_exports` set to engine-appropriate defaults | empty list |
| Performance Insights | enabled with encryption | disable via variable |
| Auto minor upgrades | `auto_minor_version_upgrade = true` | `false` |

## Design decisions

- One composite owns the instance and its three associated groups (subnet,
  parameter, option) so callers get a complete, tunable database from a single
  call rather than wiring four resources.
- The enhanced-monitoring role is created **only** when monitoring is enabled and
  no `monitoring_role_arn` is supplied, keeping the module's blast radius minimal
  and allowing a shared org role.
- Aurora is deliberately excluded — it is `aws_rds_cluster`, handled by
  `terraform-aws-rds-aurora`. This module targets non-Aurora `aws_db_instance` engines only.
- Feature-role associations (`aws_db_instance_role_association`) are optional
  `map(object)` keyed by feature name, referenced by `arn`.
