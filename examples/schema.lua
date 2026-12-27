return {
  app = {
    type = "table",
    required = true,
    unknown_keys = "error",
    properties = {
      name = {
        type = "string",
        required = true,
        min = 1,
        max = 64,
        pattern = "^[a-z0-9%-]+$",
      },
      env = {
        type = "string",
        required = true,
        enum = { "development", "staging", "production" },
      },
      log_level = {
        type = "string",
        default = "info",
        enum = { "debug", "info", "warn", "error" },
      },
    },
  },
  server = {
    type = "table",
    required = true,
    unknown_keys = "error",
    properties = {
      host = {
        type = "string",
        required = true,
        min = 1,
      },
      port = {
        type = "integer",
        required = true,
        min = 1,
        max = 65535,
      },
      tls = {
        type = "boolean",
        default = false,
      },
    },
  },
  database = {
    type = "table",
    required = true,
    unknown_keys = "error",
    properties = {
      url = {
        type = "string",
        required = true,
        pattern = "^postgres://",
      },
      pool_size = {
        type = "integer",
        default = 5,
        min = 1,
        max = 200,
      },
    },
  },
  features = {
    type = "array",
    default = {},
    items = {
      type = "string",
      min = 1,
    },
  },
}
