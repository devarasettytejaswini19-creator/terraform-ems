resource "aws_cognito_user_group" "roles" {
  for_each     = toset(["Employee", "Manager", "Admin"])
  name         = each.key
  user_pool_id = aws_cognito_user_pool.main.id
  description  = "${each.key} role for EMS 2.0"
}
