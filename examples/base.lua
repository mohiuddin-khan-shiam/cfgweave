return {
  app = {
    name = "cfgweave-demo",
    env = "development",
    log_level = "debug",
  },
  server = {
    host = "${APP_HOST:127.0.0.1}",
    port = 8080,
    tls = false,
  },
  database = {
    url = "${DB_URL:postgres://localhost:5432/demo}",
    pool_size = 5,
  },
  features = {
    "metrics",
    "debug_routes",
  },
}
