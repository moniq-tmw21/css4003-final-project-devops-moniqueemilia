terraform {
  required_version = ">= 1.6.0"
  required_providers {
    aws = {
      source = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}
provider "aws" {
  region = "us-east-1"
  default_tags {
    tags = { Project = local.prefix, Course = "CSS4003" }
  }
}
variable "lab_confirmed" {
  type = bool
  default = false
  description = "Set only after verifying AWS Academy credits and identity."
  validation {
    condition = var.lab_confirmed
    error_message = "Confirm the academic Learner Lab before provisioning."
  }
}
locals {
  prefix = "dv-tumewu-moniqueemil-7242"
  cidr = "10.160.0.0/16"
  names = toset(["files", "backups"])
}
data "aws_caller_identity" "current" {}
data "aws_availability_zones" "available" { state = "available" }
data "aws_ami" "ubuntu" {
  most_recent = true
  owners = ["099720109477"]
  filter {
    name = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
  filter {
    name = "architecture"
    values = ["x86_64"]
  }
}
resource "aws_vpc" "main" {
  cidr_block = local.cidr
  enable_dns_hostnames = true
  enable_dns_support = true
  tags = { Name = "${local.prefix}-vpc" }
}
resource "aws_subnet" "public" {
  vpc_id = aws_vpc.main.id
  cidr_block = "10.160.0.0/24"
  availability_zone = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = false
  tags = { Name = "${local.prefix}-public" }
}
resource "aws_subnet" "private" {
  vpc_id = aws_vpc.main.id
  cidr_block = "10.160.10.0/24"
  availability_zone = data.aws_availability_zones.available.names[0]
  tags = { Name = "${local.prefix}-private" }
}
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id
  tags = { Name = "${local.prefix}-igw" }
}
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id
  tags = { Name = "${local.prefix}-public-rt" }
}
resource "aws_route" "internet" {
  route_table_id = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id = aws_internet_gateway.main.id
}
resource "aws_route_table_association" "public" {
  subnet_id = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id
  tags = { Name = "${local.prefix}-private-rt" }
}
resource "aws_route_table_association" "private" {
  subnet_id = aws_subnet.private.id
  route_table_id = aws_route_table.private.id
}
resource "aws_security_group" "edge" {
  name = "${local.prefix}-edge"
  vpc_id = aws_vpc.main.id
  description = "Internet HTTP and private subnet egress forwarding; no SSH"
  ingress {
    from_port = 80
    to_port = 80
    protocol = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  ingress {
    from_port = 0
    to_port = 0
    protocol = "-1"
    cidr_blocks = [aws_subnet.private.cidr_block]
  }
  # Egress to private cluster services and dynamic package/registry/AWS HTTPS endpoints.
  egress {
    from_port = 0
    to_port = 0
    protocol = "-1"
    cidr_blocks = [local.cidr]
  }
  egress {
    from_port = 80
    to_port = 80
    protocol = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    from_port = 443
    to_port = 443
    protocol = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
}
resource "aws_security_group" "nodes" {
  name = "${local.prefix}-nodes"
  vpc_id = aws_vpc.main.id
  description = "k3s internal communications and ingress from edge only"
  ingress {
    from_port = 0
    to_port = 0
    protocol = "-1"
    self = true
  }
  ingress {
    from_port = 80
    to_port = 80
    protocol = "tcp"
    security_groups = [aws_security_group.edge.id]
  }
  # Egress to private cluster services and dynamic package/registry/AWS HTTPS endpoints.
  egress {
    from_port = 0
    to_port = 0
    protocol = "-1"
    cidr_blocks = [local.cidr]
  }
  egress {
    from_port = 80
    to_port = 80
    protocol = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    from_port = 443
    to_port = 443
    protocol = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
}
resource "aws_instance" "edge" {
  ami = data.aws_ami.ubuntu.id
  instance_type = "t3.micro"
  subnet_id = aws_subnet.public.id
  private_ip = "10.160.0.10"
  associate_public_ip_address = true
  source_dest_check = false
  vpc_security_group_ids = [aws_security_group.edge.id]
  iam_instance_profile = "LabInstanceProfile"
  user_data = file("${path.module}/edge.sh")
  metadata_options {
    http_tokens = "required"
    http_put_response_hop_limit = 1
  }
  root_block_device {
    encrypted = true
    volume_type = "gp3"
    volume_size = 12
  }
  tags = { Name = "${local.prefix}-edge" }
}
resource "aws_route" "private_egress" {
  route_table_id = aws_route_table.private.id
  destination_cidr_block = "0.0.0.0/0"
  network_interface_id = aws_instance.edge.primary_network_interface_id
}
resource "aws_instance" "nodes" {
  for_each = { server = "10.160.10.10", agent = "10.160.10.11" }
  ami = data.aws_ami.ubuntu.id
  instance_type = "t3.medium"
  subnet_id = aws_subnet.private.id
  private_ip = each.value
  associate_public_ip_address = false
  vpc_security_group_ids = [aws_security_group.nodes.id]
  iam_instance_profile = "LabInstanceProfile"
  user_data = templatefile("${path.module}/node.sh.tftpl", { role = each.key, prefix = local.prefix })
  depends_on = [aws_route.private_egress]
  metadata_options {
    http_tokens = "required"
    http_put_response_hop_limit = 2
  }
  root_block_device {
    encrypted = true
    volume_type = "gp3"
    volume_size = 30
  }
  tags = { Name = "${local.prefix}-k3s-${each.key}" }
}
resource "aws_ecr_repository" "app" {
  name = "${local.prefix}-app"
  image_tag_mutability = "IMMUTABLE"
  image_scanning_configuration { scan_on_push = true }
}
# Learner Lab SCP denies GetBucketObjectLockConfiguration even for ordinary buckets.
# Manage only bucket creation/tagging with the CLI; AWS provider manages settings below.
# Destruction intentionally never deletes user data.
resource "terraform_data" "storage" {
  for_each = local.names
  input = "${local.prefix}-${each.key}-${data.aws_caller_identity.current.account_id}"
  triggers_replace = ["${local.prefix}-${each.key}-${data.aws_caller_identity.current.account_id}"]
  provisioner "local-exec" {
    command = "bash '${path.module}/ensure-bucket.sh'"
    environment = {
      BUCKET = self.input
      PROJECT = local.prefix
      EXPECTED_ACCOUNT = data.aws_caller_identity.current.account_id
      AWS_DEFAULT_REGION = "us-east-1"
    }
  }
}
resource "aws_s3_bucket_public_access_block" "storage" {
  for_each = terraform_data.storage
  bucket = each.value.output
  block_public_acls = true
  block_public_policy = true
  ignore_public_acls = true
  restrict_public_buckets = true
}
resource "aws_s3_bucket_server_side_encryption_configuration" "storage" {
  for_each = terraform_data.storage
  bucket = each.value.output
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}
resource "aws_s3_bucket_lifecycle_configuration" "backup" {
  bucket = terraform_data.storage["backups"].output
  rule {
    id = "expire-after-seven-days"
    status = "Enabled"
    filter { prefix = "" }
    expiration { days = 7 }
  }
}
resource "aws_ssm_parameter" "secret_path" {
  name = "/${local.prefix}/secret-path"
  type = "String"
  value = "/${local.prefix}/secrets/"
  description = "Secret path marker; actual SecureString values provisioned by ops/prepare-secrets.sh"
}
output "url" { value = "http://${aws_instance.edge.public_ip}" }
output "server_id" { value = aws_instance.nodes["server"].id }
output "agent_id" { value = aws_instance.nodes["agent"].id }
output "ecr" { value = aws_ecr_repository.app.repository_url }
output "files_bucket" { value = terraform_data.storage["files"].output }
output "backup_bucket" { value = terraform_data.storage["backups"].output }
