mock_provider "proxmox" {}

run "refuse_unapproved_adoption" {
  command         = plan
  expect_failures = [terraform_data.adoption_guard]
}
