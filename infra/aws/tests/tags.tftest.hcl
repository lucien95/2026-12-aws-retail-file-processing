# Runs with a mock provider: no credentials, no API calls.
mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = { names = ["us-east-2a", "us-east-2b"] }
  }
  mock_resource "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-2:111111111111:key/22222222-2222-4222-8222-222222222222" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111111111111:role/lab/mock-role" }
  }
  mock_resource "aws_vpc_endpoint" {
    defaults = { prefix_list_id = "pl-12345678" }
  }
  mock_resource "aws_lambda_code_signing_config" {
    defaults = { arn = "arn:aws:lambda:us-east-2:111111111111:code-signing-config:csc-123456789" }
  }
}
mock_provider "aws" {
  alias = "replica"
  mock_resource "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111111111111:key/33333333-3333-4333-8333-333333333333" }
  }
  mock_resource "aws_s3_bucket" {
    defaults = { arn = "arn:aws:s3:::mock-replica-bucket", id = "mock-replica-bucket" }
  }
}

variables {
  aws_account_id = "111111111111"
  aws_region     = "us-east-2"
  signed_release = {
    bucket              = "lab-retail-artifact-111111111111-us-east-2"
    key                 = "signed/handler.zip"
    version             = "fictional-version"
    signing_profile_arn = "arn:aws:signer:us-east-2:111111111111:/signing-profiles/mock/fictional"
  }
}

run "every_resource_is_tagged_lab_owner_ttl" {
  command = plan

  assert {
    condition     = join(",", sort(keys(output.common_tags))) == "lab,owner,ttl"
    error_message = "default_tags must be exactly lab, owner and ttl."
  }
  assert {
    condition     = output.common_tags.owner == "lucien"
    error_message = "owner tag must be lucien."
  }
  assert {
    condition     = can(regex("^\\d{4}-\\d{2}-\\d{2}$", output.common_tags.ttl))
    error_message = "ttl tag must be a YYYY-MM-DD date."
  }
  assert {
    condition     = jsondecode(aws_resourcegroups_group.lab.resource_query[0].query).TagFilters[0].Values[0] == output.common_tags.lab
    error_message = "The resource group must select this lab's tag."
  }

  assert {
    condition     = can(regex("^[a-zA-Z0-9_. -]*$", aws_resourcegroups_group.lab.description))
    error_message = "Resource Groups description must contain only AWS-supported characters."
  }

}

run "a_non_sandbox_account_id_is_rejected" {
  command = plan

  variables {
    aws_account_id = "not-an-account"
  }

  expect_failures = [var.aws_account_id]
}
