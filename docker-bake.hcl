# "-f docker-bake.hcl" serve perché bake altrimenti legge anche docker-compose.yml
#
# Build di tutte le versioni:   docker buildx bake -f docker-bake.hcl
# Build + push su Docker Hub:   docker buildx bake -f docker-bake.hcl --push
# Solo una versione:            docker buildx bake -f docker-bake.hcl mssql-2025

variable "IMAGE" {
  default = "cvalerio77/mssql-server-fts-and-tools"
}

# Versione a cui viene assegnato anche il tag "latest"
variable "LATEST_VERSION" {
  default = "2025"
}

group "default" {
  targets = ["mssql"]
}

target "mssql" {
  name     = "mssql-${version}"
  matrix   = { version = ["2022", "2025"] }
  context  = "./Ubuntu"
  dockerfile = "Dockerfile"
  args     = { MSSQL_VERSION = version }
  tags = concat(
    ["${IMAGE}:${version}"],
    version == LATEST_VERSION ? ["${IMAGE}:latest"] : []
  )
}
