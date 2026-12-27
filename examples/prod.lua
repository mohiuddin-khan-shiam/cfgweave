return {
  app = {
    env = "production",
    log_level = "info",
  },
  server = {
    host = "${APP_HOST:0.0.0.0}",
    port = 443,
    tls = true,
  },
  database = {
    pool_size = 25,
  },
  features = {
    "metrics",
    "audit_log",
  },
}
