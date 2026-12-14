# Who administers the database: a made-up Entra ID group, read by terraform plan and terraform
# test. For your own copy, use the object ID of a real group (az ad group show --group <name>).

database_admin = {
  object_id      = "00000000-0000-0000-0000-0000000000a1"
  principal_name = "orders-db-admins"
  principal_type = "Group"
}
