# azure: Azure Pipelines templates

Two templates that run the [deploy core](../core/README.md) from Azure Pipelines:

- [`deploy-edition.yml`](deploy-edition.yml): stages. One stage per environment in the order given,
  each a deployment job bound to an Azure DevOps Environment.
- [`steps/deploy-edition.yml`](steps/deploy-edition.yml): the steps of one delivery, for a pipeline
  that brings its own stages and jobs.

**Earlier version proven in Azure DevOps on 2026-12-09, on a self-hosted agent.** In the organisation
JustDynamicsNL, project `truvio-pipelines-test`, a Windows agent on the web server (pool Default,
restart: command) ran the PIM example against blank Dynamicweb 10.30.10 IIS hosts: a test stage and
an acceptance stage behind an Approvals check, green three times (`pim-deploy` 20261209.3, .4 and .5),
the eleven row counts of `base-only` and the example solution's four completeness rules read back on
both hosts, and a rerun created nothing. The Swift example's test stage delivered `swift-demo` onto a
fresh host (`shop-deploy` 20261209.2): 97 products, 21 groups and 96 countries as declared, the five
critical paths 200. Each stage published its `deploy-<stage>-<attempt>` artifact.

Unmeasured: the Distribution was read from an Azure Repos copy (`type: git`), so the `type: github`
resource with a GitHub service connection has not run; nor has a Microsoft-hosted agent (that
organisation has no hosted parallelism and the run was refused), a restart through the Dynamicweb
Cloud control file, or a Linux agent.

## Upgrade to 2.0.0

