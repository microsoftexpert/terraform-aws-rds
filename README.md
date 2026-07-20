# 🟧 AWS **RDS (DB Instance)** Terraform Module

> **A secure-by-default, non-Aurora Amazon RDS database** — a deeply-typed `aws_db_instance` plus its **DB subnet group**, **parameter group**, **option group**, an optional **enhanced-monitoring IAM role**, and **feature-role associations**, all from one call. Encrypted at rest, private, deletion-protected, automated-backups-on, with the master password living only in **Secrets Manager**. Built for the AWS provider **v6.x**.

![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.12-7B42BC) ![aws](https://img.shields.io/badge/aws-6.x-FF9900) ![module](https://img.shields.io/badge/module-v1.0.0-1F6FEB) ![type](https://img.shields.io/badge/type-composite-8957E5) ![resources](https://img.shields.io/badge/resources-7-2E7D32)

---

## 🧩 Overview

This module provisions a single **non-Aurora Amazon RDS DB instance** (MySQL, MariaDB, PostgreSQL, Oracle, or SQL Server) and the satellite resources a production database needs, wired together correctly:

- 🧱 **Keystone `aws_db_instance.this`** — every storage, networking, backup, maintenance, and observability argument mirrored 1:1 from the provider schema with `optional` defaults.
- 🌐 **`aws_db_subnet_group.this`** — built from caller-supplied **private** subnets spanning ≥ 2 AZs (or reuse an existing group).
- ⚙️ **`aws_db_parameter_group.this`** — engine parameters as a typed `map(object)`, each with an `apply_method` (`immediate` / `pending-reboot`).
- 🧩 **`aws_db_option_group.this`** — engine option groups for MySQL / MariaDB / Oracle / SQL Server (PostgreSQL has none; off by default).
- 📈 **`aws_iam_role.enhanced_monitoring` (+ attachment)** — created **only** when Enhanced Monitoring is enabled and no role is supplied; trusts `monitoring.rds.amazonaws.com`.
- 🔗 **`aws_db_instance_role_association.this`** — optional feature roles (`for_each`) for S3 import/export, native backup/restore, Lambda, etc.
- 🔒 **Encrypted at rest** (AWS-managed key or a CMK), **private** (`publicly_accessible = false`), **deletion-protected**, **final-snapshot-required**, **automated backups on**, **Performance Insights on**.
- 🔑 **RDS-managed master password** in Secrets Manager by default — the password is generated and rotated by RDS and is **never** an output of this module.

> 💡 **Why it matters:** for a regulated FI handling PII/privacy-regulation data, the blast radius of an unencrypted or public database is enormous. This module makes the hardened posture the default — a reviewer reads the call and sees *secure* unless someone deliberately typed the opt-out.

---

## ❤️ Support this project

If these Terraform modules have been helpful to you or your organization, I'd appreciate your support in any of the following ways:

- ⭐ **Star this repository** to help others discover this Terraform module.
- 🤝 **Connect with me on LinkedIn:** [linkedin.com/in/microsoftexpert](https://www.linkedin.com/in/microsoftexpert)
- ☕ **Buy me a coffee:** [buymeacoffee.com/microsoftexpert](https://buymeacoffee.com/microsoftexpert)

Whether it's a star, a professional connection, or a coffee, every gesture helps keep these modules actively maintained and continually improving. Thank you for being part of the community!

---

## 🗺️ Where this fits in the family

`terraform-aws-rds` is a **consumer** of the networking, KMS, and IAM foundations, and a **producer** for Secrets Manager, RDS Proxy, Route 53, and Backup.

```mermaid
flowchart LR
 vpc[terraform-aws-vpc]
 sg[terraform-aws-security-group]
 kms[terraform-aws-kms]
 iam[terraform-aws-iam-role]
 sm[terraform-aws-secrets-manager]
 rds[terraform-aws-rds]
 proxy[terraform-aws-rds-proxy]
 r53[terraform-aws-route53-zone]
 bkp[terraform-aws-backup]

 vpc -->|subnet_ids| rds
 sg -->|vpc_security_group_ids| rds
 kms -->|kms_key_arn| rds
 iam -->|monitoring_role_arn / feature roles| rds

 rds -->|master_user_secret| sm
 rds -->|endpoint / id| proxy
 rds -->|address / hosted_zone_id| r53
 rds -->|arn| bkp

 classDef this fill:#FF9900,color:#fff,stroke:#b36b00,stroke-width:2px;
 class rds this;
```

---

## 🧬 What this module builds

One keystone plus up to five satellites, each guarded so it materializes only when relevant:

```mermaid
flowchart TB
 subgraph mod[terraform-aws-rds]
 direction TB
 inst["aws_db_instance.this<br/>(keystone)"]
 sng["aws_db_subnet_group.this<br/>(>= 2 AZs)"]
 pg["aws_db_parameter_group.this"]
 og["aws_db_option_group.this<br/>(MySQL/MariaDB/Oracle/SQL Server)"]
 mon["aws_iam_role.enhanced_monitoring<br/>(optional)"]
 monpa["aws_iam_role_policy_attachment.enhanced_monitoring<br/>(optional)"]
 fra["aws_db_instance_role_association.this<br/>(for_each, optional)"]
 end

 sng --> inst
 pg --> inst
 og --> inst
 mon --> monpa
 mon -->|monitoring_role_arn| inst
 inst --> fra

 classDef this fill:#FF9900,color:#fff,stroke:#b36b00,stroke-width:2px;
 class inst this;
```

> ⚙️ The subnet, parameter, and option groups are each created via a single-key `for_each` so a caller can flip `create_db_*_group = false` and reference an existing group by name instead. The instance always points at the resolved name (created or supplied).

---

## ✅ Provider / Versions

- **Terraform** `>= 1.12.0` (cross-variable `validation` blocks)
- **aws** `>= 6.0, < 7.0` — validated against the v6.x GA line
- No `provider {}` block inside the module — it inherits the caller's configured `aws` provider (see **Region / provider wiring** in `providers.tf`).

> ℹ️ This module targets **non-Aurora** engines only. Aurora is `aws_rds_cluster` — use **`terraform-aws-rds-aurora`**. The `engine` variable rejects any `aurora*` value at plan time.

---

## 🔑 Required IAM Permissions

The Terraform identity (profile / SSO / OIDC role) needs the following, scoped least-privilege to the resources this module manages:

| Action | Required for | Notes |
|---|---|---|
| `rds:CreateDBInstance`, `rds:ModifyDBInstance`, `rds:DeleteDBInstance`, `rds:DescribeDBInstances` | DB instance lifecycle | — |
| `rds:CreateDBSubnetGroup`, `rds:ModifyDBSubnetGroup`, `rds:DeleteDBSubnetGroup`, `rds:DescribeDBSubnetGroups` | Subnet group | Only when `create_db_subnet_group = true` |
| `rds:CreateDBParameterGroup`, `rds:ModifyDBParameterGroup`, `rds:DeleteDBParameterGroup`, `rds:DescribeDBParameterGroups` | Parameter group | Only when `create_db_parameter_group = true` |
| `rds:CreateOptionGroup`, `rds:ModifyOptionGroup`, `rds:DeleteOptionGroup`, `rds:DescribeOptionGroups` | Option group | Only when `create_db_option_group = true` |
| `rds:AddTagsToResource`, `rds:RemoveTagsFromResource`, `rds:ListTagsForResource` | Tagging | Applies to every RDS resource above |
| `rds:AddRoleToDBInstance`, `rds:RemoveRoleFromDBInstance` | Feature-role associations | Only when `instance_role_associations` is non-empty |
| `iam:CreateRole`, `iam:AttachRolePolicy`, `iam:DeleteRole`, `iam:DetachRolePolicy` | Enhanced-monitoring role create/destroy | Only when the module creates the role |
| `iam:PassRole` | Pass the monitoring role and any feature roles to RDS | Scope to `monitoring.rds.amazonaws.com` / the feature role ARNs |
| `iam:CreateServiceLinkedRole` | First-time `AWSServiceRoleForRDS` creation | One-time per account; harmless if it already exists |
| `kms:DescribeKey`, `kms:CreateGrant` | CMK-encrypted storage / Performance Insights / managed secret | Only when a customer-managed `kms_key_arn` is supplied; the **key policy** must also allow RDS |
| `secretsmanager:CreateSecret`, `secretsmanager:RotateSecret`, `secretsmanager:DescribeSecret` | RDS-managed master password | RDS performs these on your behalf; the identity needs them when `manage_master_user_password = true` |

> ℹ️ `iam:PassRole` is the permission most often missing — it is required to attach the enhanced-monitoring role and any feature roles. The module creates the monitoring role **only** when monitoring is enabled and no `monitoring_role_arn` is supplied.

---

## 📋 AWS Prerequisites

- **Service-linked role** — `AWSServiceRoleForRDS` is auto-created on first RDS use in the account (`iam:CreateServiceLinkedRole`).
- **Enhanced-monitoring role** — when `monitoring_interval > 0`, an IAM role trusting `monitoring.rds.amazonaws.com` with the AWS-managed `AmazonRDSEnhancedMonitoringRole` policy is required. The module creates it by default, or accepts a shared `monitoring_role_arn`.
- **Subnet group** — `subnet_ids` must reference subnets spanning **at least two Availability Zones** in the target VPC. Use **private** subnets for the secure baseline.
- **CMK (optional)** — for customer-managed encryption of storage, Performance Insights, and the managed master secret, a KMS key must already exist (wire `kms_key_arn` from `terraform-aws-kms`) and its **key policy must allow RDS** to use it (`kms:DescribeKey`, `kms:CreateGrant`).
- **Engine / version / class availability** — the `engine` + `engine_version` + `instance_class` combination must be offered in the target Region. SQL Server / Oracle may require a matching option group, `license_model`, and `major_engine_version`.
- **Quotas** — default soft limit of **40 DB instances per Region** (raisable via Service Quotas).
- **No `us-east-1` constraint** — RDS is a regional service with no global-resource gotcha. The Region is whatever provider the caller passes into the `aws` slot.

---

## 📁 Module Structure

```
.
├── providers.tf # Terraform & aws version pins; region/provider wiring notes (no provider{} block)
├── variables.tf # Deeply-typed inputs, optional defaults, validation{} (enums + cross-field rules)
├── main.tf # aws_db_instance.this + subnet/parameter/option groups, monitoring role, feature roles
├── outputs.tf # id, arn, identifier, endpoint, address, port, secret ARN, group names/ARNs, tags_all
├── SCOPE.md # In-scope/out-of-scope, consumes/emits, IAM, prerequisites, gotchas, secure defaults
└── README.md
```

---

## ⚙️ Quick Start

Smallest working call for a private, encrypted PostgreSQL instance, wiring upstream modules:

```hcl
module "rds" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-rds?ref=v1.0.0"

  identifier     = "core-pg"
  engine         = "postgres"
  engine_version = "16.4"
  instance_class = "db.m6i.large"

  allocated_storage      = 100
  username               = "dbadmin"                     # password is RDS-managed in Secrets Manager (default)
  subnet_ids             = module.vpc.private_subnet_ids # >= 2 AZs
  vpc_security_group_ids = [module.db_sg.id]
  kms_key_arn            = module.kms.arn # CMK for storage + PI + managed secret

  parameter_group_family    = "postgres16"
  final_snapshot_identifier = "core-pg-final"

  tags = {
    Environment = "prod"
    DataClass   = "PII"
  }
}
```

> ⚠️ Always pin the source with `?ref=v1.0.0` — never a branch.

---

## 🔌 Cross-Module Contract

**Consumes** (referenced by `arn` / `id`, never created here):

| Input | Type | Source module |
|---|---|---|
| `subnet_ids` | `list(string)` | `terraform-aws-vpc` |
| `vpc_security_group_ids` | `list(string)` | `terraform-aws-security-group` |
| `kms_key_arn` | `string` (KMS key ARN) | `terraform-aws-kms` |
| `monitoring_role_arn` | `string` (IAM role ARN, optional) | `terraform-aws-iam-role` |
| `instance_role_associations[*].role_arn` | `string` (IAM role ARN) | `terraform-aws-iam-role` |

**Emits** (primary outputs `id` + `arn`):

| Output | Description | Consumed by |
|---|---|---|
| `id` | DB instance id (identifier) | references, monitoring |
| `arn` | DB instance ARN — cross-resource reference type | `terraform-aws-iam-policy`, `terraform-aws-backup`, Secrets Manager rotation |
| `identifier` | DB instance identifier | CLI / console references |
| `endpoint` | Connection endpoint (`host:port`) | application config, `terraform-aws-rds-proxy` |
| `address` | DNS hostname (no port) | Route 53 alias target (`terraform-aws-route53-zone`) |
| `port` | DB port | application config, security-group rules |
| `hosted_zone_id` | Canonical Route 53 zone id of the endpoint | alias records |
| `resource_id` | Region-unique immutable id (`db-…`) | IAM DB-auth policies (`rds-db:connect`) |
| `master_user_secret_arn` / `master_user_secret` | RDS-managed master secret (ARN / object) | `terraform-aws-secrets-manager` consumers, `terraform-aws-rds-proxy` |
| `db_subnet_group_name` / `db_subnet_group_arn` | Subnet group (name / ARN) | sibling DB modules |
| `parameter_group_name` / `parameter_group_arn` | Parameter group | references |
| `option_group_name` / `option_group_arn` | Option group | references |
| `monitoring_role_arn` | Enhanced-monitoring role in use | audit |
| `engine` / `engine_version_actual` / `status` | Engine metadata | drift checks, monitoring |
| `tags_all` | All tags incl. provider `default_tags` | governance / audit |

---

## 📚 Example Library

<details>
<summary><strong>1 · Minimal PostgreSQL (secure defaults)</strong></summary>

```hcl
module "rds" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-rds?ref=v1.0.0"

  identifier             = "app-pg"
  engine                 = "postgres"
  engine_version         = "16.4"
  instance_class         = "db.t3.medium"
  allocated_storage      = 50
  username               = "dbadmin"
  subnet_ids             = module.vpc.private_subnet_ids
  vpc_security_group_ids = [module.db_sg.id]

  parameter_group_family    = "postgres16"
  final_snapshot_identifier = "app-pg-final"
}
```
Encrypted (AWS-managed key), private, deletion-protected, backups on, PI on, password in Secrets Manager.
</details>

<details>
<summary><strong>2 · Customer-managed KMS (CMK) everywhere</strong></summary>

```hcl
module "rds" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-rds?ref=v1.0.0"

  identifier        = "core-pg"
  engine            = "postgres"
  instance_class    = "db.r6g.large"
  allocated_storage = 200
  username          = "dbadmin"

  storage_encrypted             = true
  kms_key_arn                   = module.kms.arn # storage at rest
  master_user_secret_kms_key_id = module.kms.arn # managed-secret encryption
  # performance_insights falls back to kms_key_arn automatically

  subnet_ids                = module.vpc.private_subnet_ids
  vpc_security_group_ids    = [module.db_sg.id]
  parameter_group_family    = "postgres16"
  final_snapshot_identifier = "core-pg-final"
}
```
The CMK's key policy must allow RDS (`kms:DescribeKey`, `kms:CreateGrant`).
</details>

<details>
<summary><strong>3 · Tags merging with provider <code>default_tags</code></strong></summary>

```hcl
# Caller's provider block sets org-wide defaults:
provider "aws" {
  default_tags {
    tags = { Owner = "platform", CostCenter = "1234" }
  }
}

module "rds" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-rds?ref=v1.0.0"
  #...
  tags = {
    Environment = "prod"
    DataClass   = "PII"
    CostCenter  = "9999" # resource tag WINS over default_tags on key conflict
  }
}
# tags_all = { Owner, CostCenter=9999, Environment, DataClass }
```
</details>

<details>
<summary><strong>4 · Multi-AZ production MySQL with storage autoscaling</strong></summary>

```hcl
module "rds" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-rds?ref=v1.0.0"

  identifier            = "orders-mysql"
  engine                = "mysql"
  engine_version        = "8.0.39"
  instance_class        = "db.m6i.xlarge"
  multi_az              = true
  allocated_storage     = 100
  max_allocated_storage = 1000 # storage autoscaling up to 1 TiB
  storage_type          = "gp3"
  username              = "admin"
  db_name               = "orders"

  subnet_ids             = module.vpc.private_subnet_ids
  vpc_security_group_ids = [module.db_sg.id]
  kms_key_arn            = module.kms.arn

  parameter_group_family    = "mysql8.0"
  final_snapshot_identifier = "orders-mysql-final"
}
```
</details>

<details>
<summary><strong>5 · Custom parameter group (force SSL, slow-query logging)</strong></summary>

```hcl
module "rds" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-rds?ref=v1.0.0"

  identifier             = "pci-pg"
  engine                 = "postgres"
  instance_class         = "db.m6i.large"
  allocated_storage      = 100
  username               = "dbadmin"
  subnet_ids             = module.vpc.private_subnet_ids
  vpc_security_group_ids = [module.db_sg.id]

  parameter_group_family = "postgres16"
  parameters = {
    "rds.force_ssl"              = { value = "1", apply_method = "immediate" }
    "log_min_duration_statement" = { value = "500" } # pending-reboot (default)
    "log_connections"            = { value = "1", apply_method = "immediate" }
  }
  final_snapshot_identifier = "pci-pg-final"
}
```
Static parameters require `apply_method = "pending-reboot"` and an instance reboot to take effect.
</details>

<details>
<summary><strong>6 · Enhanced Monitoring — module creates the role</strong></summary>

```hcl
module "rds" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-rds?ref=v1.0.0"

  identifier          = "mon-pg"
  engine              = "postgres"
  instance_class      = "db.m6i.large"
  allocated_storage   = 100
  username            = "dbadmin"
  monitoring_interval = 30 # seconds; > 0 enables Enhanced Monitoring
  # create_monitoring_role defaults to true -> module creates the IAM role

  subnet_ids                = module.vpc.private_subnet_ids
  vpc_security_group_ids    = [module.db_sg.id]
  parameter_group_family    = "postgres16"
  final_snapshot_identifier = "mon-pg-final"
}
```
</details>

<details>
<summary><strong>7 · Enhanced Monitoring — supply a shared org role</strong></summary>

```hcl
module "rds" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-rds?ref=v1.0.0"

  identifier             = "mon2-pg"
  engine                 = "postgres"
  instance_class         = "db.m6i.large"
  allocated_storage      = 100
  username               = "dbadmin"
  monitoring_interval    = 60
  create_monitoring_role = false
  monitoring_role_arn    = module.rds_monitoring_role.arn # from terraform-aws-iam-role

  subnet_ids                = module.vpc.private_subnet_ids
  vpc_security_group_ids    = [module.db_sg.id]
  parameter_group_family    = "postgres16"
  final_snapshot_identifier = "mon2-pg-final"
}
```
Keeps this module's IAM blast radius minimal.
</details>

<details>
<summary><strong>8 · SQL Server with an option group + feature role (S3 / native backup)</strong></summary>

```hcl
module "rds" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-rds?ref=v1.0.0"

  identifier        = "reporting-mssql"
  engine            = "sqlserver-se"
  engine_version    = "15.00.4365.2.v1"
  instance_class    = "db.m6i.xlarge"
  allocated_storage = 200
  username          = "admin"
  license_model     = "license-included"
  timezone          = "UTC" # FORCE-NEW (SQL Server)

  subnet_ids             = module.vpc.private_subnet_ids
  vpc_security_group_ids = [module.db_sg.id]
  kms_key_arn            = module.kms.arn

  parameter_group_family = "sqlserver-se-15.0"

  create_db_option_group   = true
  option_group_engine_name = "sqlserver-se"
  major_engine_version     = "15.00"
  options = {
    backup_restore = {
      option_name = "SQLSERVER_BACKUP_RESTORE"
      settings    = { IAM_ROLE_ARN = module.mssql_backup_role.arn }
    }
  }

  instance_role_associations = {
    s3backup = { feature_name = "SQLSERVER_BACKUP_RESTORE", role_arn = module.mssql_backup_role.arn }
  }

  final_snapshot_identifier = "reporting-mssql-final"
}
```
</details>

<details>
<summary><strong>9 · IAM database authentication (PostgreSQL/MySQL)</strong></summary>

```hcl
module "rds" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-rds?ref=v1.0.0"

  identifier                          = "iamauth-pg"
  engine                              = "postgres"
  instance_class                      = "db.m6i.large"
  allocated_storage                   = 50
  username                            = "dbadmin"
  iam_database_authentication_enabled = true

  subnet_ids                = module.vpc.private_subnet_ids
  vpc_security_group_ids    = [module.db_sg.id]
  parameter_group_family    = "postgres16"
  final_snapshot_identifier = "iamauth-pg-final"
}

# Wire module.rds.resource_id into an IAM policy granting rds-db:connect.
```
</details>

<details>
<summary><strong>10 · Restore from a snapshot</strong></summary>

```hcl
module "rds" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-rds?ref=v1.0.0"

  identifier          = "restored-pg"
  engine              = "postgres"
  instance_class      = "db.m6i.large"
  snapshot_identifier = "arn:aws:rds:us-east-1:111122223333:snapshot:core-pg-2026-06-01"
  # engine/storage are inherited from the snapshot; omit username/allocated_storage

  subnet_ids                = module.vpc.private_subnet_ids
  vpc_security_group_ids    = [module.db_sg.id]
  parameter_group_family    = "postgres16"
  final_snapshot_identifier = "restored-pg-final"
}
```
</details>

<details>
<summary><strong>11 · Cross-region / cross-instance read replica</strong></summary>

```hcl
module "rds_replica" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-rds?ref=v1.0.0"

  identifier          = "core-pg-replica"
  engine              = "postgres"
  instance_class      = "db.m6i.large"
  replicate_source_db = module.rds.arn # username/password/backups inherited from source

  # A replica does not take a final snapshot:
  skip_final_snapshot = true

  vpc_security_group_ids = [module.db_sg.id]
}
```
</details>

<details>
<summary><strong>12 · Reuse existing subnet & parameter groups (org-managed)</strong></summary>

```hcl
module "rds" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-rds?ref=v1.0.0"

  identifier        = "shared-pg"
  engine            = "postgres"
  instance_class    = "db.m6i.large"
  allocated_storage = 100
  username          = "dbadmin"

  create_db_subnet_group    = false
  db_subnet_group_name      = "org-shared-db-subnets"
  create_db_parameter_group = false
  parameter_group_name      = "org-postgres16-hardened"

  vpc_security_group_ids    = [module.db_sg.id]
  final_snapshot_identifier = "shared-pg-final"
}
```
</details>

<details>
<summary><strong>13 · Secure-by-default opt-out (throwaway dev DB) — discouraged</strong></summary>

```hcl
module "rds" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-rds?ref=v1.0.0"

  identifier        = "scratch-pg"
  engine            = "postgres"
  instance_class    = "db.t3.micro"
  allocated_storage = 20
  username          = "dbadmin"

  # ⚠️ Each line below RELAXES a hardened default — document the exception:
  deletion_protection          = false # allow destroy without a two-step apply
  skip_final_snapshot          = true  # no final snapshot at destroy
  backup_retention_period      = 1     # minimal backups (0 would disable them entirely)
  performance_insights_enabled = false
  # storage_encrypted stays true — never disable encryption for PII data.

  subnet_ids             = module.vpc.private_subnet_ids
  vpc_security_group_ids = [module.db_sg.id]
  parameter_group_family = "postgres16"
}
```
</details>

<details>
<summary><strong>14 · Caller-supplied password (discouraged — plaintext in state)</strong></summary>

```hcl
module "rds" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-rds?ref=v1.0.0"

  identifier                  = "legacy-pg"
  engine                      = "postgres"
  instance_class              = "db.m6i.large"
  allocated_storage           = 50
  username                    = "dbadmin"
  manage_master_user_password = false
  password                    = var.db_password # ⚠️ stored in state; prefer the managed secret

  subnet_ids                = module.vpc.private_subnet_ids
  vpc_security_group_ids    = [module.db_sg.id]
  parameter_group_family    = "postgres16"
  final_snapshot_identifier = "legacy-pg-final"
}
```
</details>

<details>
<summary><strong>15 · End-to-end composition (VPC → SG → KMS → RDS → Proxy → Route 53) — finale</strong></summary>

```hcl
module "vpc" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-vpc?ref=v1.0.0"
  name   = "data-vpc"
  #... subnets across >= 2 AZs
}

module "kms" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-kms?ref=v1.0.0"
  alias  = "alias/rds-core"
}

module "db_sg" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-security-group?ref=v1.0.0"
  name   = "core-db-sg"
  vpc_id = module.vpc.id
  ingress_rules = {
    pg = { from_port = 5432, to_port = 5432, protocol = "tcp", source_security_group_id = module.app_sg.id }
  }
}

module "rds" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-rds?ref=v1.0.0"

  identifier             = "core-pg"
  engine                 = "postgres"
  engine_version         = "16.4"
  instance_class         = "db.r6g.large"
  multi_az               = true
  allocated_storage      = 200
  username               = "dbadmin"
  subnet_ids             = module.vpc.private_subnet_ids
  vpc_security_group_ids = [module.db_sg.id]
  kms_key_arn            = module.kms.arn

  parameter_group_family    = "postgres16"
  final_snapshot_identifier = "core-pg-final"

  tags = { Environment = "prod", DataClass = "PII" }
}

module "rds_proxy" {
  source                 = "git::https://github.com/microsoftexpert/terraform-aws-rds-proxy?ref=v1.0.0"
  name                   = "core-pg-proxy"
  engine_family          = "POSTGRESQL"
  db_instance_identifier = module.rds.id
  vpc_subnet_ids         = module.vpc.private_subnet_ids
  vpc_security_group_ids = [module.db_sg.id]
  auth                   = [{ secret_arn = module.rds.master_user_secret_arn, iam_auth = "REQUIRED" }]
}

module "db_dns" {
  source  = "git::https://github.com/microsoftexpert/terraform-aws-route53-zone?ref=v1.0.0"
  zone_id = module.private_zone.id
  records = {
    db = { name = "db.internal", type = "CNAME", records = [module.rds.address] }
  }
}
```
</details>

---

## 📥 Inputs

> ℹ️ High-level groupings:

- **Identity** — `identifier`, `identifier_prefix` (mutually exclusive, FORCE-NEW).
- **Engine** — `engine`, `engine_version`, `engine_lifecycle_support`, `instance_class`, `license_model`.
- **Storage / encryption** — `allocated_storage`, `max_allocated_storage`, `storage_type`, `iops`, `storage_throughput`, **`storage_encrypted` (default true)**, `kms_key_arn`.
- **Master credentials** — `username`, **`manage_master_user_password` (default true)**, `password` (sensitive), `master_user_secret_kms_key_id`, `iam_database_authentication_enabled`.
- **Database / catalog** — `db_name`, `port`, `character_set_name`, `nchar_character_set_name`, `timezone`.
- **Networking** — `subnet_ids`, `create_db_subnet_group`, `db_subnet_group_name`, `vpc_security_group_ids`, `availability_zone`, `multi_az`, **`publicly_accessible` (default false)**, `network_type`, `ca_cert_identifier`.
- **Backups / recovery** — **`backup_retention_period` (default 7)**, `backup_window`, `copy_tags_to_snapshot`, `delete_automated_backups`, **`deletion_protection` (default true)**, **`skip_final_snapshot` (default false)**, `final_snapshot_identifier`, `snapshot_identifier`, `replicate_source_db`.
- **Maintenance** — `auto_minor_version_upgrade` (default true), `allow_major_version_upgrade`, `apply_immediately`, `maintenance_window`, `blue_green_update`.
- **Monitoring / insights** — **`performance_insights_enabled` (default true)**, `performance_insights_kms_key_id`, `performance_insights_retention_period`, `database_insights_mode`, `monitoring_interval`, `monitoring_role_arn`, `create_monitoring_role`, `monitoring_role_name`, `enabled_cloudwatch_logs_exports` (engine-default when null).
- **Parameter group** — `create_db_parameter_group`, `parameter_group_name`, `parameter_group_family`, `parameter_group_description`, `parameters`, `parameter_group_skip_destroy`.
- **Option group** — `create_db_option_group`, `option_group_name`, `option_group_engine_name`, `major_engine_version`, `option_group_description`, `options`, `option_group_skip_destroy`.
- **Feature roles** — `instance_role_associations`.
- **Universal tail** — `tags`, `timeouts`.

---

## 🧾 Outputs

- **`id`** — DB instance id (identifier).
- **`arn`** — DB instance ARN (cross-resource reference type).
- **`identifier`**, **`endpoint`**, **`address`**, **`port`**, **`hosted_zone_id`**, **`resource_id`** — connection / reference attributes.
- **`master_user_secret_arn`** / **`master_user_secret`** — RDS-managed secret (ARN / full object); `null` unless `manage_master_user_password = true` (`try(..., null)`). The module **never** emits the password itself.
- **`db_subnet_group_name`** / **`db_subnet_group_arn`**, **`parameter_group_name`** / **`parameter_group_arn`**, **`option_group_name`** / **`option_group_arn`** — the `*_arn` outputs are `null` when an existing group is reused (`try(..., null)`).
- **`monitoring_role_arn`** — `null` when monitoring is disabled.
- **`engine`**, **`engine_version_actual`**, **`status`** — engine metadata.
- **`tags_all`** — all tags including provider `default_tags`.

> ℹ️ This module emits **no `sensitive` outputs** in its default posture — the master password lives only in Secrets Manager. If you opt into a caller-supplied `password`, that value lives in state but is still never surfaced as an output.

---

## 🧠 Architecture Notes

- **ARN format** — `arn:aws:rds:<region>:<account-id>:db:<identifier>`. The `id` output is the **identifier**, not the ARN. The `resource_id` (`db-XXXX…`) is region-unique and immutable — use it in IAM DB-auth policies (`rds-db:connect`), since it survives a rename.
- **FORCE-NEW (replacement) fields** — `engine`, `identifier`/`identifier_prefix`, `db_subnet_group_name`, `character_set_name`, `nchar_character_set_name`, `timezone`, `snapshot_identifier`, `replicate_source_db`, and **switching `kms_key_id`** (you cannot change the CMK on an existing instance in place) all recreate the instance and its endpoint DNS.
- **`tags` ↔ `tags_all` ↔ `default_tags`** — `var.tags` flows to every taggable resource's `tags`. `tags_all` is the computed union of resource tags over the provider's `default_tags`; **resource tags win on key conflict**. `default_tags` is the caller's provider-block concern — never set inside this module. `aws_db_instance_role_association` is **not taggable**.
- **Eventual consistency** — a freshly-created instance can take tens of minutes to reach `available`; storage autoscaling, modifications, and final snapshots add time (tune `timeouts`). Feature-role associations are created after the instance is available.
- **Destroy ordering** — Terraform tears the instance down before its subnet/parameter/option groups; the parameter and option groups use `create_before_destroy` so an in-place family/parameter swap replaces cleanly. `deletion_protection = true` blocks destroy until flipped to `false` and applied first; `skip_final_snapshot = false` requires a `final_snapshot_identifier` at destroy.
- **Storage autoscaling drift** — once RDS autoscales storage above `allocated_storage`, the provider ignores the divergence between your configured value and the actual allocation; raise `allocated_storage` only above the current high-water mark.
- **No `us-east-1` global-resource constraint** — RDS is fully regional; the Region is whatever provider configuration the caller passes into the `aws` slot.

---

## 🧱 Design Principles

Every hardened default and the variable that relaxes it:

| Hardened default | Variable | Opt-out |
|---|---|---|
| Storage encrypted at rest (`true`) | `storage_encrypted` | `false` (discouraged — never for PII) |
| Private (no public IP) | `publicly_accessible` | `true` (documented exception; needs public subnets + permissive SG) |
| Deletion protection on (`true`) | `deletion_protection` | `false` |
| Final snapshot required (`skip_final_snapshot = false`) | `skip_final_snapshot` | `true` (discouraged) |
| Automated backups on (`backup_retention_period = 7`) | `backup_retention_period` | lower (min 1; `0` disables backups entirely) |
| Automated backups retained after delete | `delete_automated_backups` | `true` |
| Master password in Secrets Manager (`manage_master_user_password = true`) | `manage_master_user_password` + `password` | caller-supplied `password` (sensitive, plaintext in state) |
| Performance Insights on (encrypted) | `performance_insights_enabled` | `false` |
| Engine-appropriate CloudWatch log exports | `enabled_cloudwatch_logs_exports` | `[]` (disables all exports) |
| Auto minor-version upgrades on (`true`) | `auto_minor_version_upgrade` | `false` |
| Major-version upgrades blocked | `allow_major_version_upgrade` | `true` (deliberate) |
| Snapshot tags carried (`copy_tags_to_snapshot = true`) | `copy_tags_to_snapshot` | `false` |

Other principles: single keystone (`aws_db_instance.this`) with role-named satellites; child groups via single-key `for_each` so they can be created or referenced; `map(object)` (never `count`) for parameters, options, and feature roles; Aurora explicitly excluded (use `terraform-aws-rds-aurora`); enhanced-monitoring role created only when needed.

---

## 🚀 Runbook

```bash
terraform init -backend=false
terraform validate
terraform fmt -check
terraform plan # requires valid AWS credentials (profile / SSO / OIDC) + a region
terraform apply
terraform output
```

> ⚠️ Pin the source with `?ref=v1.0.0` — never a branch. `plan`/`apply` require valid AWS credentials and a configured Region (the module declares no `region` variable; the caller's provider sets it).

---

## 🧪 Testing

- `terraform init -backend=false` && `terraform validate` — zero errors.
- `terraform fmt -check` — clean.
- Plan against a sandbox account/Region: confirm `storage_encrypted = true`, `publicly_accessible = false`, `deletion_protection = true`, and that `master_user_secret_arn` is populated (not a password).
- Negative tests the validations enforce: `identifier` + `identifier_prefix` together; an `aurora*` engine; fewer than two `subnet_ids` with `create_db_subnet_group = true`; `monitoring_interval > 0` with `create_monitoring_role = false` and no `monitoring_role_arn`; `skip_final_snapshot = false` with no `final_snapshot_identifier`.

---

## 💬 Example Output

```text
arn = "arn:aws:rds:us-east-1:111122223333:db:core-pg"
id = "core-pg"
endpoint = "core-pg.abc123xyz.us-east-1.rds.amazonaws.com:5432"
address = "core-pg.abc123xyz.us-east-1.rds.amazonaws.com"
port = 5432
resource_id = "db-ABCDEFGH1234567890"
master_user_secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:rds!db-...-AbCdEf"
status = "available"
tags_all = { Environment = "prod", DataClass = "PII", Owner = "platform" }
```

---

## 🔍 Troubleshooting

- **Tag drift after adding `default_tags`** — keys present in both `default_tags` and `var.tags` resolve to the resource value; if a plan shows churn, reconcile the overlapping keys rather than removing them from one side.
- **`InvalidParameterValue: SourceRegion is required` / credential-chain failures** — the provider found no usable credentials or Region. Set `AWS_PROFILE`/SSO locally, or configure the OIDC role in CI; the module never carries credentials.
- **`DBSubnetGroupDoesNotCoverEnoughAZs`** — `subnet_ids` span fewer than two AZs; supply private subnets from at least two zones.
- **`AccessDenied` on `iam:PassRole`** — the Terraform identity lacks `iam:PassRole` for the monitoring/feature role. Add it (scoped to the role ARN / `monitoring.rds.amazonaws.com`).
- **`KMSKeyNotAccessibleFault`** — the supplied `kms_key_arn` key policy does not allow RDS. Grant `kms:DescribeKey` + `kms:CreateGrant` to the RDS service principal in the key policy.
- **Destroy fails / hangs** — `deletion_protection = true` (flip to `false` and apply first), or `skip_final_snapshot = false` with no `final_snapshot_identifier`. A `final_snapshot_identifier` colliding with an existing snapshot name also fails.
- **Parameter change has no effect** — a static parameter needs `apply_method = "pending-reboot"` **and** an instance reboot; `apply_immediately = false` defers dynamic changes to the maintenance window.
- **Cannot change the CMK in place** — switching `kms_key_arn` is FORCE-NEW; plan a snapshot-restore migration instead.

---

## 🔗 Related Docs

- Terraform Registry — `aws_db_instance`, `aws_db_subnet_group`, `aws_db_parameter_group`, `aws_db_option_group`, `aws_db_instance_role_association` resources.
- AWS Documentation — *Amazon RDS User Guide* (encryption, Multi-AZ, Enhanced Monitoring, Performance Insights, RDS-managed master passwords, IAM database authentication).
- Sibling modules — `terraform-aws-vpc`, `terraform-aws-security-group`, `terraform-aws-kms`, `terraform-aws-iam-role`, `terraform-aws-secrets-manager`, `terraform-aws-rds-proxy`, `terraform-aws-rds-aurora`, `terraform-aws-route53-zone`, `terraform-aws-backup`.

---

> 🧡 *"Infrastructure as Code should be standardized, consistent, and secure."*
