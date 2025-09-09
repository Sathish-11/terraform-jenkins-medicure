provider "aws" {
  region = var.aws_region
}
# VPC for our infrastructure
resource "aws_vpc" "medicure_vpc" {
  cidr_block = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true
  tags = {
    Name = var.vpc_name
  }
}

# Internet Gateway for VPC
resource "aws_internet-gateway" "medicure_igw" {
    vpc_id = aws_vpc.medicure_vpc.id

    tags = {
        Name = "medicure-igw"
    }
}
# Subnet for VPC
resource "aws_subnet" "public_subnet_1" {
  vpc_id = aws_vpc.medicure_vpc.id
  cidr_block = var.public_subnet_cidrs[0]
  availability_zone = var.availability_zones[0]
  map_public_ip_on_launch = true
}

resource "aws_subnet" "public_subnet_2" {
  vpc_id = aws_vpc.medicure_vpc.id
  cidr_block = var.public_subnet_cidrs[1]
  availability_zone = var.availability_zones[1]
  map_public_ip_on_launch = true
}

# Route Table for Public Subnets
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.medicure_vpc.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.medicure_igw.id
  }

  tags = {
    Name = "medicure-public-rt"
  }
}

# Associate Public Subnets with Route Table
resource "aws_route_table_association" "public_subnet_1_association" {
  subnet_id      = aws_subnet.public_subnet_1.id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "public_subnet_2_association" {
  subnet_id      = aws_subnet.public_subnet_2.id
  route_table_id = aws_route_table.public.id
}

# Security Group for Jenkins Server
resource "aws_security_group" "jenkins_sg" {
    name       = "jenkins-sg"
    description = "Allow SSH and HTTP"
    vpc_id     = aws_vpc.medicure_vpc.id

    ingress {
        description = "SSH from anywhere"
        from_port = "22"
        to_port   = "22"
        protocol  = "tcp"
        cidr_blocks = ["0.0.0.0/0"]
    }

    ingress {
        description = "HTTP from anywhere"
        from_port = "80"
        to_port   = "80"
        protocol  = "tcp"
        cidr_blocks = ["0.0.0.0/0"]
    }

    ingress {
    description = "HTTPS from anywhere"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

    egress {
        from_port = "0"
        to_port   = "0"
        protocol  = "-1"
        cidr_blocks = ["0.0.0.0/0"]
    }
    tags = {
        Name = "jenkins-sg"
    }
}

# IAM Role for Jenkins Server
resource "aws_iam_role" "jenkins_role" {
  name = "jenkins-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      },
    ]
  })

  tags = {
    Name = "jenkins-role"
  }
}

# IAM Policy for Jenkins Server
resource "aws_iam_policy" "jenkins_policy" {
  name        = "jenkins-policy"
  description = "Policy for Jenkins server to access AWS resources"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ec2:*",
          "eks:*",
          "iam:*",
          "s3:*"
        ]
        Resource = "*"
      },
    ]
  })
}
# Attach Policy to Role
resource "aws_iam_policy_attachment" "jenkins_attach" {
  name       = "jenkins-attach"
  roles      = [aws_iam_role.jenkins_role.name]
  policy_arn = [aws_iam_policy.jenkins_policy.arn]
}

# IAM Instance Profile for Jenkins Server
resource "aws_iam_instance_profile" "jenkins_profile" {
  name = "jenkins-profile"
  role = [aws_iam_role.jenkins_role.name]
}

# -------------------------------
# Upload local SSH public key
# -------------------------------
resource "aws_key_pair" "jenkins" {
  key_name   = var.key_pair_name           # This will be the name in AWS
  public_key = file("/c/Users/Lenovo/.ssh/id_rsa.pub")   # Make sure this path points to your PUBLIC key
}

# EC2 Instance for Jenkins
resource "aws_instance" "jenkins_server" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.jenkins_instance_type
  subnet_id              = aws_subnet.public_subnet_1.id
  vpc_security_group_ids = [aws_security_group.jenkins_sg.id]
  iam_instance_profile   = aws_iam_instance_profile.jenkins_profile.name
  key_name               = var.key_pair_name
  
  user_data = file("jenkins-userdata.sh")

  tags = {
    Name = "medicure-jenkins-server"
  }

  root_block_device {
    volume_size = 30
    volume_type = "gp2"
  }
}

# Get Ubuntu AMI
data "aws_ami" "ubuntu" {
  most_recent = true

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-focal-20.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  owners = ["099720109477"] # Canonical
}