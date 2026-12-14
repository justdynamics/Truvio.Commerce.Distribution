# Changelog: pipelines/azure

## 2.0.0 (2026-12-14)

Requires an immutable release id and a shared journal per target. Records merge progress, blocks ambiguous writes and publishes serialized changes per release. Blank-host delivery pending.

## 1.1.1 (2026-12-10)

Runs the deploy core 1.2.0, which adds starter content once: after the first delivery a merge only
adds what the host never received. The templates themselves did not change.

## 1.1.0 (2026-12-10)

Runs the deploy core 1.1.0 and puts its release review where an approver can read it.

- **A review stage before the production deployment stage** (`reviewStage`, default on for
  `production`): it needs no approval, changes nothing on the site and lists what the release would
  overwrite of the changes made on production. Open decisions fail it, and the deployment stage,
  with its approval, does not start.
- **A seventh step in every deployment stage**, the same review, right before the files are pushed.
- `review` per environment: `auto` (default), `gate`, `report` or `off`.
- `release-review.md` and `release-review.json` are published with the reports, and the list is on
  the run's summary page.
- The checkouts no longer fetch tags. The Distribution carries a tag per released item (254 today),
  and a first checkout on a new agent fetched every one of them: 119 seconds, measured.

MEASURED
## 1.0.0 (2026-11-27)

The first release. `deploy-edition.yml` turns a list of environments into stages, each a deployment
job on an Azure DevOps Environment; `steps/deploy-edition.yml` runs the deploy core 1.0.0 in six
steps and publishes its reports and logs. Two example pipelines: a PIM-only solution and a Swift
storefront.

Measured in Azure DevOps on 2026-12-09, before the release (organisation JustDynamicsNL, project
`truvio-pipelines-test`, a self-hosted Windows agent on the web server, blank Dynamicweb 10.30.10 IIS
hosts restarted by command, the Distribution read from an Azure Repos copy of this branch):

- `pim-deploy` (the PIM example, `base-only` with the example solution, stages test and acceptance,
  an Approvals check on acceptance): 20261209.3 green, 740 rows created on each host and the eleven
  row counts of the edition read back as declared, four completeness rules, the index setting and the
  Completeness switch in place; 20261209.4 and 20261209.5 green again with nothing created. Each stage
  published `deploy-deploy_<stage>-1`.
- `shop-deploy` (the Swift example's test stage, `swift-demo`, no persona password): 20261209.1 found
  `/en-us/home` answering 404 at verify, fixed in `pipelines/core` 1.0.0 (a restart after a
  storefront's content); 20261209.2 green on a fresh host, 1,251 + 2,535 rows created, 97 products,
  21 groups and 96 countries as declared, the five critical paths 200.
- `pim-deploy` 20261209.1 on `vmImage: windows-latest` was refused: the organisation has no
  Microsoft-hosted parallelism. 20261209.2 failed on the agent, not the templates (an agent started
  with a PowerShell 7 session's `PSModulePath`; see the README's Agents section).

No change to the YAML was needed. Not measured in this release: the `type: github` repository
resource with a GitHub service connection, a Microsoft-hosted agent, a restart through the Dynamicweb
Cloud control file, and a Linux agent.
