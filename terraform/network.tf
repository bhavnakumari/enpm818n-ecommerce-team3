resource "aws_vpc" "project" {
  cidr_block           = "10.30.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "enpm818n-team3-vpc"
  }
}

locals {
  subnets = {
    public-a  = { cidr = "10.30.1.0/24", az = "us-east-1a" }
    public-b  = { cidr = "10.30.2.0/24", az = "us-east-1b" }
    private-a = { cidr = "10.30.11.0/24", az = "us-east-1a" }
    private-b = { cidr = "10.30.12.0/24", az = "us-east-1b" }
  }
}

resource "aws_subnet" "project" {
  for_each = local.subnets

  vpc_id            = aws_vpc.project.id
  cidr_block        = each.value.cidr
  availability_zone = each.value.az

  tags = {
    Name = "enpm818n-team3-${each.key}"
  }
}

resource "aws_internet_gateway" "project" {
  vpc_id = aws_vpc.project.id

  tags = {
    Name = "enpm818n-team3-igw"
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.project.id

  tags = {
    Name = "enpm818n-team3-public-rt"
  }
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.project.id
}

resource "aws_route_table_association" "public" {
  for_each = toset(["public-a", "public-b"])

  subnet_id      = aws_subnet.project[each.key].id
  route_table_id = aws_route_table.public.id
}