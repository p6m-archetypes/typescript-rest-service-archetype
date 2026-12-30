# What the archetype renders

typescript-rest-service-archetype renders a Fastify v5 REST service, built with pnpm and tested
with Vitest. It composes the p6m resource libraries for whichever backing services are selected.
This page states what a render guarantees. The proofs in [proofs/](../../proofs/) render this
checkout and check each claim, so a change is caught before a release moves the archetype's tag.

Each normative sentence carries a `<!-- claim: id -->` anchor. A proof names the claims it proves
with `covers`, and CI fails when a claim has no passing proof, or a proof has no claim.

The platform standards (the CRUD API through the production image, the platform environment
contract, health, metrics, structured logs, the prompt surface, the layout vocabulary and CI
parity) are held by `proofs/standards.prova.lua`. Those tests come from prova-p6m-standards, and
its own `docs/standards.md` states their claims, so they aren't repeated here.

## Each persistence answer

<!-- claim: persistence-renders -->
A PostgreSQL or a MySQL render lays out the base project (`package.json`, the pnpm workspace files,
`.dockerignore`, the `src/` entry, logging, management and telemetry modules, and both
Dockerfiles) plus the scaffold entity: its routes in `src/api/<entity>s.ts` and its Drizzle schema
and startup bootstrap in `src/persistence/`. No template marker survives the render, and every
Kubernetes manifest under `.platform/kubernetes/` parses as YAML.

<!-- claim: hollow-stays-hollow -->
A render with no persistence (`None`) lays out the same base project, fully rendered, with
manifests that parse, and none of the scaffold entity's files.

<!-- claim: hollow-builds -->
The `None` render builds its production image from `.platform/docker/prd/Dockerfile`. The
persistence renders are built and booted by the standards suite; `None` never boots there, so this
build is its compile check.

## Every resource library

<!-- claim: resource-libraries-render -->
Two renders select every resource the archetype offers: PostgreSQL, Redis, Kafka, S3 and Azure
Blob, and MySQL, Redis, Pulsar, S3 and Azure Blob. Kafka and Pulsar are alternatives, so together
the two cover all seven `typescript-resource-*` libraries. Each render is fully rendered, lays out
every library's modules under `src/plugins/` and `src/resources/`, and its `package.json` depends
on the client of each selected resource and not on the other broker's.

<!-- claim: resource-libraries-build -->
Each of those two renders builds its production image, and passes the rendered project's own CI
commands on a fresh copy in the Node toolchain image: `pnpm install`, then the lint, test (Vitest)
and build scripts, each one that `package.json` declares.