For each environment, set `DW_MERGE_JOURNAL` in its variable group to the absolute path of the journal on durable storage shared by **all** its workers. Initialize it once as described in [release identity and recovery](../core/README.md#release-identity-and-recovery). Use the same canonical host URL every time. Configure an exclusive lock on the Azure Environment to serialize full jobs. Every invocation uses the solution commit from `BUILD_SOURCEVERSION`. Pin the Distribution resource to an immutable ref and retain both commits across retries.

The plan writes `serialized-changes.md` and `serialized-changes.json` before any deploy step. The summary displays the list and each attempt publishes its own copy, including on failure. Run the standalone `changes` stage of the core to preview a release without queueing it. A failed merge with an unknown outcome blocks deployment pending verification. See the recovery procedure above.

## Set up a solution's pipeline

In the Azure DevOps project of the solution:

1. **Service connection.** Project settings > Service connections > New > GitHub. It lets the
   pipeline read `justdynamics/Truvio.Commerce.Distribution`. The examples call it
   `github-distribution`.
2. **Environments.** Pipelines > Environments: one per target, for example `pim-test`,
   `pim-acceptance`, `pim-production`. On acceptance and production add an Approvals check with the
   named approver.
3. **Variable groups.** Pipelines > Library: one group per target, holding `DW_HOST_URL` (the
   host's address) and `DW_API_KEY` as a secret (an Admin API key of that host, created under
   Settings > System > Developer > Api Keys). On test, optionally the secret `DW_PERSONA_PASSWORD`.
4. **The pipeline.** Copy [`examples/pim.azure-pipelines.yml`](examples/pim.azure-pipelines.yml)
   into the solution repository as `azure-pipelines.yml`, set the names from steps 1 to 3, and
   create a pipeline from it. The first run asks once for permission to use the service connection,
   the variable groups and the Environments.

A copy of the Distribution in the project's own Azure Repos works without a service connection:
declare it as `type: git` with `name: <project>/<repository>` and the same `ref`. Push the tag you
pin into that copy as well.

The same with the Azure CLI (`az extension add --name azure-devops`), for a project `acme`:

```bash
az devops configure --defaults organization=https://dev.azure.com/<organisation> project=acme
az pipelines variable-group create --name pim-test --variables DW_HOST_URL=https://acme-test.example.com
az pipelines variable-group variable create --group-id <id> --name DW_API_KEY --secret true   # prompts for the value
az pipelines create --name deploy --repository <solution repository> --branch main --yml-path azure-pipelines.yml --skip-first-run
az pipelines run --name deploy
```

Environments and their approval checks are created in the web interface or through the REST API;
the CLI has no command for them.

## Parameters of `deploy-edition.yml`

| Parameter | Meaning |
|---|---|
| `edition` | The edition every environment gets unless it names its own. Default `base-only`. |
| `environments` | The list of targets, in order. See the table below. |
| `solutionPath` | The solution's folder in the consuming repository, `.` for its root. Empty: the edition alone. |
| `extraLayers` | Layer folders in the consuming repository, delivered after the edition's layers. |
| `distributionRepository` | The alias of the Distribution repository resource. Default `distribution`. |
| `areaId` | The website a storefront's content area lands on. Default 1. |
| `strict` | Default `true`. `false` deserializes with strict mode off, an exception to name in the run's record. |

Each entry of `environments`:

| Key | Meaning |
|---|---|
| `name` | `test`, `acceptance` or `production`. Decides what may be delivered. |
| `environment` | The Azure DevOps Environment of the deployment job. |
| `variableGroup` | The Library group with `DW_HOST_URL` and `DW_API_KEY`. |
| `edition` | Optional: another edition for this environment only, such as the one with sample data on test. |
| `pool` | Optional: default `vmImage: windows-latest`. A self-hosted pool for a host a Microsoft-hosted agent cannot reach. |
| `restart`, `restartCommand` | Optional: `control-file` (default), `command` with its command line, or `none`. |
| `hostFiles` | Optional: `auto` (default), `full`, `repositories` or `none`. |
| `review` | Optional: `auto` (default), `gate`, `report` or `off`: the release review of the deploy core. |
| `reviewStage` | Optional: `true` puts a review stage before the deployment stage. Default `true` for `production`, `false` elsewhere. |

## What a run shows

Per deployment stage, seven steps: plan and probe, apps, review, files, settings, compose and
deserialize, indexes and verify. A failed step names the stage that failed. The reports and the
host's answers to every request are published as the artifact `deploy-<stage>-<stage attempt>-<job attempt>`, whatever
the outcome.

## The review before the approval

An approval on an Environment is asked before the deployment job starts, so the approver would
have nothing to read. For `production` the template therefore puts a stage of its own in front,
`Review the release for production`: it needs no approval, changes nothing on the site, and lists
what the release would overwrite of the changes made on production since the last delivery. The
list is on the run's summary page and in the stage's artifact as `release-review.md`.

- Nothing open: the stage is green and the deployment stage asks for its approval.
- Decisions open: the stage fails and the deployment stage does not start. Each decision is
  answered in `release-decisions.json` in the solution repository (`keep` or `release`, who and
  why); the next run reads it. The format is in
  [../core/README.md](../core/README.md#the-release-review).

The deployment stage runs the same review again right before it writes, so a change made on
production between the review and the approval is caught too.

## Pinning

The `ref` of the repository resource decides the templates, the script and the layers together.
`refs/tags/pipelines/azure/<version>` gives a reproducible run; `refs/heads/main` follows the
Distribution. Until a tag exists for a version under review, a branch ref works the same way.

## Agents

The default is a Microsoft-hosted Windows agent. It reaches any host with a public address; it has
not run these templates yet (see State). A host behind a firewall needs a self-hosted agent that can
reach it; an agent on the web server itself can also restart the application (`restart: command`),
which is how the templates were proven. Such an agent runs the steps with `pwsh`. Started by hand
from a PowerShell 7 session it inherits that session's `PSModulePath`; on the proving machine `pwsh`
then loaded Windows PowerShell's modules and every step failed on `ConvertTo-SecureString`. Start it
with the machine's own `PSModulePath`, or as a service. The
plan and the composition are tested on Linux; a whole delivery from a Linux agent has not been run.
