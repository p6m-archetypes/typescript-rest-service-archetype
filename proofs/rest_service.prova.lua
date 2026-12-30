--- Render-verification suite for the Typescript REST service archetype: each persistence variant lays
--- out correctly and is fully rendered, the hollow (None) rendering stays hollow, and every resource
--- library renders a project that builds and passes its own tests.
---
--- Every rendering comes from `p6m.spec{}` + `p6m.render` — the shape harness — so the paths this
--- file expects are BUILT from the same identity the archetype was answered with, never spelled by
--- hand. A hand-spelled path list is how a scaffold file outlived the entity it was named for.
---
--- The BEHAVIORAL bar — CRUD through the production image, the platform env contract, health/
--- metrics/structured logs, both name shapes — lives in proofs/standards.prova.lua, which also owns
--- S10 CI parity. No host toolchain is invoked here (S8b).

local p6m = require("p6m")

-- The claims these proofs back (docs/design/archetype.md).
local D = "docs/design/archetype.md#"

local function spec_for(persistence)
  return p6m.spec{
    language = "typescript", shape = "full", transport = "rest",
    project = "example-service", entity = "example", solution = "acme-platform",
    persistence = persistence, registry = "ghcr.io/acme",
  }
end

local function paths(s)
  -- `P` is the .NET-style project directory; typescript renders flat at the project root, so the
  -- only identity-derived names here are the entity-named scaffold modules.
  local ent = s.id.entity_name
  return {
    base = {
      "package.json",
      "pnpm-workspace.yaml",
      ".npmrc",
      ".dockerignore",
      "src/index.ts",
      "src/logging.ts",
      "src/management.ts",
      "src/otel.ts",
      ".platform/docker/local/Dockerfile",
      ".platform/docker/prd/Dockerfile",
    },
    scaffold = {
      "src/api/" .. ent .. "s.ts",
      "src/persistence/init.ts",
      "src/persistence/schema.ts",
    },
  }
end

