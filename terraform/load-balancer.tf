resource "aws_lb" "app" {
  name               = "enpm818n-team3-alb"
  load_balancer_type = "application"
  internal           = false
  security_groups    = [aws_security_group.alb.id]

  subnets = [
    aws_subnet.project["public-a"].id,
    aws_subnet.project["public-b"].id,
  ]

  depends_on = [aws_route.public_internet, aws_route_table_association.public]
}

resource "aws_lb_target_group" "app" {
  name        = "enpm818n-team3-app-tg"
  vpc_id      = aws_vpc.project.id
  target_type = "instance"
  protocol    = "HTTP"
  port        = 80

  health_check {
    path    = "/health.php"
    matcher = "200"
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.app.arn
  protocol          = "HTTP"
  port              = 80

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}