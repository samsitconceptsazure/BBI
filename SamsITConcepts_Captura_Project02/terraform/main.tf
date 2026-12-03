terraform {
  required_version = ">= 1.6"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 5.0" }
    random = { source = "hashicorp/random", version = "~> 3.6" }
    archive = { source = "hashicorp/archive", version = "~> 2.4" }
  }
}
provider "aws" { region = "us-east-1" }
variable "origin" {
  default = "http://localhost:5173"
}
variable "public_key_path" { default = "../keys/public.pem" }
resource "random_id" "suffix" { byte_length = 4 }
locals { name = "sams-photo02-${random_id.suffix.hex}" }
resource "aws_s3_bucket" "photos" {
  bucket = local.name
  force_destroy = true
}
resource "aws_s3_bucket_public_access_block" "photos" {
  bucket = aws_s3_bucket.photos.id
  block_public_acls = true
  block_public_policy = true
  ignore_public_acls = true
  restrict_public_buckets = true
}
resource "aws_s3_bucket_versioning" "photos" {
  bucket = aws_s3_bucket.photos.id
  versioning_configuration { status = "Enabled" }
}
resource "aws_s3_bucket_server_side_encryption_configuration" "photos" {
  bucket = aws_s3_bucket.photos.id
  rule { apply_server_side_encryption_by_default { sse_algorithm = "AES256" } }
}
resource "aws_s3_bucket_cors_configuration" "photos" {
  bucket = aws_s3_bucket.photos.id
  cors_rule {
    allowed_headers = ["*"]
    allowed_methods = ["POST", "GET", "HEAD"]
    allowed_origins = [var.origin]
    expose_headers = ["ETag"]
    max_age_seconds = 300
  }
}
resource "aws_s3_bucket_lifecycle_configuration" "photos" {
  bucket = aws_s3_bucket.photos.id
  depends_on = [aws_s3_bucket_versioning.photos]
  rule {
    id = "old-versions"
    status = "Enabled"
    filter { prefix = "photos/" }
    noncurrent_version_expiration { noncurrent_days = 30 }
    abort_incomplete_multipart_upload { days_after_initiation = 1 }
  }
}
resource "aws_cloudfront_origin_access_control" "photos" {
  name = local.name
  origin_access_control_origin_type = "s3"
  signing_behavior = "always"
  signing_protocol = "sigv4"
}
resource "aws_cloudfront_public_key" "photos" {
  name = local.name
  encoded_key = file(var.public_key_path)
}
resource "aws_cloudfront_key_group" "photos" {
  name = local.name
  items = [aws_cloudfront_public_key.photos.id]
}
resource "aws_cloudfront_distribution" "photos" {
  enabled = true
  price_class = "PriceClass_100"
  origin {
    domain_name = aws_s3_bucket.photos.bucket_regional_domain_name
    origin_id = "photos"
    origin_access_control_id = aws_cloudfront_origin_access_control.photos.id
  }
  default_cache_behavior {
    target_origin_id = "photos"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods = ["GET", "HEAD"]
    cached_methods = ["GET", "HEAD"]
    cache_policy_id = "658327ea-f89d-4fab-a63d-7e88639e58f6"
    trusted_key_groups = [aws_cloudfront_key_group.photos.id]
  }
  restrictions { geo_restriction { restriction_type = "none" } }
  viewer_certificate { cloudfront_default_certificate = true }
}
resource "aws_s3_bucket_policy" "photos" {
  bucket = aws_s3_bucket.photos.id
  policy = jsonencode({Version="2012-10-17",Statement=[{Effect="Allow",Principal={Service="cloudfront.amazonaws.com"},Action="s3:GetObject",Resource="${aws_s3_bucket.photos.arn}/photos/*",Condition={StringEquals={"AWS:SourceArn"=aws_cloudfront_distribution.photos.arn}}}]})
}
resource "aws_dynamodb_table" "photos" {
  name = local.name
  billing_mode = "PAY_PER_REQUEST"
  hash_key = "owner"
  range_key = "id"
  attribute {
    name = "owner"
    type = "S"
  }
  attribute {
    name = "id"
    type = "S"
  }
  ttl {
    attribute_name = "expires"
    enabled = true
  }
}
resource "aws_cognito_user_pool" "users" {
  name = local.name
  admin_create_user_config { allow_admin_create_user_only = true }
  password_policy { minimum_length = 12 }
}
resource "aws_cognito_user_pool_client" "web" {
  name = "web"
  user_pool_id = aws_cognito_user_pool.users.id
  explicit_auth_flows = ["ALLOW_USER_PASSWORD_AUTH", "ALLOW_REFRESH_TOKEN_AUTH"]
  prevent_user_existence_errors = "ENABLED"
}
resource "aws_iam_role" "lambda" {
  name = local.name
  assume_role_policy = jsonencode({Version="2012-10-17",Statement=[{Effect="Allow",Principal={Service="lambda.amazonaws.com"},Action="sts:AssumeRole"}]})
}
resource "aws_iam_role_policy_attachment" "logs" {
  role = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}
