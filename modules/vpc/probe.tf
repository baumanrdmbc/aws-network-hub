resource "aws_iam_role" "probe" {
  name_prefix = "${var.name}-hub-probe-"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = "sts:AssumeRole", Principal = { Service = "ec2.amazonaws.com" } }]
  })
}
resource "aws_iam_role_policy_attachment" "agent" {
  role       = aws_iam_role.probe.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}
resource "aws_iam_instance_profile" "probe" {
  name_prefix = "${var.name}-hub-probe-"
  role        = aws_iam_role.probe.name
}
resource "aws_security_group" "probe" {
  name_prefix = "${var.name}-probe-"
  description = "Lab ICMP and outbound HTTPS for the SSM agent"
  vpc_id      = aws_vpc.lab.id
  ingress {
    description = "Echo requests from lab networks"
    protocol    = "icmp"
    from_port   = 8
    to_port     = -1
    cidr_blocks = ["10.40.0.0/14"]
  }
  egress {
    description = "Echo requests to lab networks"
    protocol    = "icmp"
    from_port   = 8
    to_port     = -1
    cidr_blocks = ["10.40.0.0/14"]
  }
  egress {
    description = "HTTPS to regional Systems Manager services through NAT"
    protocol    = "tcp"
    from_port   = 443
    to_port     = 443
    cidr_blocks = ["0.0.0.0/0"]
  }
}
resource "aws_instance" "probe" {
  ami                         = var.ami
  instance_type               = "t3.micro"
  subnet_id                   = aws_subnet.private["0"].id
  associate_public_ip_address = false
  vpc_security_group_ids      = [aws_security_group.probe.id]
  iam_instance_profile        = aws_iam_instance_profile.probe.name
  metadata_options {
    http_tokens   = "required"
    http_endpoint = "enabled"
  }
  root_block_device {
    encrypted             = true
    volume_type           = "gp3"
    volume_size           = 8
    delete_on_termination = true
  }
  tags       = { Name = "${var.name}-probe" }
  depends_on = [aws_iam_role_policy_attachment.agent]
}
