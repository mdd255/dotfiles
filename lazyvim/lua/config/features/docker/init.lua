local containers = require("config.features.docker.containers")
local images = require("config.features.docker.images")
local commands = require("config.features.docker.commands")

return vim.tbl_extend(
  "error",
  { docker_containers = containers.docker_containers, docker_images = images.docker_images },
  commands
)