resource "aws_iam_role_policy" "data" {
  role = aws_iam_role.lambda.id
  policy = jsonencode({Version="2012-10-17",Statement=[{Effect="Allow",Action=["s3:GetObject","s3:PutObject","s3:DeleteObject","s3:DeleteObjectVersion"],Resource="${aws_s3_bucket.photos.arn}/photos/*"},{Effect="Allow",Action=["dynamodb:GetItem","dynamodb:PutItem","dynamodb:Query"],Resource=aws_dynamodb_table.photos.arn},{Effect="Allow",Action="ssm:GetParameter",Resource="arn:aws:ssm:us-east-1:*:parameter/${local.name}/signing"}]})
}
data "archive_file" "lambda" {
  type = "zip"
  source_dir = "../build/lambda"
  output_path = "../build/lambda.zip"
}
resource "aws_cloudwatch_log_group" "lambda" {
  name = "/aws/lambda/${local.name}"
  retention_in_days = 7
}
resource "aws_lambda_function" "api" {
  function_name = local.name
  role = aws_iam_role.lambda.arn
  runtime = "python3.12"
  handler = "app.handler"
  filename = data.archive_file.lambda.output_path
  source_code_hash = data.archive_file.lambda.output_base64sha256
  timeout = 30
  memory_size = 256
  environment {
    variables = {TABLE=aws_dynamodb_table.photos.name,BUCKET=aws_s3_bucket.photos.id,CDN=aws_cloudfront_distribution.photos.domain_name,KEY_ID=aws_cloudfront_public_key.photos.id,KEY_PARAM="/${local.name}/signing"}
  }
  depends_on = [aws_cloudwatch_log_group.lambda]
}
resource "aws_apigatewayv2_api" "api" {
  name = local.name
  protocol_type = "HTTP"
  cors_configuration {
    allow_origins = [var.origin]
    allow_methods = ["GET","POST","PATCH","DELETE","OPTIONS"]
    allow_headers = ["authorization","content-type"]
  }
}
resource "aws_apigatewayv2_integration" "api" {
  api_id = aws_apigatewayv2_api.api.id
  integration_type = "AWS_PROXY"
  integration_uri = aws_lambda_function.api.invoke_arn
  payload_format_version = "2.0"
}
resource "aws_apigatewayv2_authorizer" "jwt" {
  api_id = aws_apigatewayv2_api.api.id
  authorizer_type = "JWT"
  identity_sources = ["$request.header.Authorization"]
  name = "cognito"
  jwt_configuration {
    audience = [aws_cognito_user_pool_client.web.id]
    issuer = "https://cognito-idp.us-east-1.amazonaws.com/${aws_cognito_user_pool.users.id}"
  }
}
resource "aws_apigatewayv2_route" "private" {
  for_each = toset(["POST /albums","GET /library","POST /upload","POST /complete","GET /photo","PATCH /photo","DELETE /photo","POST /restore","POST /shares"])
  api_id = aws_apigatewayv2_api.api.id
  route_key = each.value
  target = "integrations/${aws_apigatewayv2_integration.api.id}"
  authorization_type = "JWT"
  authorizer_id = aws_apigatewayv2_authorizer.jwt.id
}
resource "aws_apigatewayv2_route" "share" {
  api_id = aws_apigatewayv2_api.api.id
  route_key = "GET /share"
  target = "integrations/${aws_apigatewayv2_integration.api.id}"
}
resource "aws_apigatewayv2_stage" "default" {
  api_id = aws_apigatewayv2_api.api.id
  name = "$default"
  auto_deploy = true
  default_route_settings {
    throttling_burst_limit = 20
    throttling_rate_limit = 10
  }
}
resource "aws_lambda_permission" "api" {
  statement_id = "AllowAPI"
  action = "lambda:InvokeFunction"
  function_name = aws_lambda_function.api.function_name
  principal = "apigateway.amazonaws.com"
  source_arn = "${aws_apigatewayv2_api.api.execution_arn}/*/*"
}
resource "aws_cloudwatch_metric_alarm" "errors" {
  alarm_name = "${local.name}-errors"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods = 1
  metric_name = "Errors"
  namespace = "AWS/Lambda"
  period = 300
  statistic = "Sum"
  threshold = 3
  treat_missing_data = "notBreaching"
  dimensions = {FunctionName=aws_lambda_function.api.function_name}
}
output "api" { value = aws_apigatewayv2_api.api.api_endpoint }
output "pool" { value = aws_cognito_user_pool.users.id }
output "client" { value = aws_cognito_user_pool_client.web.id }
output "key_param" { value = "/${local.name}/signing" }
output "bucket" { value = aws_s3_bucket.photos.id }
output "function" { value = aws_lambda_function.api.function_name }
