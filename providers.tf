terraform {
 required_version = ">= 1.12.0"

 required_providers {
 aws = {
 source = "hashicorp/aws"
 version = ">= 6.0, < 7.0"
 }
 }
}

###############################################################################
# Region / provider wiring (read before use)
#
# This module does NOT declare a `region` variable (region model) and does
# NOT hard-code a provider. The DB instance, its subnet group, parameter group,
# option group and the optional enhanced-monitoring IAM role are all created
# with the single inherited `aws` provider, so the *caller* decides the Region
# by choosing which provider configuration to pass into the `aws` slot.
#
# Amazon RDS is a REGIONAL service: the DB subnet group's subnets, the security
# groups and any KMS CMK must all live in the SAME Region/account as this
# module. Wire `subnet_ids` from tf_mod_aws_vpc, `vpc_security_group_ids` from
# tf_mod_aws_security_group and `kms_key_arn` from tf_mod_aws_kms — all created
# against the same provider/Region as this module.
#
# module "rds" {
# source = "git::https://github.com/microsoftexpert/tf_mod_aws_rds?ref=v1.0.0"
# # inherits the default `aws` provider (whatever Region it points at)
# identifier = "core-pg"
# engine = "postgres"
# subnet_ids = module.vpc.private_subnet_ids
# vpc_security_group_ids = [module.db_sg.id]
# kms_key_arn = module.kms.arn
#...
# }
#
# Provider credentials, default_tags and assume_role all live in the caller's
# provider block — never in this module.
###############################################################################
