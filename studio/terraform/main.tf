terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 5.0" }
  }
}
provider "aws" { region = "us-east-1" }
variable "db_password" {
  type = string
  sensitive = true
}
data "aws_availability_zones" "available" { state = "available" }
data "aws_ssm_parameter" "ami" { name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64" }
resource "aws_vpc" "studio" {
  cidr_block = "10.41.0.0/16"
  enable_dns_support = true
  enable_dns_hostnames = true
  tags = { Name = "studio-lab" }
}
resource "aws_internet_gateway" "igw" { vpc_id = aws_vpc.studio.id }
resource "aws_subnet" "public" {
  vpc_id = aws_vpc.studio.id
  cidr_block = "10.41.1.0/24"
  availability_zone = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = true
}
resource "aws_subnet" "private" {
  count = 2
  vpc_id = aws_vpc.studio.id
  cidr_block = "10.41.${count.index+10}.0/24"
  availability_zone = data.aws_availability_zones.available.names[count.index]
}
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.studio.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }
}
resource "aws_route_table_association" "public" {
  subnet_id = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}
resource "aws_security_group" "app" {
  name = "studio-app"
  vpc_id = aws_vpc.studio.id
  egress {
    from_port = 0
    to_port = 0
    protocol = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}
resource "aws_security_group" "db" {
  name = "studio-db"
  vpc_id = aws_vpc.studio.id
  ingress {
    from_port = 5432
    to_port = 5432
    protocol = "tcp"
    security_groups = [aws_security_group.app.id]
  }
}
resource "aws_db_subnet_group" "studio" {
  name = "studio-lab"
  subnet_ids = aws_subnet.private[*].id
}
resource "aws_db_instance" "studio" {
  identifier = "studio-lab"
  engine = "postgres"
  engine_version = "16"
  instance_class = "db.t4g.micro"
  allocated_storage = 20
  storage_type = "gp3"
  storage_encrypted = true
  db_name = "studio"
  username = "studio"
  password = var.db_password
  db_subnet_group_name = aws_db_subnet_group.studio.name
  vpc_security_group_ids = [aws_security_group.db.id]
  publicly_accessible = false
  multi_az = false
  backup_retention_period = 1
  skip_final_snapshot = true
  deletion_protection = false
}
resource "aws_iam_role" "app" {
  name = "studio-lab-ec2"
  assume_role_policy = jsonencode({Version="2012-10-17",Statement=[{Effect="Allow",Principal={Service="ec2.amazonaws.com"},Action="sts:AssumeRole"}]})
}
resource "aws_iam_role_policy_attachment" "ssm" {
  role = aws_iam_role.app.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}
resource "aws_iam_instance_profile" "app" {
  name = "studio-lab-ec2"
  role = aws_iam_role.app.name
}
resource "aws_instance" "app" {
  ami = data.aws_ssm_parameter.ami.value
  instance_type = "t3.small"
  subnet_id = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.app.id]
  iam_instance_profile = aws_iam_instance_profile.app.name
  metadata_options { http_tokens = "required" }
  root_block_device {
    encrypted = true
    volume_size = 20
    volume_type = "gp3"
  }
  user_data = <<-SH
    #!/bin/bash
    set -e
    dnf install -y docker git
    systemctl enable --now docker
    mkdir -p /usr/local/lib/docker/cli-plugins
    curl -fsSL https://github.com/docker/compose/releases/download/v2.32.4/docker-compose-linux-x86_64 -o /usr/local/lib/docker/cli-plugins/docker-compose
    chmod +x /usr/local/lib/docker/cli-plugins/docker-compose
  SH
  tags = { Name = "studio-lab" }
}
resource "aws_cloudwatch_metric_alarm" "cpu" {
  alarm_name = "studio-ec2-cpu"
  namespace = "AWS/EC2"
  metric_name = "CPUUtilization"
  dimensions = { InstanceId = aws_instance.app.id }
  statistic = "Average"
  period = 300
  evaluation_periods = 2
  threshold = 80
  comparison_operator = "GreaterThanThreshold"
}
resource "aws_cloudwatch_metric_alarm" "db" {
  alarm_name = "studio-rds-cpu"
  namespace = "AWS/RDS"
  metric_name = "CPUUtilization"
  dimensions = { DBInstanceIdentifier = aws_db_instance.studio.identifier }
  statistic = "Average"
  period = 300
  evaluation_periods = 2
  threshold = 80
  comparison_operator = "GreaterThanThreshold"
}
output "instance_id" { value = aws_instance.app.id }
output "db_host" { value = aws_db_instance.studio.address }