for _, persistence in ipairs({ "PostgreSQL", "MySQL" }) do
  local s = spec_for(persistence)
  local f = paths(s)

  local expected = {}
  for _, x in ipairs(f.base) do expected[#expected + 1] = x end
  for _, x in ipairs(f.scaffold) do expected[#expected + 1] = x end

  archetect.verify{
    name = s.label,
    source = ".",
    answers = s.answers,
    project_dir = s.project_dir,
    expected_files = expected,
    yaml_globs = { ".platform/kubernetes/**/*.yaml" },
    covers = D .. "persistence-renders",
  }
end

-- The hollow rendering stays hollow: no persistence, no scaffold files.
local none = spec_for("None")
local none_paths = paths(none)
local none_project = p6m.render(none)

archetect.verify(none_project, {
  name = none.label,
  project_dir = none.project_dir,
  expected_files = none_paths.base,
  absent_files = none_paths.scaffold,
  yaml_globs = { ".platform/kubernetes/**/*.yaml" },
  covers = D .. "hollow-stays-hollow",
})

-- Containerized compile proof for the hollow variant (S8b): the persistence variants compile
-- inside the standards SUT image builds; None never boots there, so prove it compiles by building
-- its production image — build success IS the compile check, no boot needed.
prova.group(none.label .. ":image", { requires = { "docker" } }, function(g)
  g:test("production image builds from a clean render", { covers = D .. "hollow-builds" }, function(t)
    local root = t:use(none_project):dir(none.project_dir)
    local image = docker.build{
      context = root.path,
      dockerfile = ".platform/docker/prd/Dockerfile",
    }
    t:expect(image, "built image"):never():is_nil()
  end)
end)

-- Every resource library, built and tested (S8b). The persistence variants above boot in the
-- standards SUT, but cache, messaging and object storage are never selected there, so nothing else
-- proves that typescript-resource-{redis,kafka,pulsar,s3,azure-blob} render a project that builds.
-- Kafka and Pulsar are alternatives, so two renders cover all seven libraries: each selects every
-- resource it can. Each render must build its production image, and must pass the rendered
-- project's own CI commands (install, lint, test, build) in the toolchain image, which is where its
-- Vitest suite runs. Distinct project names keep their render fixtures apart (the label names the
-- dir).
local function concat(...)
  local out = {}
  for _, list in ipairs({ ... }) do
    for _, x in ipairs(list) do out[#out + 1] = x end
  end
  return out
end

-- The modules every resource library weaves in; messaging's are named for the role, not the
-- broker, so the dependency check below is what tells Kafka from Pulsar.
local RESOURCE_FILES = {
  "src/plugins/persistence.ts",
  "src/plugins/cache.ts",
  "src/resources/cache.ts",
  "src/plugins/messaging.ts",
  "src/resources/messaging.ts",
  "src/resources/storage-s3.ts",
  "src/resources/storage-azure.ts",
}

local FULL_RESOURCES = {
  { project = "kafka-service",  persistence = "PostgreSQL", messaging = "Kafka",  access = "produce",
    clients = { "postgres", "ioredis", "kafkajs", "@aws-sdk/client-s3", "@azure/storage-blob" } },
  { project = "pulsar-service", persistence = "MySQL",      messaging = "Pulsar", access = "consume",
    clients = { "mysql2", "ioredis", "pulsar-client", "@aws-sdk/client-s3", "@azure/storage-blob" } },
}

for _, v in ipairs(FULL_RESOURCES) do
  local s = p6m.spec{
    language = "typescript", shape = "full", transport = "rest",
    project = v.project, entity = "example", solution = "acme-platform",
    persistence = v.persistence, cache = "Redis", messaging = v.messaging,
    messaging_access = v.access, registry = "ghcr.io/acme",
    answers = { object_storage = { "S3", "Azure Blob" } }, required = {},
  }
  local project = p6m.render(s)
  local selection = v.persistence .. ", Redis, " .. v.messaging .. ", S3 and Azure Blob"

  archetect.verify(project, {
    name = s.label .. ":resources",
    project_dir = s.project_dir,
    expected_files = concat(paths(s).base, paths(s).scaffold, RESOURCE_FILES),
    covers = D .. "resource-libraries-render",
  })

  prova.group(s.label .. ":resources-deps", function(g)
    g:test("package.json depends on the client of each selected resource", {
      covers = D .. "resource-libraries-render",
    }, function(t)
      local root = t:use(project):dir(s.project_dir).path
      local deps = json.decode(fs.read(root .. "/package.json")).dependencies or {}
      for _, client in ipairs(v.clients) do
        t:expect(deps[client], client):never():is_nil()
      end
      -- The other broker's client is absent, so a render that wove in both can't pass.
      local other = v.messaging == "Kafka" and "pulsar-client" or "kafkajs"
      t:expect(deps[other], other .. " (not selected)"):is_nil()
    end)
  end)

  prova.group(s.label .. ":resources-build", { requires = { "docker" } }, function(g)
    g:test("production image builds with " .. selection, {
      covers = D .. "resource-libraries-build",
    }, function(t)
      local root = t:use(project):dir(s.project_dir)
      local image = docker.build{
        context = root.path,
        dockerfile = ".platform/docker/prd/Dockerfile",
      }
      t:expect(image, "built image"):never():is_nil()
    end)

    g:test("CI commands (install, lint, test, build) pass with " .. selection, {
      covers = D .. "resource-libraries-build",
    }, function(t)
      local root = t:use(project):dir(s.project_dir).path
      -- The same throwaway Dockerfile S10 builds: one RUN per command of the pnpm stack, so the
      -- build succeeding is the command sequence succeeding. Written into the render because docker
      -- resolves the dockerfile against the context; the production build above ignores it.
      local dockerfile = ".prova-resources-ci.Dockerfile"
      local f = assert(io.open(root .. "/" .. dockerfile, "w"))
      f:write(p6m.ci.dockerfile(p6m.ci.stacks.pnpm))
      f:close()
      local image = docker.build{
        context = root,
        dockerfile = dockerfile,
        tag = "prova-resources-ci-typescript-rest-" .. v.project .. ":latest",
      }
      t:expect(image, "CI-parity image (each CI command is a RUN layer)"):never():is_nil()
    end)
  end)
end
