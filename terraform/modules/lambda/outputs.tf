output "function_name" {
  description = "Lambda function name"
  value       = aws_lambda_function.chatbot.function_name
}

output "function_arn" {
  description = "Lambda function ARN"
  value       = aws_lambda_function.chatbot.arn
}

output "invoke_arn" {
  description = "Lambda invoke ARN (for API Gateway integration)"
  value       = aws_lambda_function.chatbot.invoke_arn
}

output "role_arn" {
  description = "Lambda IAM role ARN"
  value       = aws_iam_role.lambda.arn
}
